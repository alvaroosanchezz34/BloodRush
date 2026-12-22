--[[
	The rules of the arena that only the server knows: who absorbs whom, what happens with
	the mass that is thrown and what the dangers do. Eating has a spec of its own (food).
]]

local Engine = require("../harness/Engine")
local check = require("../harness/check")
local play = require("../harness/play")

return function(test)
	local engine = Engine.new({ Seed = 5 })
	local function random(): number
		return engine:Random()
	end

	-- Three kinds of arena, none of them with food: calm, only with crystals (that start
	-- broken, so that each spec places its own) and with everything.
	local calm = Engine.new({ Pellets = 0, Hazards = false }):Sandbox()
	local glass = Engine.new({ Pellets = 0, Changes = { { "Modes", "Whirlpools = %d+", "Whirlpools = 0" } } }):Sandbox()
	local complete = Engine.new({ Pellets = 0 }):Sandbox()

	local Config = calm:Require("Shared/Config")
	local CellMath = calm:Require("Shared/Simulation/CellMath")
	local Intent = calm:Require("Shared/Simulation/Intent")
	local Pellets = calm:Require("Shared/Simulation/Pellets")
	local CELL, THROW, CRYSTALS = Config.Cell, Config.Cell.Throw, Config.Hazards.Crystals
	local TICK_RATE = Config.Net.TickRate
	local MAX_PIECES = Config.Modes[1].MaxPieces

	local take = play.take

	local function newWorld(machine: any?, mode: number?): any
		return play.newWorld(machine or calm, random, mode)
	end
	local function add(world: any, owner: number, ...: { number }): any
		return play.add(calm, world, owner, ...)
	end
	-- An arena with a single crystal.
	local function crystalWorld(x: number, z: number): any
		local world = newWorld(glass)
		for index = 1, world.Crystals.COUNT do
			world.Crystals:Break(index)
			world._regrowTicks[index] = math.huge
		end
		world.Crystals:Place(1, x, z)
		return world
	end
	local function totalMass(world: any): number
		local total = 0
		for _, cell in world.Cells do
			total += cell.Mass
		end
		return total
	end
	local function thrownPellets(world: any): number
		local count = 0
		for pellet = Config.Food.Count + 1, Pellets.COUNT do
			count += if world.Food:Has(pellet) then 1 else 0
		end
		return count
	end

	-- Absorbing

	test("a cell absorbs one that it outweighs and covers, and gets all its mass", function()
		local world = newWorld()
		local big = add(world, 1, { 0, 0, 200 })
		local prey = add(world, 2, { 5, 0, 100 }).Pieces[1]
		world:Step()
		check.equal(#world.Cells, 1)
		check.near(big.Pieces[1].Mass, 300, 0.05)
		check.near(big.Pieces[1].Radius, CellMath.radius(300), 0.01)
		check.equal(world.Colonies[2], nil)
		local events = take(world, "Absorb")
		check.equal(#events, 1)
		check.equal(events[1].CellId, prey.Id)
		check.equal(events[1].By, big.Pieces[1].Id)
		local deaths = world:TakeDeaths()
		check.equal(#deaths, 1)
		check.equal(deaths[1].By, 1)
		check.equal(deaths[1].Colony.Owner, 2)
		check.near(deaths[1].Colony.BestMass, 100, 0.01)
		check.equal(#world:TakeDeaths(), 0, "deaths announced twice")
	end)

	test("the difference of mass and the distance are exactly the ones of the configuration", function()
		local function isAbsorbed(mass: number, distance: number): boolean
			local world = newWorld()
			add(world, 1, { 0, 0, mass })
			add(world, 2, { distance, 0, 100 })
			world:Step()
			return #world.Cells == 1
		end
		local ratio = CELL.Absorb.MassRatio
		check.equal(isAbsorbed(100 * ratio + 0.5, 0), true, "just big enough")
		check.equal(isAbsorbed(100 * ratio - 0.5, 0), false, "not big enough")
		-- Its centre has to be covered, and a little more.
		local reach = CellMath.radius(400) - CELL.Absorb.Cover * CellMath.radius(100)
		check.equal(isAbsorbed(400, reach - 0.1), true, "close enough")
		check.equal(isAbsorbed(400, reach + 0.1), false, "not close enough")
	end)

	test("two cells of the same size can be in the same place without any harm", function()
		local world = newWorld()
		for owner = 1, 6 do
			add(world, owner, { 0, 0, 100 })
		end
		for _ = 1, 60 do
			world:Step()
		end
		check.equal(#world.Cells, 6)
	end)

	test("a new cell can neither be absorbed nor absorb anybody for a while", function()
		local world = newWorld()
		local big = add(world, 1, { 0, 0, 400 })
		local newcomer = add(world, 2, { 5, 0, 20 })
		newcomer.ShieldTick = CELL.Spawn.ShieldSeconds * TICK_RATE
		local lasted = 0
		while world.Colonies[2] and lasted < 1000 do
			world:Step()
			lasted += 1
		end
		check.equal(lasted, CELL.Spawn.ShieldSeconds * TICK_RATE, "ticks that the shield lasts")

		world = newWorld()
		big = add(world, 1, { 0, 0, 400 })
		add(world, 2, { 5, 0, 20 })
		big.ShieldTick = 30
		for _ = 1, 29 do
			world:Step()
		end
		check.equal(#world.Cells, 2, "cells while the big one is protected")
		world:Step()
		check.equal(#world.Cells, 1)
	end)

	test("every colony begins protected", function()
		local world = newWorld()
		local colony = world:AddColony(7, CELL.StartMass)
		check.equal(colony.ShieldTick - world.Tick, CELL.Spawn.ShieldSeconds * TICK_RATE)
		check.equal(world.Cells[1].Shielded, true)
	end)

	test("losing one cell is not the end while there are others", function()
		local world = newWorld()
		add(world, 1, { 0, 0, 400 })
		local divided = add(world, 2, { 5, 0, 50 }, { 200, 0, 60 })
		world:Step()
		check.equal(#divided.Pieces, 1)
		check.near(divided.Mass, 60, 0.05)
		check.equal(#world:TakeDeaths(), 0)
		check.equal(#take(world, "Absorb"), 1)
		-- And then the last one.
		play.arrange(calm, world, divided, { 0, 0, 60 })
		world:Step()
		check.equal(#world:TakeDeaths(), 1)
	end)

	test("one that is absorbed cannot absorb anybody on the same tick", function()
		-- In whatever order they arrived.
		for _, order in { { 1, 2, 3 }, { 3, 2, 1 }, { 2, 3, 1 } } do
			local world = newWorld()
			local places = { { 0, 0, 1000 }, { 20, 0, 300 }, { 33, 0, 50 } }
			for _, owner in order do
				add(world, owner, places[owner])
			end
			-- The first one covers the second, which covers the third.
			world:Step()
			check.equal(#world.Cells, 2)
			check.near(world.Colonies[1].Mass, 1300, 0.5)
			check.near(world.Colonies[3].Mass, 50, 0.05)
		end
	end)

	test("what two cells cover at the same time is only for the biggest one", function()
		local world = newWorld()
		local big = add(world, 1, { -5, 0, 420 })
		local other = add(world, 2, { 5, 0, 400 })
		add(world, 3, { 0, 0, 50 })
		world:Step()
		check.near(big.Mass, 470, 0.1)
		check.near(other.Mass, 400, 0.1)
		check.equal(#world:TakeDeaths(), 1)
	end)

	test("the cells of the same player never absorb each other", function()
		local world = newWorld()
		local colony = add(world, 1, { 0, 0, 400 }, { 3, 0, 50 })
		for _ = 1, 30 do
			world:Step()
		end
		check.equal(#colony.Pieces, 2)
		check.equal(#take(world, "Absorb"), 0)
	end)

	test("the members of a team never absorb each other, and the other teams do", function()
		local world = newWorld()
		local ArenaWorld = calm:Require("Server/World/ArenaWorld")
		local function join(owner: number, team: number, place: { number }): any
			local colony = world:AddColony(owner, CELL.StartMass, team)
			play.arrange(calm, world, colony, place)
			return colony
		end
		local big = join(1, 2, { 0, 0, 900 })
		local mate = join(2, 2, { 5, 0, 50 })
		local rival = join(3, 1, { -5, 0, 60 })
		world:Step()
		check.equal(world.Colonies[2], mate, "the one of the same team")
		check.equal(world.Colonies[3], nil, "the one of another team")
		check.near(big.Mass, 960, 0.1)
		local deaths = world:TakeDeaths()
		check.equal(#deaths, 1)
		check.equal(deaths[1].Colony, rival)
		for _, cell in world.Cells do
			check.equal(cell.Team, 2)
		end
		-- Somebody without team is nobody's ally, not even of another one without team.
		check.equal(ArenaWorld.areAllies({ Owner = 1, Team = 0 }, { Owner = 2, Team = 0 }), false)
		check.equal(ArenaWorld.areAllies({ Owner = 1, Team = 1 }, { Owner = 1, Team = 1 }), true)
	end)

	test("each life uses other ids, and the ids of two colonies are never equal", function()
		local world = newWorld()
		local previous
		for _ = 1, 40 do
			local colony = world:AddColony(1, CELL.StartMass)
			local other = world:AddColony(2, CELL.StartMass)
			local ids = {}
			for _, cell in world.Cells do
				check.equal(ids[cell.Id], nil, "repeated id")
				ids[cell.Id] = true
			end
			check.that(colony.Pieces[1].Id ~= previous, "the id of the last life again")
			previous = colony.Pieces[1].Id
			world:RemoveColony(1)
			world:RemoveColony(2)
			check.that(other.Pieces[1].Id ~= previous, "ids of two owners")
		end
		check.equal(#world.Cells, 0)

		-- The same when somebody absorbs it.
		add(world, 3, { 0, 0, 900 })
		local prey = world:AddColony(1, CELL.StartMass)
		local id, piece = prey.Pieces[1].Id, prey.Pieces[1]
		prey.ShieldTick, piece.X, piece.Z = 0, 5, 0
		world:Step()
		check.equal(world.Colonies[1], nil)
		check.that(world:AddColony(1, CELL.StartMass).Pieces[1].Id ~= id, "the id of the absorbed cell again")
	end)

	test("the list of cells goes from the biggest to the smallest and has the right masses", function()
		local world = newWorld()
		for owner = 1, 12 do
			add(world, owner, { random() * 800 - 400, random() * 800 - 400, 20 + random() * 900 })
		end
		for tick = 1, 300 do
			local divided = world.Colonies[tick % 12 + 1]
			if tick % 40 == 0 and divided then
				divided.Intent.Actions = Intent.SPLIT
			end
			world:Step()
			for _, colony in world.Colonies do
				colony.Intent.Actions = 0
				local mass = 0
				for _, piece in colony.Pieces do
					mass += piece.Mass
				end
				check.near(colony.Mass, mass, 1e-6)
				check.that(colony.BestMass >= mass, "the best mass is below the current one")
			end
			for index = 2, #world.Cells do
				check.that(world.Cells[index].Mass <= world.Cells[index - 1].Mass, "wrong order")
			end
			if #world.Colonies == 0 then
				break
			end
		end
	end)

	-- Throwing mass

	test("thrown mass flies, lands and then it can be eaten by anybody", function()
		local world = newWorld()
		local thrower = add(world, 1, { 0, 0, 100 })
		local radius = thrower.Pieces[1].Radius
		thrower.Intent = { X = 100, Z = 0, Actions = Intent.THROW }
		world:Step()
		thrower.Intent = { X = 0, Z = 0, Actions = 0 }
		check.near(thrower.Mass, 100 - THROW.Cost, 0.05)
		local throw = take(world, "Throw")[1]
		check.near(throw.X, radius + THROW.Distance, 0.02, "where it lands")
		check.near(throw.Z, 0, 0.02)
		check.equal(throw.CellId, thrower.Pieces[1].Id)
		check.equal(throw.Crystal, 0)
		check.equal(#world:Flights(), 1)

		-- Somebody is waiting for it there.
		local waiting = add(world, 2, { throw.X, 0, 30 })
		for _ = 1, THROW.FlightTicks - 1 do
			world:Step()
		end
		check.near(waiting.Pieces[1].Mass, 30, 0.05, "mass before it lands")
		check.equal(#take(world, "Eaten"), 0)
		world:Step()
		check.near(waiting.Pieces[1].Mass, 30 + Config.Food.Thrown.Mass, 0.05, "mass once it has landed")
		check.equal(take(world, "Eaten")[1].Pellet, throw.Pellet)
		check.equal(#world:Flights(), 0)
		check.equal(thrownPellets(world), 0)
	end)

	test("throwing never creates mass, whoever eats it", function()
		local world = newWorld()
		local colony = add(world, 1, { 0, 0, 2000 })
		local before = totalMass(world)
		for tick = 1, 900 do
			local angle = tick / 300
			colony.Intent = { X = 400 * math.cos(angle), Z = 400 * math.sin(angle), Actions = Intent.THROW }
			world:Step()
			local total = totalMass(world) + (thrownPellets(world) + #world:Flights()) * Config.Food.Thrown.Mass
			check.that(total <= before + 1e-6, `the mass went from {before} to {total}`)
			before = total
		end
		check.that(colony.Pellets > 20, "it never ate what it had thrown")
	end)

	test("there is a limit to the thrown mass; the oldest goes away first", function()
		local world = newWorld()
		local colony = add(world, 1, { 0, 0, CELL.MaxMass })
		local first
		for tick = 1, (Config.Food.Thrown.Max + 30) * THROW.CooldownTicks do
			-- Away from the cell, and to a different place each time.
			local angle = tick / 60
			colony.Intent = { X = 900 * math.cos(angle), Z = 900 * math.sin(angle), Actions = Intent.THROW }
			local piece = colony.Pieces[1]
			piece.X, piece.Z, piece.VX, piece.VZ = 0, 0, 0, 0
			world:Step()
			first = first or take(world, "Throw")[1].Pellet
			local count = thrownPellets(world)
			check.that(count <= Config.Food.Thrown.Max, `{count} thrown pellets`)
			if tick == (Config.Food.Thrown.Max - 5) * THROW.CooldownTicks then
				check.equal(world.Food:Has(first), true, "the first one, while there is room")
			end
		end
		check.that(thrownPellets(world) > Config.Food.Thrown.Max - 10, "too few")
	end)

	test("when all the thrown mass is on the floor, each throw takes a different pellet", function()
		local world = newWorld()
		for pellet = Config.Food.Count + 1, Pellets.COUNT do
			world.Food:Place(pellet, -500, 0)
		end
		local colony = add(world, 1, { 0, 0, 2000 })
		colony.Intent = { X = 900, Z = 0, Actions = Intent.THROW }
		for _ = 1, THROW.FlightTicks do
			world:Step()
		end
		local flying = {}
		for _, throw in world:Flights() do
			check.equal(flying[throw.Pellet], nil, "a pellet that flies twice at the same time")
			flying[throw.Pellet] = true
		end
		check.that(#world:Flights() > 2, "there are not enough throws")
	end)

	test("nothing lands outside the arena", function()
		local world = newWorld()
		local colony = add(world, 1, { 580, 0, 200 })
		for tick = 1, 60 do
			colony.Intent = { X = 900, Z = tick * 10 - 300, Actions = Intent.THROW }
			world:Step()
			for _, throw in take(world, "Throw") do
				check.that(math.sqrt(throw.X ^ 2 + throw.Z ^ 2) < Config.Arena.Radius - 4, "outside")
			end
		end
	end)

	-- Crystals

	test("small cells go through a crystal and big ones are shattered", function()
		local limit = (CRYSTALS.Radius / CELL.RadiusScale) ^ 2
		local world = crystalWorld(0, 0)
		local small = add(world, 1, { 0, 0, limit - 2 })
		for _ = 1, 30 do
			world:Step()
		end
		check.equal(#small.Pieces, 1)
		check.equal(world.Crystals:IsStanding(1), true)
		world:RemoveColony(1)

		local big = add(world, 2, { 0, 0, limit + 2 })
		local id = big.Pieces[1].Id
		world:Step()
		check.equal(world.Crystals:IsStanding(1), false)
		check.that(#big.Pieces > 1, "it was not shattered")
		local events = take(world, "Break")
		check.equal(#events, 1)
		check.equal(events[1].Crystal, 1)
		check.equal(events[1].CellId, id)
	end)

	test("shattering keeps all the mass, between the cells and what is thrown around", function()
		for _, mass in { 170, 300, 900, 4000, 12000 } do
			local world = crystalWorld(0, 0)
			local colony = add(world, 1, { 0, 0, mass, 0 }) -- it could join another one at any time
			world:Step()
			local pellets = #world:Flights()
			check.near(totalMass(world) + pellets * Config.Food.Thrown.Mass, mass, mass * 1e-3, "total mass")
			check.between(pellets, 1, CRYSTALS.MaxSpill, "pellets")
			check.between(#colony.Pieces, 2, 1 + CRYSTALS.Shards, `cells of one of {mass}`)
			local slots = {}
			for _, piece in colony.Pieces do
				check.that(piece.Mass >= CELL.StartMass - 1e-6, `a cell of {piece.Mass}`)
				check.that(piece.MergeTick > world.Tick + 100, "they could join again at once")
				check.equal(slots[piece.Slot], nil)
				slots[piece.Slot] = true
			end
			-- Each one goes in its own direction.
			for _ = 1, 20 do
				world:Step()
			end
			for index, piece in colony.Pieces do
				for other = index + 1, #colony.Pieces do
					local distance =
						math.sqrt((piece.X - colony.Pieces[other].X) ^ 2 + (piece.Z - colony.Pieces[other].Z) ^ 2)
					check.that(distance > 10, "two shards in the same place")
				end
			end
		end
	end)

	test("a player with all their cells only loses mass with a crystal", function()
		local world = crystalWorld(0, 0)
		local places = { { 0, 0, 900 } }
		for index = 2, MAX_PIECES do
			places[index] = { 200 + index * 30, 0, 50 }
		end
		local colony = add(world, 1, table.unpack(places))
		world:Step()
		check.equal(#colony.Pieces, MAX_PIECES)
		check.equal(world.Crystals:IsStanding(1), false)
		check.between(colony.Pieces[1].Mass, 700, 850)
	end)

	test("a broken crystal grows again somewhere else, away from everybody", function()
		local world = crystalWorld(0, 0)
		local colony = add(world, 1, { 0, 0, 900 })
		world:Step()
		local ticks = CRYSTALS.RegrowSeconds * TICK_RATE
		check.equal(world._regrowTicks[1], world.Tick + ticks)
		for _ = 1, ticks - 1 do
			world:Step()
			check.equal(world.Crystals:IsStanding(1), false)
		end
		take(world, "Grow")
		world:Step()
		check.equal(world.Crystals:IsStanding(1), true)
		local event = take(world, "Grow")[1]
		local x, z = world.Crystals:At(1, world.Tick)
		check.near(event.X, x, 1e-9)
		check.near(event.Z, z, 1e-9)
		for _, piece in colony.Pieces do
			check.that(math.sqrt((piece.X - x) ^ 2 + (piece.Z - z) ^ 2) > piece.Radius, "over a cell")
		end
	end)

	test("thrown mass pushes a crystal, which can be used against others", function()
		local world = crystalWorld(60, 0)
		local thrower = add(world, 1, { 0, 0, 100 })
		local victim = add(world, 2, { 60 + CRYSTALS.PushDistance + 22, 0, 900 })
		thrower.Intent = { X = 100, Z = 0, Actions = Intent.THROW }
		world:Step()
		thrower.Intent = { X = 0, Z = 0, Actions = 0 }
		local throw = take(world, "Throw")[1]
		check.equal(throw.Crystal, 1)
		check.between(throw.X, 60 - CRYSTALS.Radius - 1, 60 + 1, "it stops at the crystal")
		for _ = 1, THROW.FlightTicks do
			world:Step()
		end
		check.near((world.Crystals:Destination(1)), 60 + CRYSTALS.PushDistance, 0.02)
		check.near((world.Crystals:At(1, world.Tick)), 60, 1, "it starts from where it was")
		check.equal(#world:Flights(), 0)
		check.equal(thrownPellets(world), 0, "the pellet is used up")
		for _ = 1, CRYSTALS.PushTicks do
			world:Step()
		end
		check.equal(world.Crystals:IsStanding(1), false, "the crystal is still there")
		check.that(#victim.Pieces > 1, "the victim is in one piece")
	end)

	test("two hits in a row push a crystal twice as far, and none when it breaks before", function()
		local function throwAt(world: any, times: number)
			local thrower = add(world, 1, { 0, 0, 200 })
			for tick = 1, times * THROW.CooldownTicks do
				thrower.Intent =
					{ X = 100, Z = 0, Actions = if tick % THROW.CooldownTicks == 1 then Intent.THROW else 0 }
				world:Step()
			end
			thrower.Intent = { X = -300, Z = 0, Actions = 0 }
		end
		local world = crystalWorld(60, 0)
		throwAt(world, 2)
		for _ = 1, THROW.FlightTicks do
			world:Step()
		end
		check.equal(#take(world, "Push"), 2)
		check.near((world.Crystals:Destination(1)), 60 + 2 * CRYSTALS.PushDistance, 0.05)

		world = crystalWorld(60, 0)
		throwAt(world, 1)
		world.Crystals:Break(1)
		for _ = 1, THROW.FlightTicks do
			world:Step()
		end
		check.equal(#take(world, "Push"), 0, "a broken crystal has been pushed")
		check.equal(world.Crystals:IsStanding(1), false)
		check.equal(thrownPellets(world), 0)
	end)

	test("a crystal never leaves the arena", function()
		local edge = Config.Arena.Radius
		local world = crystalWorld(edge - 30, 0)
		local thrower = add(world, 1, { edge - 70, 0, 100 })
		for tick = 1, 200 do
			thrower.Pieces[1].X, thrower.Pieces[1].Z = edge - 70, 0
			calm:Require("Shared/Simulation/Body").setMass(thrower.Pieces[1], 100)
			thrower.Intent = { X = 2 * edge, Z = 0, Actions = if tick < 160 then Intent.THROW else 0 }
			world:Step()
		end
		local x, z = world.Crystals:At(1, world.Tick)
		check.near(math.sqrt(x * x + z * z), edge - CRYSTALS.Radius, 0.05)
	end)

	-- Whirlpools

	test("a whirlpool throws away as food what it takes from the cells", function()
		local world = newWorld(complete)
		for index = 1, world.Crystals.COUNT do
			world.Crystals:Break(index)
			world._regrowTicks[index] = math.huge
		end
		local Whirlpools = complete:Require("Shared/Simulation/Whirlpools")
		local radius = Config.Hazards.Whirlpools.Radius
		local colony = add(world, 1, { 0, 0, 3000 })
		local thrown, before = 0, 0
		for _ = 1, 20 * TICK_RATE do
			-- It stays in the eye.
			local x, z = Whirlpools.place(world.Ground, 1, world.Tick + 1)
			local piece = colony.Pieces[1]
			piece.X, piece.Z, piece.VX, piece.VZ = x, z, 0, 0
			colony.Intent.X, colony.Intent.Z = x, z
			world:Step()
			for _, throw in take(world, "Throw") do
				thrown += 1
				check.equal(throw.CellId, 0, "somebody is blamed")
				local distance = math.sqrt((throw.X - x) ^ 2 + (throw.Z - z) ^ 2)
				check.that(distance > radius, `thrown at {distance} studs`)
			end
			before = colony.Mass
		end
		local lost = 3000 - before
		-- Part of it is what every cell loses with time.
		local decay = 20 * CELL.DecayRate * 2600
		check.that(lost > 1000, `it only lost {lost}`)
		-- With such a big cell, it takes more than what it has time to throw.
		check.between(thrown * Config.Food.Thrown.Mass, 0.4 * (lost - decay), lost, "mass thrown away")
		-- And then it stops.
		world:RemoveColony(1)
		for _ = 1, 60 * TICK_RATE do
			world:Step()
			thrown += #take(world, "Throw")
		end
		check.that(thrown * Config.Food.Thrown.Mass <= lost, `it took {lost} and gave {thrown * 10}`)
	end)

	-- The arenas of the other modes

	test("each arena has the crystals of its mode, and all of its food inside", function()
		local open = Engine.new():Sandbox()
		local Food = open:Require("Shared/Config").Food
		local slots = open:Require("Shared/Simulation/Pellets").COUNT
		for mode, rules in open:Require("Shared/Config").Modes do
			local world = newWorld(open, mode)
			local standing, food = 0, 0
			for index = 1, world.Crystals.COUNT do
				if world.Crystals:IsStanding(index) then
					standing += 1
					local x, z = world.Crystals:At(index, 0)
					check.that(math.sqrt(x * x + z * z) + CRYSTALS.Radius < rules.Radius, `a crystal out of {rules.Id}`)
				end
			end
			for pellet = 1, slots do
				food += if world.Food:Has(pellet) then 1 else 0
			end
			check.equal(standing, rules.Crystals, `crystals of {rules.Id}`)
			check.near(food, rules.Food * Food.Count, 3, `food of {rules.Id}`)
		end
	end)

	test("a border that closes breaks for good the crystals that it touches", function()
		local mode = play.modeOf(complete, "LastCell")
		local rules = Config.Modes[mode]
		local world = newWorld(complete, mode)
		world.Ground.CloseTick = 0
		local closing = rules.Round.Closing
		local broken = 0
		for _ = 1, closing.Seconds * TICK_RATE do
			world:Step()
			local radius = world.Ground:RadiusAt(world.Tick)
			for _, event in world:TakeEvents() do
				if event.Kind == "Break" then
					broken += 1
					check.equal(event.CellId, 0, "somebody is blamed")
				end
				check.that(event.Kind ~= "Grow", "it grows again")
			end
			for index = 1, world.Crystals.COUNT do
				if world.Crystals:IsStanding(index) then
					local x, z = world.Crystals:At(index, world.Tick)
					check.that(math.sqrt(x * x + z * z) + CRYSTALS.Radius < radius + 2, "a crystal across the border")
				end
			end
		end
		check.that(broken >= rules.Crystals * 0.7, `only {broken} crystals are gone`)
	end)

	test("what is thrown or pushed while the border closes stays inside it", function()
		local mode = play.modeOf(glass, "LastCell")
		-- An arena that is half closed, without any crystal.
		local function closedWorld(): (any, number)
			local world = newWorld(glass, mode)
			for index = 1, world.Crystals.COUNT do
				world.Crystals:Break(index)
				world._regrowTicks[index] = math.huge
			end
			world.Ground.CloseTick = 0
			world.Tick = Config.Modes[mode].Round.Closing.Seconds * TICK_RATE / 2
			return world, world.Ground:RadiusAt(world.Tick)
		end
		local function far(event: any): number
			return math.sqrt(event.X ^ 2 + event.Z ^ 2)
		end

		local thrown = 0
		for turn = 1, 6 do
			local world, edge = closedWorld()
			local angle = turn * math.pi / 3
			local x, z = (edge - 60) * math.cos(angle), (edge - 60) * math.sin(angle)
			world.Crystals:Place(1, x, z)
			play.add(glass, world, 1, { x, z, 3000 })
			world:Step()
			for _, throw in take(world, "Throw") do
				local limit = world.Ground:RadiusAt(world.Tick) - Config.Food.BorderMargin
				check.that(far(throw) < limit + 0.05, "a pellet that lands outside")
				thrown += 1
			end
		end
		check.that(thrown > 60, `only {thrown} pellets`)

		local world, edge = closedWorld()
		world.Crystals:Place(1, edge - 60, 0)
		local thrower = play.add(glass, world, 1, { edge - 100, 0, 100 })
		local pushes = 0
		for tick = 1, 60 do
			thrower.Intent = { X = 2 * edge, Z = 0, Actions = if tick < 30 then Intent.THROW else 0 }
			world:Step()
			for _, push in take(world, "Push") do
				local limit = world.Ground:RadiusAt(world.Tick) - CRYSTALS.Radius
				check.that(far(push) < limit + 0.05, "a crystal that is pushed outside")
				pushes += 1
			end
		end
		check.that(pushes > 0, "nobody pushed the crystal")
	end)

	test("the shards of each arena wait as long as its mode says", function()
		for mode, rules in Config.Modes do
			local world = newWorld(glass, mode)
			local x, z = world.Crystals:At(1, 0)
			local colony = play.add(glass, world, 1, { x, z, 1200 })
			world:Step()
			check.that(#colony.Pieces > 1, `it is in one piece in {rules.Id}`)
			for _, piece in colony.Pieces do
				local wait = piece.MergeTick - world.Tick
				local radius = colony.Pieces[1].Radius
				check.equal(wait, CellMath.mergeTicks(radius, rules.Merge), `wait in {rules.Id}`)
			end
		end
	end)

	test("an arena that starts over is as if it was new", function()
		local everything = Engine.new():Sandbox()
		local open = everything:Require("Shared/Config")
		local mode = play.modeOf(everything, "LastCell")
		local world = newWorld(everything, mode)
		local colony = play.add(everything, world, 1, { 0, 0, 3000 })
		play.add(everything, world, 2, { 5, 0, 60 })
		play.add(everything, world, 3, { 200, 0, 60 })
		world.Ground.CloseTick = 0
		colony.Intent = { X = 300, Z = 0, Actions = Intent.THROW }
		for _ = 1, 100 * TICK_RATE do
			everything:Require("Shared/Simulation/Body").setMass(colony.Pieces[1], 3000)
			world:Step()
		end
		check.that(#world:Flights() > 0, "nothing was thrown")
		check.that(#world.Cells > 0, "there was nobody")
		world.Ground.CloseTick = math.huge
		world:Reset()
		check.equal(#world.Cells, 0, "cells")
		check.equal(next(world.Colonies), nil, "colonies")
		check.equal(#world:TakeEvents(), 0, "events")
		check.equal(#world:TakeDeaths(), 0, "deaths")
		check.equal(#world:Flights(), 0, "mass in the air")
		local food, thrown, crystals = 0, 0, 0
		for pellet = 1, everything:Require("Shared/Simulation/Pellets").COUNT do
			if world.Food:Has(pellet) then
				food += 1
				thrown += if pellet > open.Food.Count then 1 else 0
			end
		end
		for index = 1, world.Crystals.COUNT do
			crystals += if world.Crystals:IsStanding(index) then 1 else 0
		end
		check.equal(crystals, open.Modes[mode].Crystals, "crystals")
		check.equal(thrown, 0, "thrown mass on the floor")
		check.equal(food, open.Food.Count, "food")
		-- And it goes on as usual.
		for _ = 1, 200 do
			world:Step()
		end
		check.equal(#world:Flights(), 0)
	end)

	-- Everything together

	-- A crowd that goes anywhere, divides and throws at random.
	local function crowd(machine: any, owners: number, seed: number, mode: number?): (any, () -> ())
		local source = Engine.new({ Seed = seed })
		local function chance(): number
			return source:Random()
		end
		local world = play.newWorld(machine, chance, mode)
		local function step()
			for owner = 1, owners do
				local colony = world.Colonies[owner]
				if colony == nil then
					world:AddColony(owner, 20 + 900 * chance() ^ 3)
				elseif world.Tick % 20 == owner % 20 then
					local angle, far = 2 * math.pi * chance(), 600 * math.sqrt(chance())
					colony.Intent.X, colony.Intent.Z = far * math.cos(angle), far * math.sin(angle)
				end
				if colony then
					local luck = chance()
					colony.Intent.Actions = if luck < 0.004 then Intent.SPLIT elseif luck < 0.03 then Intent.THROW else 0
				end
			end
			world:Step()
		end
		return world, step
	end

	local busy = Engine.new():Sandbox()

	local function keepsEveryRule(mode: number, seconds: number): { [string]: number }
		local world, step = crowd(busy, 24, 77, mode)
		local Food, rules = Config.Food, Config.Modes[mode]
		local happened = {}
		if rules.Round and rules.Round.Closing then
			world.Ground.CloseTick = 10 * TICK_RATE
		end
		for _ = 1, seconds * TICK_RATE do
			step()
			local fed: { [number]: boolean } = {} -- the cells that have grown on this tick
			for _, event in world:TakeEvents() do
				happened[event.Kind] = (happened[event.Kind] or 0) + 1
				check.equal(event.Tick, world.Tick)
				fed[event.By or event.CellId or 0] = true
			end
			for _, death in world:TakeDeaths() do
				happened.Death = (happened.Death or 0) + 1
				check.equal(#death.Colony.Pieces, 0)
				check.equal(world.Colonies[death.Colony.Owner], nil)
				check.that(death.By ~= death.Colony.Owner, "absorbed by itself")
			end
			local ids: { [number]: boolean } = {}
			for _, cell in world.Cells do
				check.equal(ids[cell.Id], nil, "repeated id")
				ids[cell.Id] = true
				check.equal(cell.Gone, nil, "an absorbed cell is still there")
				-- One that has just grown next to the border goes in on the next tick.
				local over = math.sqrt(cell.X ^ 2 + cell.Z ^ 2) + cell.Radius - world.Ground:RadiusAt(world.Tick)
				check.that(over < (if fed[cell.Id] then cell.Radius else 1e-6), `a cell is outside by {over}`)
				check.between(cell.Mass, CELL.StartMass - THROW.Cost, CELL.MaxMass)
			end
			for _, colony in world.Colonies do
				check.between(#colony.Pieces, 1, rules.MaxPieces)
			end
			if world.Tick % 100 == 0 then
				local pellets = 0
				for pellet = 1, Food.Count do
					pellets += if world.Food:Has(pellet) then 1 else 0
				end
				if world.Ground.CloseTick == math.huge then
					check.equal(pellets, math.round(rules.Food * Food.Count), `food of {rules.Id}`)
				end
				check.that(thrownPellets(world) <= Food.Thrown.Max, "too much thrown mass")
			end
		end
		return happened
	end

	test("two minutes of a crowded arena keep every rule", function()
		local happened = keepsEveryRule(1, 120)
		for _, kind in { "Bite", "Eaten", "Throw", "Absorb", "Break", "Grow", "Push", "Death" } do
			check.that((happened[kind] or 0) > 0, `no {kind} in two minutes`)
		end
	end)

	test("a minute of the other modes keeps every rule too, and so does an arena that closes", function()
		for mode, rules in Config.Modes do
			if mode > 1 then
				local happened = keepsEveryRule(mode, if rules.Round then 100 else 50)
				check.that(happened.Death > 5, `hardly anything happened in {rules.Id}`)
			end
		end
	end)

	test("the same seed gives the same arena", function()
		local one, stepOne = crowd(busy, 16, 5)
		local two, stepTwo = crowd(busy, 16, 5)
		for _ = 1, 600 do
			stepOne()
			stepTwo()
		end
		check.equal(#one.Cells, #two.Cells)
		for index, cell in one.Cells do
			local same = two.Cells[index]
			check.that(cell.Id == same.Id and cell.X == same.X and cell.Mass == same.Mass, "different cells")
		end
	end)

	test("with the first message and the events, a client has the same food and crystals", function()
		local ArenaCodec = busy:Require("Shared/Net/ArenaCodec")
		local EventCodec = busy:Require("Shared/Net/EventCodec")
		local FoodField = busy:Require("Shared/Simulation/FoodField")
		local Crystals = busy:Require("Shared/Simulation/Crystals")
		local world, step = crowd(busy, 20, 31)
		-- It arrives when the arena has been busy for a while, with mass in the air.
		for _ = 1, 700 do
			step()
		end
		world:TakeEvents()
		local food, crystals = FoodField.new(), Crystals.new()
		ArenaCodec.decode(ArenaCodec.encode(world.Food, world.Crystals), food, crystals)
		local flying = {}
		local function hear(packet: buffer)
			for _, event in EventCodec.decode(packet) do
				if event.Kind == "Bite" then
					food:Place(event.Pellet, event.X, event.Z)
				elseif event.Kind == "Eaten" then
					flying[event.Pellet] = nil
					food:Remove(event.Pellet)
				elseif event.Kind == "Throw" then
					food:Remove(event.Pellet)
					flying[event.Pellet] = event
				elseif event.Kind == "Break" then
					crystals:Break(event.Crystal)
				elseif event.Kind == "Grow" then
					crystals:Place(event.Crystal, event.X, event.Z)
				elseif event.Kind == "Push" then
					crystals:Push(event.Crystal, event.Tick, event.X, event.Z)
				end
			end
		end
		hear(EventCodec.encode(world.Tick, world:Flights()))
		for _ = 1, 1500 do
			step()
			step()
			hear(EventCodec.encode(world.Tick, world:TakeEvents()))
			for pellet, event in flying do
				if world.Tick >= event.Tick + THROW.FlightTicks then
					flying[pellet] = nil
					if event.Crystal == 0 then
						food:Place(pellet, event.X, event.Z)
					end
				end
			end
		end
		for pellet = 1, Pellets.COUNT do
			check.equal(food:Has(pellet), world.Food:Has(pellet), `pellet {pellet}`)
			if food:Has(pellet) then
				check.near(food.X[pellet], world.Food.X[pellet], 1e-9)
				check.near(food.Z[pellet], world.Food.Z[pellet], 1e-9)
			end
		end
		for index = 1, Crystals.COUNT do
			check.equal(crystals:IsStanding(index), world.Crystals:IsStanding(index), `crystal {index}`)
			if crystals:IsStanding(index) then
				local x, z = crystals:At(index, world.Tick)
				local actualX, actualZ = world.Crystals:At(index, world.Tick)
				check.near(x, actualX, 0.02)
				check.near(z, actualZ, 0.02)
			end
		end
	end)
end
