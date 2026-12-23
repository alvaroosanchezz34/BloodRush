--[[
	Wild cells: what they decide and how many of them there are.
]]

local Engine = require("../harness/Engine")
local check = require("../harness/check")
local play = require("../harness/play")

return function(test)
	local engine = Engine.new({ Seed = 8 })
	local function random(): number
		return engine:Random()
	end

	local calm = Engine.new({ Pellets = 2, Hazards = false }):Sandbox()
	local complete = Engine.new({ Pellets = 0 }):Sandbox()
	local Config = calm:Require("Shared/Config")
	local BOTS = Config.Bots
	local POPULATION = Config.Modes[1].Population
	local TICK_RATE = Config.Net.TickRate
	local EDGE = Config.Arena.Radius - 40

	-- An arena with a wild cell (owner 1) and somebody who does not move, or nobody. It is
	-- as cautious as possible and always hungry, unless its character says something else.
	local function scene(
		machine: any,
		wild: { number },
		other: { number }?,
		character: { Caution: number?, Ambition: number?, Courage: number? }?,
		place: any?
	): (any, any, any, (ticks: number) -> ())
		local world = place or play.newWorld(machine, random)
		for pellet = 1, machine:Require("Shared/Config").Food.Count do
			world.Food:Place(pellet, -EDGE, pellet * 10)
		end
		local colony = play.add(machine, world, 1, wild)
		local brain = machine:Require("Server/World/WildBrain").new(world, 1, random)
		brain._caution = character and character.Caution or 1
		brain._ambition = character and character.Ambition or math.huge
		brain._courage = character and character.Courage or brain._courage
		local still = if other then play.add(machine, world, 2, other) else nil
		local function run(ticks: number)
			for _ = 1, ticks do
				if world.Colonies[1] then
					local x, z, actions = brain:Consume(world.Tick + 1)
					colony.Intent.X, colony.Intent.Z, colony.Intent.Actions = x, z, actions
				end
				world:Step()
			end
		end
		return world, colony, still, run
	end
	local function distance(a: any, b: any): number
		return math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2)
	end

	test("it runs away from whoever can absorb it", function()
		for angle = 0, 330, 30 do
			local x, z = 45 * math.cos(math.rad(angle)), 45 * math.sin(math.rad(angle))
			local _, wild, hunter, run = scene(calm, { x, z, 30 }, { 0, 0, 400 })
			run(45)
			check.that(#wild.Pieces == 1, "it was absorbed")
			check.that(distance(wild.Pieces[1], hunter.Pieces[1]) > 80, `it is still close ({angle} degrees)`)
		end
	end)

	test("it does not go into the border to escape", function()
		local function escape(world: any, edge: number, name: string)
			local _, wild, hunter, run = scene(calm, { edge, 0, 30 }, { edge - 55, 0, 200 }, nil, world)
			-- Somebody who goes after it all the time, almost as fast.
			for _ = 1, 240 do
				local prey, piece = wild.Pieces[1], hunter.Pieces[1]
				check.that(prey, `it was caught in {name}`)
				local gap = distance(prey, piece)
				piece.X += (prey.X - piece.X) / gap * 0.9
				piece.Z += (prey.Z - piece.Z) / gap * 0.9
				run(1)
			end
			check.that(distance(wild.Pieces[1], { X = edge, Z = 0 }) > 60, `it stays in the same corner of {name}`)
		end
		escape(play.newWorld(calm, random), EDGE, "the usual arena")
		-- Also when the border is no longer where it was.
		local mode = play.modeOf(calm, "LastCell")
		for turn = 1, 5 do
			local closing = play.newWorld(calm, random, mode)
			closing.Ground.CloseTick = 0
			closing.Tick = math.round(Config.Modes[mode].Round.Closing.Seconds * TICK_RATE * (0.2 + 0.1 * turn))
			escape(closing, closing.Ground:RadiusAt(closing.Tick) - 40, `an arena that closes, {turn}`)
		end
	end)

	test("it neither fears nor hunts the members of its team", function()
		-- 1 when it goes straight to the other one, -1 when it runs away from them.
		local function react(team: number, x: number, z: number, mass: number): number
			local world, wild, still, run = scene(calm, { 0, 0, 200 }, { x, z, mass })
			wild.Team, still.Team = 1, team
			world:Step()
			run(10)
			local piece, target = wild.Pieces[1], still.Pieces[1]
			if target == nil then
				return 1 -- it has already caught them
			end
			local dx, dz = target.X - piece.X, target.Z - piece.Z
			return (piece.VX * dx + piece.VZ * dz) / math.sqrt((piece.VX ^ 2 + piece.VZ ^ 2) * (dx * dx + dz * dz))
		end
		local BIG, SMALL = 900, 40
		check.that(react(2, 80, 0, BIG) < -0.9, "it does not run away from another team")
		check.that(react(2, 50, 0, SMALL) > 0.9, "it does not hunt another team")
		-- It wanders, and by chance it can go in the same direction.
		local fled, hunted = 0, 0
		for turn = 1, 12 do
			local x, z = math.cos(turn), math.sin(turn)
			fled += if react(1, 80 * x, 80 * z, BIG) < -0.97 then 1 else 0
			hunted += if react(1, 50 * x, 50 * z, SMALL) > 0.97 then 1 else 0
		end
		check.that(fled <= 6 and hunted <= 6, `of 12, it has run away {fled} times and hunted {hunted}`)
	end)

	test("it hunts somebody smaller and absorbs them", function()
		local world, _, _, run = scene(calm, { 0, 0, 200 }, { 50, 20, 40 })
		run(150)
		check.equal(world.Colonies[2], nil, "the prey")
		check.equal(#world:TakeDeaths(), 1)
	end)

	test("it leaves in peace who is protected, too similar or too far away", function()
		local function approaches(other: { number }, shield: boolean?): boolean
			local world, wild, still, run = scene(calm, { 0, 0, 200 }, other)
			if shield then
				still.ShieldTick = 1e9
			end
			world:Step()
			run(12)
			if world.Colonies[2] == nil then
				return true -- it has already caught them
			end
			-- Without anything to do it wanders, so only a straight line counts.
			local piece, target = wild.Pieces[1], still.Pieces[1]
			local x, z = target.X - piece.X, target.Z - piece.Z
			return (piece.VX * x + piece.VZ * z) / math.sqrt((piece.VX ^ 2 + piece.VZ ^ 2) * (x * x + z * z)) > 0.97
		end
		check.equal(approaches({ 50, 20, 40 }), true, "a normal prey")
		local shielded, similar, barely, far = 0, 0, 0, 0
		for turn = 1, 12 do
			local x, z = math.cos(turn), math.sin(turn)
			shielded += if approaches({ 50 * x, 50 * z, 40 }, true) then 1 else 0
			similar += if approaches({ 50 * x, 50 * z, 170 }) then 1 else 0
			-- It could absorb this one, but by the time that it arrives perhaps it cannot.
			barely += if approaches({ 50 * x, 50 * z, 150 }) then 1 else 0
			far += if approaches({ 300 * x, 300 * z, 40 }) then 1 else 0
		end
		check.that(shielded <= 6 and similar <= 6, `{shielded} protected and {similar} similar of 12`)
		check.that(barely <= 6 and far <= 6, `{barely} barely smaller and {far} far away of 12`)
	end)

	test("it does not fear somebody bigger with a shield, who cannot absorb anybody", function()
		for _, shield in { true, false } do
			local world, wild, still, run = scene(calm, { 45, 0, 30 }, { 0, 0, 400 })
			world.Food:Place(1, 28, 0)
			still.ShieldTick = if shield then math.huge else 0
			run(45)
			check.equal(wild.Pellets, if shield then 1 else 0, `food next to them (shield: {shield})`)
		end
	end)

	test("it leaves alone who has just begun until they have grown, and never again after that", function()
		-- How many of twelve are absorbed by a hungry one next to them.
		local function caught(prepare: (still: any) -> ()): number
			local count = 0
			for turn = 1, 12 do
				local x, z = 50 * math.cos(turn), 50 * math.sin(turn)
				local world, _, still, run = scene(calm, { 0, 0, 200 }, { x, z, 40 })
				prepare(still)
				run(150)
				count += if world.Colonies[2] == nil then 1 else 0
			end
			return count
		end
		check.equal(
			caught(function(still)
				still.Spared, still.BestMass = 41, 40
			end),
			0,
			"smaller than that"
		)
		check.equal(
			caught(function(still)
				still.Spared, still.BestMass = 40, 40
			end),
			12,
			"as big as that"
		)
		-- Throwing mass away does not bring the peace back.
		check.equal(
			caught(function(still)
				still.Spared, still.BestMass = 41, 60
			end),
			12,
			"smaller than before"
		)
	end)

	test("it goes round who has just begun instead of running over them", function()
		-- They are in a straight line between a big one and its prey. Returns how close it goes,
		-- measured in its own radius, and how many times out of eight it gets what it wants.
		local function cross(spared: number, shield: boolean): (number, number)
			local least, caught = math.huge, 0
			for turn = 1, 8 do
				local x, z = math.cos(turn), math.sin(turn)
				local world, wild, still, run = scene(calm, { 0, 0, 600 }, { 55 * x, 55 * z, 20 }, { Courage = 0 })
				play.add(calm, world, 3, { 105 * x, 105 * z, 60 })
				still.Spared, still.BestMass = spared, 20
				still.ShieldTick = if shield then math.huge else 0
				for _ = 1, 240 do
					run(1)
					if world.Colonies[2] == nil then
						least = 0
						break
					end
					local piece = wild.Pieces[1]
					least = math.min(least, distance(piece, still.Pieces[1]) / piece.Radius)
				end
				caught += if world.Colonies[3] == nil then 1 else 0
			end
			return least, caught
		end
		for _, shield in { true, false } do
			local least, caught = cross(60, shield)
			check.that(least > 1, `it goes over them ({least} of its radius, shield: {shield})`)
			check.equal(caught, 8, `prey absorbed (shield: {shield})`)
		end
		check.that((cross(0, true)) < 0.5, "a shield alone is no obstacle")
	end)

	test("it runs away from who has just begun, if they are bigger", function()
		local _, wild, still, run = scene(calm, { 45, 0, 30 }, { 0, 0, 100 })
		still.Spared, still.BestMass = 150, 100
		run(45)
		check.equal(#wild.Pieces, 1, "it was absorbed")
		check.that(distance(wild.Pieces[1], still.Pieces[1]) > 75, "it is still close")
	end)

	test("the brave ones divide to catch somebody", function()
		local jumps = 0
		for _ = 1, 20 do
			local _, wild, _, run = scene(calm, { 0, 0, 200 }, { 35, 0, 40 })
			run(8)
			jumps += if #wild.Pieces > 1 then 1 else 0
		end
		check.that(jumps > 3, `only {jumps} of 20 did it`)
		-- But never when the halves would be too small to absorb it.
		for _ = 1, 20 do
			local _, wild, _, run = scene(calm, { 0, 0, 200 }, { 35, 0, 100 })
			run(8)
			check.equal(#wild.Pieces, 1)
		end
	end)

	test("it goes to the food around it", function()
		local world, wild, _, run = scene(calm, { 0, 0, 20 })
		world.Food:Place(1, 30, 10)
		world.Food:Place(2, 0, -20)
		run(100)
		check.that(wild.Pellets >= 2, `it has only eaten {wild.Pellets}`)
	end)

	test("one that is big enough goes round the crystals", function()
		local function breaks(mass: number): number
			local broken = 0
			for turn = 1, 8 do
				-- A prey just behind a crystal.
				local x, z = math.cos(turn), math.sin(turn)
				local world, _, _, run = scene(complete, { 0, 0, mass }, { 105 * x, 105 * z, 60 }, { Courage = 0 })
				for index = 1, world.Crystals.COUNT do
					world.Crystals:Break(index)
					world._regrowTicks[index] = math.huge
				end
				world.Crystals:Place(1, 60 * x, 60 * z)
				run(240)
				broken += if world.Crystals:IsStanding(1) then 0 else 1
				check.equal(world.Colonies[2], nil, "the prey")
			end
			return broken
		end
		check.equal(breaks(600), 0, "crystals broken")
	end)

	test("one that has enough leaves the others alone and throws away what is left", function()
		local hunted, thrown, eaten = 0, 0, 0
		for turn = 1, 12 do
			local x, z = math.cos(turn), math.sin(turn)
			local world, wild, still, run = scene(
				calm,
				{ 0, 0, 400 },
				{ 60 * x, 60 * z, 40 },
				{ Caution = 1, Ambition = 150 }
			)
			run(300)
			hunted += if world.Colonies[2] ~= still then 1 else 0
			for _, event in world:TakeEvents() do
				thrown += if event.Kind == "Throw" then 1 else 0
				eaten += if event.Kind == "Eaten" then 1 else 0
			end
			check.between(wild.Mass, 150 - Config.Cell.Throw.Cost, 450)
		end
		check.that(hunted <= 6, `{hunted} of 12 were absorbed`) -- it can still run over somebody
		check.between(thrown / 12, 3, 12, "pellets thrown in ten seconds")
		check.that(eaten < thrown / 3, `it eats again {eaten} of the {thrown} that it throws`)
		-- And once there is nothing left to throw it goes on as usual.
		local world, wild, _, run = scene(calm, { 0, 0, 100 }, nil, { Caution = 1, Ambition = 150 })
		world.Food:Place(1, 30, 10)
		run(60)
		check.that(wild.Pellets > 0, "it does not eat any more")
	end)

	test("a careless one is easier to catch, and all of them are with time", function()
		local function runsAway(caution: number): number
			local world, wild, hunter, run = scene(calm, { 45, 0, 30 }, { 0, 0, 400 }, { Caution = caution })
			run(30)
			return if world.Colonies[1] then distance(wild.Pieces[1], hunter.Pieces[1]) - 45 else -45
		end
		local cautious, careless = 0, 0
		for _ = 1, 40 do
			cautious += runsAway(1) / 40
			careless += runsAway(0) / 40
		end
		check.that(cautious > 15, `the cautious one goes {cautious} studs away`)
		check.that(careless < 0.7 * cautious, `the careless one goes {careless} studs away`)

		local world = play.newWorld(calm, random)
		local brain = calm:Require("Server/World/WildBrain").new(world, 1, random)
		world:AddColony(1, 100)
		brain._caution = 1
		for tick = 1, BOTS.CarelessSeconds * TICK_RATE / 2 do
			brain:Consume(tick)
		end
		check.near(brain._caution, 0.5, 0.01, "half of the time")
		for tick = 1, BOTS.CarelessSeconds * TICK_RATE do
			brain:Consume(world.Tick + 1e6 + tick)
		end
		check.equal(brain._caution, 0)
	end)

	test("each one has its own character", function()
		local world = play.newWorld(calm, random)
		local small, big, brave, shy = 0, 0, 0, 0
		for _ = 1, 400 do
			local brain = calm:Require("Server/World/WildBrain").new(world, 1, random)
			check.between(brain._ambition, BOTS.Ambition.Min, BOTS.Ambition.Max)
			check.between(brain._courage, BOTS.Courage.Min, BOTS.Courage.Max)
			check.between(brain._caution, BOTS.Caution.Min, BOTS.Caution.Max)
			small += if brain._ambition < 250 then 1 else 0
			big += if brain._ambition > 700 then 1 else 0
			brave += if brain._courage > 0.7 then 1 else 0
			shy += if brain._caution > 0.7 then 1 else 0
		end
		check.between(small, 160, 260, "that want little")
		check.between(big, 40, 130, "that want a lot")
		check.between(brave, 80, 220, "brave ones")
		check.between(shy, 80, 220, "cautious ones")
	end)

	test("they keep the arena alive without anybody", function()
		local sandbox = Engine.new():Sandbox()
		local world = play.newWorld(sandbox, random)
		local WildBrain = sandbox:Require("Server/World/WildBrain")
		local brains, deaths, biggest = {}, 0, 0
		for _ = 1, 180 * TICK_RATE do
			for owner = 1, POPULATION do
				local colony = world.Colonies[owner]
				if colony == nil then
					colony = world:AddColony(owner, 20 + 100 * random())
					brains[owner] = WildBrain.new(world, owner, random)
				end
				local x, z, actions = brains[owner]:Consume(world.Tick + 1)
				check.that(x == x and z == z, "it wants to go nowhere")
				colony.Intent.X, colony.Intent.Z, colony.Intent.Actions = x, z, actions
			end
			world:Step()
			deaths += #world:TakeDeaths()
			biggest = math.max(biggest, world.Cells[1].Mass)
			world:TakeEvents()
		end
		check.between(deaths, 5, 150, "cells absorbed in three minutes")
		check.between(biggest, 200, 4000, "biggest cell")
	end)

	-- WildService

	local function wildContenders(server: any): { any }
		local list = {}
		for _, contender in server:Require("Server/Services/RosterService").Contenders do
			if contender.UserId == 0 then
				table.insert(list, contender)
			end
		end
		return list
	end

	test("they fill the arena and make room as players arrive", function()
		local run, server = play.start({ Wild = true, Pellets = 0, Hazards = false }, { {} })
		run:Run(5)
		check.equal(#wildContenders(server), POPULATION - 1, "with one player")
		local names, playing = {}, 0
		for _, contender in wildContenders(server) do
			check.that(table.find(BOTS.Names, contender.Name), `{contender.Name} is not in the list`)
			check.equal(names[contender.Name], nil, "repeated name")
			names[contender.Name] = true
			for kind, index in contender.Outfit do
				local item = server:Require("Shared/Progress/Items").at(kind, index)
				local from = item and item.Unlock.Kind
				check.that(item == nil or from == "Level" or from == "Chest", `it wears a trophy: {item and item.Id}`)
				check.that(item == nil or item.Rarity <= BOTS.BestRarity, `it wears something too good`)
			end
			playing += if play.serverWorld(server).Colonies[contender.Owner] then 1 else 0
		end
		-- Some of them may have been absorbed already.
		check.that(playing > 0.8 * POPULATION, `only {playing} of them are in the arena`)

		for index = 1, 9 do
			run:Join({ Name = `Guest{index}`, Fps = 20 })
		end
		run:Run(1)
		-- They do not vanish: each one goes away the next time that it is absorbed.
		check.between(#wildContenders(server), POPULATION - 6, POPULATION - 1, "just after nine more")
		local world = play.serverWorld(server)
		for _, contender in wildContenders(server) do
			world:RemoveColony(contender.Owner)
		end
		run:Run(2)
		check.equal(#wildContenders(server), POPULATION - 10, "with ten players")
		for index = 2, 9 do
			run:Leave(run.Clients[index])
		end
		run:Run(12)
		check.equal(#wildContenders(server), POPULATION - 2, "with two players")
		play.quiet(run)
	end)

	test("each mode says for how long a player is left alone, and it is longer in the first lives", function()
		local GUIDE = Config.Guide
		local lives = { 0, GUIDE.NewLives - 1, GUIDE.NewLives, 500 }
		for _, mode in Config.Modes do
			local data, saved, clients = Engine.newData(), {}, {}
			for index, count in lives do
				saved[`player_{index}`] = { Version = 2, Lives = count, LevelPaid = 1, Experience = 1 }
				clients[index] = { Fps = 20 }
			end
			play.fill(data, "Progress1", saved)
			local run, server = play.start({ Pellets = 0, Data = data }, clients)
			for _, client in run.Clients do
				client:Click(play.canvas(client).Menu[mode.Id])
				client:Click(play.canvas(client).Menu.Play)
			end
			run:Run(if mode.Round then 11 else 1)
			for index, client in run.Clients do
				local name = `{mode.Id} after {lives[index]} lives`
				local colony = play.colony(server, client)
				check.that(colony, `{name}: not playing`)
				local times = if lives[index] < GUIDE.NewLives then GUIDE.Mercy else 1
				check.equal(colony.Spared, mode.StartMass * mode.Mercy * times, name)
			end
			play.quiet(run)
		end
	end)

	test("one that is absorbed comes back later", function()
		local run, server = play.start({ Wild = true, Pellets = 0, Hazards = false }, { {} })
		run:Run(5)
		local world = play.serverWorld(server)
		local playing = {}
		for _, contender in wildContenders(server) do
			table.insert(playing, world.Colonies[contender.Owner])
		end
		local first, other = playing[1], playing[2]
		play.arrange(server, world, first, { 0, 0, 20 })
		play.arrange(server, world, other, { 3, 0, 900 })
		run:Run(0.2)
		check.equal(world.Colonies[first.Owner], nil)
		local back = false
		server:OnFrame(function()
			back = back or world.Colonies[first.Owner] ~= nil
		end)
		run:Run(BOTS.RespawnSeconds.Min - 1)
		check.equal(back, false, "too soon")
		run:Run(BOTS.RespawnSeconds.Max - BOTS.RespawnSeconds.Min + 2)
		check.equal(back, true, "it came back")
	end)

	test("absorbing any number of them counts, although all of them are nobody", function()
		local run, server, ana = play.start({ Wild = true, Pellets = 0, Hazards = false }, { {} })
		play.join(run, ana)
		local world = play.serverWorld(server)
		local COUNT = Config.Contest.SamePlayer.Times + 3
		for turn = 1, COUNT do
			play.put(server, ana, { 0, 0, 2000 })
			for _, contender in wildContenders(server) do
				local colony = world.Colonies[contender.Owner]
				if colony then
					play.arrange(server, world, colony, { 3, 0, 50 })
					break
				end
			end
			run:Run(0.2)
			check.that(play.colony(server, ana).Wild >= turn, `it counts {play.colony(server, ana).Wild} of {turn}`)
		end
		play.quiet(run)
	end)

	test("they can be turned off", function()
		local run, server = play.start({ Pellets = 0 }, { {} })
		run:Run(5)
		check.equal(#wildContenders(server), 0)
		check.equal(#play.serverWorld(server).Cells, 0)
	end)
end
