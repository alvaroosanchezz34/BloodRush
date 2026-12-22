--[[
	Pieces of the server that work on their own: the inputs of a player, the places where
	things appear and the limits of what a client can ask.
]]

local Engine = require("../harness/Engine")
local check = require("../harness/check")

return function(test)
	local engine = Engine.new({ Seed = 11 })
	local sandbox = engine:Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local CellMath = sandbox:Require("Shared/Simulation/CellMath")
	local Crystals = sandbox:Require("Shared/Simulation/Crystals")
	local Ground = sandbox:Require("Shared/Simulation/Ground")
	local Intent = sandbox:Require("Shared/Simulation/Intent")
	local Whirlpools = sandbox:Require("Shared/Simulation/Whirlpools")
	local RateLimiter = sandbox:Require("Shared/Util/RateLimiter")
	local InputBuffer = sandbox:Require("Server/World/InputBuffer")
	local SpawnPlanner = sandbox:Require("Server/World/SpawnPlanner")

	local START_RADIUS = CellMath.radius(Config.Cell.StartMass)

	local function random(): number
		return engine:Random()
	end

	-- InputBuffer

	-- A packet with the last `count` intents. X is the number of the tick, to recognise
	-- which one was used; `actions` has the ones of some ticks.
	local function packet(newest: number, count: number, actions: { [number]: number }?): any
		local intents = {}
		for index = 1, count do
			local tick = newest - index + 1
			intents[index] = { X = tick, Z = -tick, Actions = if actions then actions[tick] or 0 else 0 }
		end
		return { Tick = newest, Intents = intents }
	end

	test("each intent is used on the tick it was made for", function()
		local inputs = InputBuffer.new(10, 0, 0)
		inputs:Receive(packet(13, 3, { [12] = Intent.SPLIT }))
		for tick = 11, 13 do
			local x, z, actions = inputs:Consume(tick)
			check.equal(x, tick)
			check.equal(z, -tick)
			check.equal(actions, if tick == 12 then Intent.SPLIT else 0, `actions of tick {tick}`)
		end
	end)

	test("a lost packet is covered by the next one, or by the last place", function()
		local inputs = InputBuffer.new(10, 7, 0)
		check.equal((inputs:Consume(11)), 7, "without any packet yet")
		inputs:Receive(packet(12, 1))
		check.equal((inputs:Consume(12)), 12)
		inputs:Receive(packet(14, 2)) -- the packet with only tick 13 never arrived
		check.equal((inputs:Consume(13)), 13)
		check.equal((inputs:Consume(14)), 14)
		for tick = 15, 60 do
			check.equal((inputs:Consume(tick)), 14, "the last place is held")
		end
	end)

	test("an intent that arrives late replaces the place that was being held", function()
		local inputs = InputBuffer.new(10, 0, 0)
		inputs:Receive(packet(11, 1))
		inputs:Consume(11)
		inputs:Consume(12)
		inputs:Receive(packet(12, 1))
		check.equal((inputs:Consume(13)), 12)
	end)

	test("an action that arrives late is done once, on the next tick", function()
		local inputs = InputBuffer.new(10, 0, 0)
		inputs:Consume(11)
		inputs:Consume(12)
		inputs:Receive(packet(12, 2, { [11] = Intent.SPLIT, [12] = Intent.THROW }))
		inputs:Receive(packet(13, 3, { [11] = Intent.SPLIT, [12] = Intent.THROW })) -- repeated
		check.equal((select(3, inputs:Consume(13))), bit32.bor(Intent.SPLIT, Intent.THROW))
		check.equal((select(3, inputs:Consume(14))), 0)
	end)

	test("an action that is repeated in several packets is done once", function()
		local inputs = InputBuffer.new(10, 0, 0)
		local done = 0
		for tick = 11, 30 do
			inputs:Receive(packet(tick + 1, 4, { [20] = Intent.SPLIT }))
			done += if (select(3, inputs:Consume(tick))) ~= 0 then 1 else 0
		end
		check.equal(done, 1)
	end)

	test("intents far in the future are ignored but reported", function()
		local inputs = InputBuffer.new(0, 5, 0)
		inputs:Receive(packet(4000000000, 1))
		check.equal((inputs:Consume(1)), 5)
		check.that(inputs:TakeLead() > Config.Net.MaxInputLead, "the lead was not reported")
		for tick = 1, 5000 do
			inputs:Receive(packet(tick * 1000, 4))
		end
		check.equal(next(inputs._pending), nil, "ignored intents use memory")
	end)

	test("the lead is the worst since the last snapshot, or nil without packets", function()
		local inputs = InputBuffer.new(10, 0, 0)
		check.equal(inputs:TakeLead(), nil)
		inputs:Receive(packet(14, 1))
		inputs:Receive(packet(12, 1))
		inputs:Receive(packet(15, 1))
		check.equal(inputs:TakeLead(), 2)
		check.equal(inputs:TakeLead(), nil)
	end)

	-- SpawnPlanner

	local function surroundings(cells: { any }?, mode: number?): any
		return { Tick = 0, Ground = Ground.new(mode or 1), Cells = cells or {}, Crystals = Crystals.new() }
	end

	test("players appear inside each arena, away from the border, from others and from dangers", function()
		for mode, rules in Config.Modes do
			local around = surroundings(nil, mode)
			for index = 1, rules.Crystals do
				around.Crystals:Place(index, SpawnPlanner.forCrystal(around, index, random))
			end
			local radius = CellMath.radius(rules.StartMass)
			-- In the small arenas there is not room for everybody to be so far from the others.
			local wanted = Config.Cell.Spawn.ClearDistance * (rules.Radius / Config.Arena.Radius) ^ 2
			for index = 1, Config.Game.MaxPlayers do
				around.Tick += 211
				local x, z = SpawnPlanner.forCell(around, radius, random)
				local gap = rules.Radius - math.sqrt(x * x + z * z) - radius
				check.that(gap >= Config.Cell.Spawn.BorderMargin - 1e-9, `{gap} studs from the border of {rules.Id}`)
				local clearance = SpawnPlanner.clearance(around, x, z, radius)
				check.that(clearance >= wanted, `cell {index} of {rules.Id} is {clearance} studs away from another`)
				for crystal = 1, rules.Crystals do
					local crystalX, crystalZ = around.Crystals:At(crystal, around.Tick)
					local distance = math.sqrt((crystalX - x) ^ 2 + (crystalZ - z) ^ 2)
					check.that(distance > Config.Hazards.Crystals.Radius + radius, `under a crystal of {rules.Id}`)
				end
				table.insert(around.Cells, { X = x, Z = z, Radius = radius })
			end
		end
	end)

	test("in an arena that has closed everything appears inside of what is left", function()
		for mode, rules in Config.Modes do
			local closing = rules.Round and rules.Round.Closing
			if closing == nil then
				continue
			end
			local around = surroundings(nil, mode)
			around.Ground.CloseTick = 0
			around.Tick = closing.Seconds * Config.Net.TickRate + 100
			local food = sandbox:Require("Shared/Simulation/FoodField").new()
			for _ = 1, 200 do
				local x, z = SpawnPlanner.forCell(around, START_RADIUS, random)
				check.that(math.sqrt(x * x + z * z) + START_RADIUS <= closing.Radius, "a cell outside")
				x, z = SpawnPlanner.forCrystal(around, 1, random)
				check.that(math.sqrt(x * x + z * z) <= closing.Radius, "a crystal outside")
				x, z = SpawnPlanner.forPellet(food, closing.Radius, random)
				check.that(math.sqrt(x * x + z * z) <= closing.Radius, "food outside")
			end
		end
	end)

	test("the clearance is the gap to the closest cell or whirlpool", function()
		local around = surroundings({ { X = 0, Z = 0, Radius = 10 } })
		check.near(SpawnPlanner.clearance(around, 20, 0, 4), 6, 1e-9, "next to a cell")
		check.near(SpawnPlanner.clearance(around, 12, 0, 4), -2, 1e-9, "over a cell")
		local x, z = Whirlpools.place(around.Ground, 2, 0)
		check.near(
			SpawnPlanner.clearance(around, x, z, 4),
			-Config.Hazards.Whirlpools.Radius - 4,
			1e-9,
			"in the eye of a whirlpool"
		)
	end)

	test("appearing places are spread evenly over the arena", function()
		local open = Engine.new({ Hazards = false }):Sandbox()
		local planner = open:Require("Server/World/SpawnPlanner")
		local empty = {
			Tick = 0,
			Ground = open:Require("Shared/Simulation/Ground").new(1),
			Cells = {},
			Crystals = open:Require("Shared/Simulation/Crystals").new(),
		}
		local limit = Config.Arena.Radius - Config.Cell.Spawn.BorderMargin - START_RADIUS
		local inner = 0
		for _ = 1, 4000 do
			local x, z = planner.forCell(empty, START_RADIUS, random)
			if math.sqrt(x * x + z * z) < limit * math.sqrt(0.5) then
				inner += 1
			end
		end
		check.near(inner / 4000, 0.5, 0.03, "share in the inner half of the area")
	end)

	test("a crowded arena still gives the roomiest place found", function()
		local cells = {}
		for x = -600, 600, 100 do
			for z = -600, 600, 100 do
				table.insert(cells, { X = x, Z = z, Radius = 22 })
			end
		end
		local around = surroundings(cells)
		local x, z = SpawnPlanner.forCell(around, 4, random)
		check.that(SpawnPlanner.clearance(around, x, z, 4) > 20, "there was a better place")
	end)

	test("crystals appear far from each other and never on top of anybody", function()
		local around = surroundings({ { X = 100, Z = 0, Radius = 60 }, { X = -200, Z = 200, Radius = 90 } })
		for _ = 1, 20 do
			for index = 1, Crystals.COUNT do
				local x, z = SpawnPlanner.forCrystal(around, index, random)
				check.that(math.sqrt(x * x + z * z) + Config.Hazards.Crystals.Radius < Config.Arena.Radius, "outside")
				check.that(SpawnPlanner.clearance(around, x, z, Config.Hazards.Crystals.Radius) > 0, "over a cell")
				around.Crystals:Place(index, x, z)
				for other = 1, Crystals.COUNT do
					if other ~= index and around.Crystals:IsStanding(other) then
						local otherX, otherZ = around.Crystals:At(other, 0)
						local distance = math.sqrt((otherX - x) ^ 2 + (otherZ - z) ^ 2)
						check.that(distance > 2 * Config.Hazards.Crystals.Radius, "two crystals in the same place")
					end
				end
			end
		end
	end)

	-- RateLimiter

	test("the rate limiter allows bursts and then the configured rate", function()
		local now = 0
		local limiter = RateLimiter.new(10, 5, function()
			return now
		end)
		local function allowed(seconds: number, attempts: number): number
			local count = 0
			for _ = 1, attempts do
				now += seconds / attempts
				if limiter:Allow("player") then
					count += 1
				end
			end
			return count
		end
		check.equal(allowed(0, 50), 5, "burst")
		check.between(allowed(10, 5000), 99, 101, "ten seconds of flood")
		check.equal(limiter:Allow("somebody else"), true)
	end)
end
