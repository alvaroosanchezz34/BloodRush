--[[
	The rules of the food: where it is, who eats it and what each bite gives.
]]

local Engine = require("../harness/Engine")
local check = require("../harness/check")

local DT = 1 / 30

return function(test)
	local engine = Engine.new({ Seed = 5 })
	local sandbox = engine:Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local CellMath = sandbox:Require("Shared/Simulation/CellMath")
	local FoodCodec = sandbox:Require("Shared/Net/FoodCodec")
	local FoodField = sandbox:Require("Shared/Simulation/FoodField")
	local Pellets = sandbox:Require("Shared/Simulation/Pellets")
	local ArenaWorld = sandbox:Require("Server/World/ArenaWorld")

	local COUNT = Config.Food.Count
	local RADIUS = Config.Arena.Radius
	local START_MASS = Config.Cell.StartMass

	local function random(): number
		return engine:Random()
	end

	-- A world with three pellets, all of them out of the way until a spec places them.
	local Small = Engine.new({ Pellets = 3 }):Sandbox():Require("Server/World/ArenaWorld")
	local function smallWorld(): any
		local world = Small.new(random)
		for pellet = 1, 3 do
			world.Food:Place(pellet, -500, pellet * 10)
		end
		return world
	end

	test("every kind of food keeps its share", function()
		local counts = {}
		for pellet = 1, COUNT do
			local kind = Pellets.kind(pellet)
			counts[kind] = (counts[kind] or 0) + 1
			check.equal(Pellets.mass(pellet), Config.Food.Kinds[kind].Mass)
		end
		for kind, data in Config.Food.Kinds do
			check.near(counts[kind] / COUNT, data.Share, 0.001, `share of kind {kind}`)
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
		for pellet = 1, COUNT do
			place(pellet)
		end
		for pellet = 1, COUNT, 3 do
			place(pellet) -- moved
			field:Remove(pellet + 1)
			field:Remove(pellet + 1) -- twice is harmless
			places[pellet + 1] = nil
		end
		for pellet = 1, COUNT do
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

	test("every client receives exactly the food of the server", function()
		local world, copy = ArenaWorld.new(random), FoodField.new()
		local packet = FoodCodec.encodeFood(world.Food)
		check.equal(buffer.len(packet), COUNT * 4)
		FoodCodec.decodeFood(packet, copy)
		for pellet = 1, COUNT do
			check.equal(copy:Has(pellet), true)
			check.equal(copy.X[pellet], world.Food.X[pellet])
			check.equal(copy.Z[pellet], world.Food.Z[pellet])
		end
	end)

	test("bites arrive complete, whatever their numbers", function()
		local sent = {
			{ Pellet = 1, CellId = 65535, X = 0, Z = 0 },
			{ Pellet = 5000, CellId = 1, X = -RADIUS, Z = RADIUS },
		}
		local tick, bites = FoodCodec.decodeBites(FoodCodec.encodeBites(4000000000, sent))
		check.equal(tick, 4000000000)
		check.equal(#bites, 2)
		for index, bite in sent do
			for key, value in bite do
				check.equal(bites[index][key], value, key)
			end
		end
		tick, bites = FoodCodec.decodeBites(FoodCodec.encodeBites(7, {}))
		check.equal(tick, 7)
		check.equal(#bites, 0)
	end)

	test("the food is spread evenly, away from the border and from other food", function()
		local food = ArenaWorld.new(random).Food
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
		local cell = world:AddCell(1, 0, 0, START_MASS)
		local radius = CellMath.radius(START_MASS)
		world.Food:Place(1, radius - 0.01, 0) -- its centre is barely covered
		world.Food:Place(2, 0, -radius - 0.01) -- and here it is not, for now
		world.Food:Place(3, 1, 1)
		world:Step(DT)
		local worth = Config.Food.Kinds[1].Mass + Config.Food.Kinds[2].Mass
		check.near(cell.Mass, START_MASS + worth, 0.01, "mass after the first bites")

		local bites = world:TakeBites()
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
		check.equal(#world:TakeBites(), 0, "bites announced twice")

		world:Step(DT)
		check.equal(world:TakeBites()[1].Pellet, 2, "the cell is bigger now and reaches the other one")
	end)

	test("the arena always has the same amount of food", function()
		local world = ArenaWorld.new(random)
		for index = 1, 12 do
			world:AddCell(index, 0, 0, START_MASS * index ^ 2)
		end
		local eaten, near = 0, {}
		for tick = 1, 60 / DT do
			if tick % 90 == 1 then
				for _, cell in world.Cells do
					local angle = random() * 2 * math.pi
					cell.InputX, cell.InputZ = math.cos(angle), math.sin(angle)
				end
			end
			world:Step(DT)
			for _, bite in world:TakeBites() do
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
		local cell = world:AddCell(1, 0, 0, Config.Cell.MaxMass)
		world.Food:Place(1, 0, 0)
		world:Step(DT)
		check.equal(#world:TakeBites(), 1)
		check.between(cell.Mass, Config.Cell.MaxMass - 2, Config.Cell.MaxMass)
	end)

	test("cells that reach food at the same time have the same chances", function()
		local world = smallWorld()
		local wins = {}
		for owner = 1, 3 do
			wins[world:AddCell(owner, 0, 0, START_MASS).Id] = 0
		end
		for _ = 1, 300 do
			for pellet = 1, 3 do
				world.Food:Place(pellet, if pellet == 1 then 0 else -500, pellet * 10 - 10)
			end
			for _, cell in world.Cells do
				cell.Mass = START_MASS
			end
			world:Step(DT)
			for _, bite in world:TakeBites() do
				wins[bite.CellId] += 1
			end
		end
		for _, count in wins do
			check.equal(count, 100)
		end
	end)
end
