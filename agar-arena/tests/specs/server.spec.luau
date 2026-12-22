local Engine = require("../harness/Engine")
local check = require("../harness/check")

return function(test)
	local engine = Engine.new({ Seed = 11 })
	local sandbox = engine:Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local CellMath = sandbox:Require("Shared/Simulation/CellMath")
	local RateLimiter = sandbox:Require("Shared/Util/RateLimiter")
	local ArenaWorld = sandbox:Require("Server/World/ArenaWorld")
	local InputBuffer = sandbox:Require("Server/World/InputBuffer")
	local SpawnPlanner = sandbox:Require("Server/World/SpawnPlanner")

	local function random(): number
		return engine:Random()
	end

	-- A packet whose X is tick / 1000, to recognise which input was used.
	local function packet(newest: number, count: number): any
		local xs, zs = {}, {}
		for index = 1, count do
			xs[index] = (newest - index + 1) / 1000
			zs[index] = 0
		end
		return { Tick = newest, Count = count, X = xs, Z = zs }
	end

	test("each input is used on the tick it was made for", function()
		local inputs = InputBuffer.new(10)
		inputs:Receive(packet(13, 3))
		for tick = 11, 13 do
			check.equal((inputs:Consume(tick)), tick / 1000)
		end
	end)

	test("a lost input is covered by the next packet, or by the previous input", function()
		local inputs = InputBuffer.new(10)
		inputs:Receive(packet(11, 1))
		check.equal((inputs:Consume(11)), 0.011)
		inputs:Receive(packet(13, 2)) -- the packet with only tick 12 never arrived
		check.equal((inputs:Consume(12)), 0.012)
		check.equal((inputs:Consume(13)), 0.013)
		check.equal((inputs:Consume(14)), 0.013, "held")
	end)

	test("a late input replaces the one being held", function()
		local inputs = InputBuffer.new(10)
		inputs:Receive(packet(11, 1))
		inputs:Consume(11)
		inputs:Consume(12)
		inputs:Receive(packet(12, 1))
		check.equal((inputs:Consume(13)), 0.012)
	end)

	test("a silent player stops after a while", function()
		local inputs = InputBuffer.new(0)
		inputs:Receive(packet(1, 1))
		for tick = 1, Config.Net.InputHoldTicks + 1 do
			check.equal((inputs:Consume(tick)), 0.001, `tick {tick}`)
		end
		check.equal((inputs:Consume(Config.Net.InputHoldTicks + 2)), 0)
	end)

	test("inputs far in the future are ignored but reported", function()
		local inputs = InputBuffer.new(0)
		inputs:Receive(packet(4000000000, 1))
		check.equal((inputs:Consume(1)), 0)
		check.that(inputs:TakeLead() > Config.Net.MaxInputLead, "the lead was not reported")
		for tick = 1, 5000 do
			inputs:Receive(packet(tick * 1000, 8))
		end
		check.equal(next(inputs._pending), nil, "ignored inputs use memory")
	end)

	test("the lead is the worst since the last snapshot, or nil without packets", function()
		local inputs = InputBuffer.new(10)
		check.equal(inputs:TakeLead(), nil)
		inputs:Receive(packet(14, 1))
		inputs:Receive(packet(12, 1))
		inputs:Receive(packet(15, 1))
		check.equal(inputs:TakeLead(), 2)
		check.equal(inputs:TakeLead(), nil)
	end)

	test("cell ids are unique, fit in 16 bits and are reused", function()
		local world = ArenaWorld.new(random)
		local fixed = world:AddCell(1, 0, 0, 20)
		for _ = 1, 65535 * 2 do
			local cell = world:AddCell(2, 0, 0, 20)
			check.that(cell.Id ~= fixed.Id and cell.Id >= 1 and cell.Id <= 65535, `id {cell.Id}`)
			world:RemoveCell(cell)
		end
		check.equal(#world.Cells, 1)
	end)

	test("cells appear inside the arena, away from the border and from others", function()
		local radius = CellMath.radius(Config.Cell.StartMass)
		local cells = {}
		for index = 1, Config.Game.MaxPlayers do
			local x, z = SpawnPlanner.forCell(cells, radius, random)
			local gap = Config.Arena.Radius - math.sqrt(x * x + z * z) - radius
			check.that(gap >= Config.Cell.Spawn.BorderMargin - 1e-9, `{gap} studs from the border`)
			check.that(
				SpawnPlanner.clearance(cells, x, z, radius) >= Config.Cell.Spawn.ClearDistance,
				`cell {index} is too close to another`
			)
			table.insert(cells, { X = x, Z = z, VX = 0, VZ = 0, Mass = Config.Cell.StartMass })
		end
	end)

	test("appearing places are spread evenly over the arena", function()
		local radius = CellMath.radius(Config.Cell.StartMass)
		local limit = Config.Arena.Radius - Config.Cell.Spawn.BorderMargin - radius
		local inner = 0
		for _ = 1, 4000 do
			local x, z = SpawnPlanner.forCell({}, radius, random)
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
				table.insert(cells, { X = x, Z = z, VX = 0, VZ = 0, Mass = 600 })
			end
		end
		local x, z = SpawnPlanner.forCell(cells, 4, random)
		check.that(SpawnPlanner.clearance(cells, x, z, 4) > 20, "there was a better place")
	end)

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
