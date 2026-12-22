--[[
	The rules of the food: where it is, who eats it and what each bite gives.
]]

local Engine = require("../harness/Engine")
local check = require("../harness/check")
local play = require("../harness/play")

return function(test)
	local engine = Engine.new({ Seed = 5 })
	local sandbox = engine:Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local FoodField = sandbox:Require("Shared/Simulation/FoodField")
	local Pellets = sandbox:Require("Shared/Simulation/Pellets")

	local COUNT = Config.Food.Count
	local RADIUS = Config.Arena.Radius
	local START_MASS = Config.Cell.StartMass

	local function random(): number
		return engine:Random()
	end

	-- Worlds without dangers. In the small one there are only three pellets, all of them out
	-- of the way until a spec places them.
	local calm = Engine.new({ Hazards = false }):Sandbox()
	local ArenaWorld = calm:Require("Server/World/ArenaWorld")
	local Ground = calm:Require("Shared/Simulation/Ground")
	local tiny = Engine.new({ Pellets = 3, Hazards = false }):Sandbox()
	local CellMath = tiny:Require("Shared/Simulation/CellMath")
	local function smallWorld(): any
		local ground = tiny:Require("Shared/Simulation/Ground").new(1)
		local world = tiny:Require("Server/World/ArenaWorld").new(ground, random)
		for pellet = 1, 3 do
			world.Food:Place(pellet, -500, pellet * 10)
		end
		return world
	end
	local function addCell(machine: any, world: any, owner: number, x: number, z: number, mass: number): any
		local colony = world:AddColony(owner, mass)
		play.arrange(machine, world, colony, { x, z, mass })
		return colony.Pieces[1]
	end
	-- The events of one kind since the last call.
	local function take(world: any, kind: string): { any }
		local events = {}
		for _, event in world:TakeEvents() do
			if event.Kind == kind then
				table.insert(events, event)
			end
		end
		return events
	end

	test("every kind of food keeps its share", function()
		local counts = {}
		for pellet = 1, COUNT do
			local kind = Pellets.kind(pellet)
			counts[kind] = (counts[kind] or 0) + 1
			check.equal(Pellets.mass(pellet), Config.Food.Kinds[kind].Mass)
			check.equal(Pellets.radius(pellet), Config.Food.Kinds[kind].Radius)
			check.equal(Pellets.isThrown(pellet), false)
		end
		for kind, data in Config.Food.Kinds do
			check.near(counts[kind] / COUNT, data.Share, 0.001, `share of kind {kind}`)
		end
		for pellet = COUNT + 1, Pellets.COUNT do
			check.equal(Pellets.isThrown(pellet), true)
			check.equal(Pellets.kind(pellet), Pellets.THROWN_KIND)
			check.equal(Pellets.mass(pellet), Config.Food.Thrown.Mass)
		end
	end)

	test("a search finds all the food around a place and nothing else", function()
		local field, places = FoodField.new(), {}
		local function place(pellet: number)
			-- A square, so that some places are out of the arena.
			local x, z = (random() * 2.1 - 1.05) * RADIUS, (random() * 2.1 - 1.05) * RADIUS
			field:Place(pellet, x, z)
			places[pellet] = { X = x, Z = z }
		end
		for pellet = 1, Pellets.COUNT do
			place(pellet)
		end
		for pellet = 1, Pellets.COUNT - 1, 3 do
			place(pellet) -- moved
			field:Remove(pellet + 1)
			field:Remove(pellet + 1) -- twice is harmless
			places[pellet + 1] = nil
		end
		for pellet = 1, Pellets.COUNT do
			check.equal(field:Has(pellet), places[pellet] ~= nil)
		end

		local found = {}
		for _ = 1, 300 do
			local x, z, radius = (random() * 2 - 1) * RADIUS, (random() * 2 - 1) * RADIUS, random() * 120
			local expected, total = {}, 0
			for pellet, at in places do
				if (at.X - x) ^ 2 + (at.Z - z) ^ 2 < radius ^ 2 then
					expected[pellet] = true
					total += 1
				end
			end
			check.equal(field:Find(x, z, radius, found), total, "pellets found")
			for index = 1, total do
				check.that(expected[found[index]], "a pellet that is not there, or repeated")
				expected[found[index]] = nil
			end
		end
	end)

	test("an arena that uses less food keeps the proportion of each kind", function()
		for mode, rules in Config.Modes do
			local food = ArenaWorld.new(Ground.new(mode), random).Food
			local counts, total = {}, 0
			for pellet = 1, COUNT do
				if food:Has(pellet) then
					local kind = Pellets.kind(pellet)
					counts[kind] = (counts[kind] or 0) + 1
					total += 1
					local distance = math.sqrt(food.X[pellet] ^ 2 + food.Z[pellet] ^ 2)
					check.that(distance < rules.Radius, `food out of the arena of {rules.Id}`)
				end
			end
			check.near(total / COUNT, rules.Food, 0.002, `food of {rules.Id}`)
			for kind, data in Config.Food.Kinds do
				check.near(counts[kind] / total, data.Share, 0.002, `share of kind {kind} in {rules.Id}`)
			end
		end
	end)

	test("the border takes away the food that it leaves outside, and no more comes out there", function()
		local mode = 0
		for index, rules in Config.Modes do
			if rules.Round and rules.Round.Closing then
				mode = index
			end
		end
		check.that(mode > 0, "no arena closes")
		local ground = Ground.new(mode)
		local world, other = ArenaWorld.new(ground, random), FoodField.new()
		for pellet = 1, COUNT do
			if world.Food:Has(pellet) then
				other:Place(pellet, world.Food.X[pellet], world.Food.Z[pellet])
			end
		end
		local before = world.Food:Find(0, 0, RADIUS, {})
		ground.CloseTick = 0
		addCell(calm, world, 1, 0, 0, 3000)
		local intent = world.Colonies[1].Intent
		local last, bites = ground.Rules.Round.Closing.Seconds * Config.Net.TickRate, 0
		for tick = 1, last + 30 do
			-- It eats all the time, so that there is always food that has to appear elsewhere.
			local far = 0.7 * ground:RadiusAt(tick)
			intent.X, intent.Z = far * math.cos(tick / 90), far * math.sin(tick / 90)
			world:Step(tick)
			for _, bite in take(world, "Bite") do
				local distance = math.sqrt(bite.X ^ 2 + bite.Z ^ 2)
				check.that(distance < ground:RadiusAt(tick), "food outside of the border")
				other:Place(bite.Pellet, bite.X, bite.Z)
				bites += 1
			end
		end
		check.that(bites > 50, `only {bites} bites`)
		local left = world.Food:Find(0, 0, RADIUS, {})
		check.that(left < 0.25 * before, `{left} pellets of {before} are left`)
		check.equal(world.Food:Find(0, 0, ground:RadiusAt(last), {}), left, "pellets inside")
		-- What a client does by itself, without being told.
		other:Trim(ground:RadiusAt(last))
		for pellet = 1, COUNT do
			check.equal(other:Has(pellet), world.Food:Has(pellet), `pellet {pellet}`)
		end
	end)

	test("the food is spread evenly, away from the border and from other food", function()
		local food = ArenaWorld.new(Ground.new(1), random).Food
		local limit = RADIUS - Config.Food.BorderMargin
		local inner, quadrants, near = 0, { 0, 0, 0, 0 }, {}
		for pellet = 1, COUNT do
			local x, z = food.X[pellet], food.Z[pellet]
			local distance = math.sqrt(x * x + z * z)
			check.that(food:Has(pellet) and distance <= limit + 0.02, `{distance} studs from the centre`)
			check.equal(food:Find(x, z, Config.Food.MinGap - 0.02, near), 1, "pellets in the same place")
			inner += if distance < limit * math.sqrt(0.5) then 1 else 0
			quadrants[(if x > 0 then 1 else 0) + (if z > 0 then 2 else 0) + 1] += 1
		end
		check.near(inner / COUNT, 0.5, 0.04, "share in the inner half of the area")
		for _, count in quadrants do
			check.near(count / COUNT, 0.25, 0.04, "share in one quarter")
		end
	end)

	test("a cell eats what it covers, grows by its worth and the food appears elsewhere", function()
		local world = smallWorld()
		local cell = addCell(tiny, world, 1, 0, 0, START_MASS)
		local radius = CellMath.radius(START_MASS)
		world.Food:Place(1, radius - 0.01, 0) -- its centre is barely covered
		world.Food:Place(2, 0, -radius - 0.01) -- and here it is not, for now
		world.Food:Place(3, 1, 1)
		world:Step()
		local worth = Config.Food.Kinds[1].Mass + Config.Food.Kinds[2].Mass
		check.near(cell.Mass, START_MASS + worth, 0.01, "mass after the first bites")
		check.near(cell.Radius, CellMath.radius(cell.Mass), 1e-9, "radius")
		check.equal(world.Colonies[1].Pellets, 2, "pellets counted")

		local bites = take(world, "Bite")
		table.sort(bites, function(a: any, b: any)
			return a.Pellet < b.Pellet
		end)
		check.equal(#bites, 2)
		check.equal(bites[1].Pellet, 1)
		check.equal(bites[2].Pellet, 3)
		for _, bite in bites do
			check.equal(bite.CellId, cell.Id)
			check.equal(world.Food:Has(bite.Pellet), true)
			check.equal(world.Food.X[bite.Pellet], bite.X)
			check.equal(world.Food.Z[bite.Pellet], bite.Z)
			check.that(math.sqrt(bite.X ^ 2 + bite.Z ^ 2) > 10, "the food appeared in the same place")
		end
		check.equal(#world:TakeEvents(), 0, "bites announced twice")

		world:Step()
		check.equal(take(world, "Bite")[1].Pellet, 2, "the cell is bigger now and reaches the other one")
	end)

	test("the arena always has the same amount of food", function()
		local world = ArenaWorld.new(Ground.new(1), random)
		for index = 1, 12 do
			addCell(calm, world, index, 0, 0, START_MASS)
		end
		local eaten, near = 0, {}
		for tick = 1, 60 * 30 do
			if tick % 90 == 1 then
				for _, colony in world.Colonies do
					local angle = random() * 2 * math.pi
					colony.Intent.X, colony.Intent.Z = 600 * math.cos(angle), 600 * math.sin(angle)
				end
			end
			world:Step()
			for _, bite in take(world, "Bite") do
				eaten += 1
				local x, z = world.Food.X[bite.Pellet], world.Food.Z[bite.Pellet]
				check.equal(world.Food:Find(x, z, Config.Food.MinGap - 0.02, near), 1, "overlapping food")
			end
			if tick % 30 == 0 then
				check.equal(world.Food:Find(0, 0, RADIUS, near), COUNT, "pellets in the arena")
			end
		end
		check.that(eaten > 200, `only {eaten} pellets were eaten`)
	end)

	test("no cell grows beyond the maximum mass", function()
		local world = smallWorld()
		local cell = addCell(tiny, world, 1, 0, 0, Config.Cell.MaxMass)
		world.Food:Place(1, 0, 0)
		world:Step()
		check.equal(#take(world, "Bite"), 1)
		check.between(cell.Mass, Config.Cell.MaxMass - 2, Config.Cell.MaxMass)
	end)

	test("the food under two cells is for the smallest one", function()
		local world = smallWorld()
		-- Too similar for one to absorb the other.
		local big = addCell(tiny, world, 1, 0, 0, 24)
		local small = addCell(tiny, world, 2, 1, 0, 20)
		world.Food:Place(1, 0.5, 0)
		world:Step()
		check.near(small.Mass, 21, 0.01)
		check.near(big.Mass, 24, 0.01)
	end)
end
