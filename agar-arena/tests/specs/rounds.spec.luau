--[[
	The ways to play, with the whole game running: going from one arena to another, rounds
	and teams.
]]

local check = require("../harness/check")
local play = require("../harness/play")

local canvas, checkQuiet, start, world = play.canvas, play.quiet, play.start, play.world

local TICK_RATE = 30

return function(test)
	-- The state of the round of an arena, as the client of somebody who is in it knows it.
	local function roundOf(client: any): any
		return client:Require("Client/Controllers/RoundController").Round
	end

	local function profileOf(client: any): any
		return client:Require("Client/Controllers/ProfileController").Profile
	end

	-- Presses the card of a way to play, and waits until they are there.
	local function choose(engine: any, mode: string, ...: any)
		for _, client in { ... } do
			play.dismiss(engine, client)
			if canvas(client).Summary.Visible then
				client:Click(canvas(client).Summary.Menu)
				engine:Run(0.1)
			end
			client:Click(canvas(client).Menu[mode])
		end
		engine:Run(1)
		for _, client in { ... } do
			check.equal(world(client).Ground.Rules.Id, mode, `the arena of {client.Player.Name}`)
		end
	end

	-- Goes to the arena of the last cell and waits until its round starts.
	local function startLastCell(engine: any, ...: any)
		choose(engine, "LastCell", ...)
		for _, client in { ... } do
			client:Click(canvas(client).Menu.Play)
		end
		engine:Run(11)
		for _, client in { ... } do
			check.that(world(client).Playing, `{client.Player.Name} is not playing`)
			play.stop(client)
		end
	end

	-- `winner` absorbs somebody, far away from the rest.
	local function absorb(engine: any, server: any, winner: any, loser: any)
		play.put(server, winner, { -200, -200, 900 })
		play.put(server, loser, { -196, -200, 40 })
		engine:Run(0.6)
		check.equal(play.colony(server, loser), nil, "still alive")
	end

	-- Arenas ----------------------------------------------------------------------

	test("each player only knows about the arena where they are", function()
		local engine, server, ana, beto = start({}, { { Name = "Ana" }, { Name = "Beto", Ping = 0.2, Jitter = 0.04 } })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 0, 100 })
		play.put(server, beto, { 30, 0, 100 })
		engine:Run(1)
		local before, me = play.contender(server, beto).Owner, play.contender(server, ana).Owner
		local function seesBeto(): boolean
			for _, cell in world(ana).Cells do
				if cell.Owner == before then
					return true
				end
			end
			return false
		end
		check.that(world(ana).Contenders[before] and seesBeto(), "Ana does not see Beto")
		check.that(world(beto).Contenders[me], "Beto does not know Ana")

		-- A client can ask for it at any moment, even in the middle of a life.
		local frenzy, atFirst = play.modeOf(server, "Frenzy"), nil
		world(beto).Entered:Connect(function()
			atFirst = play.count(world(beto).Cells)
		end)
		world(beto):RequestArena(frenzy)
		engine:Run(2)
		check.equal(atFirst, 0, "cells of the other arena, at the first moment")
		check.equal(world(beto).Arena, frenzy)
		check.equal(world(beto).Ground.Rules.Radius, 340)
		check.equal(play.count(world(beto).Contenders), 1, "who Beto knows")
		check.equal(world(beto).Me.Owner, before, "they are still the same")
		check.equal(play.count(world(beto).Cells), 0, "cells of the other arena")
		check.equal(world(ana).Contenders[before], nil, "Ana still knows Beto")
		check.that(not seesBeto(), "Ana still sees Beto")
		check.equal(play.colony(server, beto), nil, "their cells")
		check.equal(play.count(play.serverWorld(server).Colonies), 1, "colonies left behind")
		check.equal(profileOf(beto).Lives, 1, "that life counts")
		check.that(canvas(beto).Menu.Visible, "the menu")

		-- Going where somebody already wears the crown is not news.
		play.put(server, ana, { 0, 0, 600 })
		engine:Run(2)
		local crowned = 0
		beto:Require("Client/Controllers/RankingController").KingChanged:Connect(function()
			crowned += 1
		end)
		world(beto):RequestArena(1)
		engine:Run(2)
		check.equal(beto:Require("Client/Controllers/RankingController").Ranking.King, me)
		check.equal(crowned, 0, "times that Beto has been told")
		world(beto):RequestArena(frenzy)
		engine:Run(2)
		play.put(server, ana, { 0, 0, 100 })

		-- In the same place of another arena, nobody meets anybody.
		play.join(engine, beto)
		play.put(server, beto, { 0, 0, 5000 })
		engine:Run(2)
		check.that(play.mass(server, ana) > 90, "absorbed from another arena")
		check.that(not seesBeto(), "Ana sees another arena")
		check.equal(play.mass(server, beto) > 4000, true)
		check.that(canvas(beto).Ranking.Visible and canvas(ana).Ranking.Visible)
		checkQuiet(engine)
	end)

	test("an arena with nobody in it stays as it was, and wakes up with the clock of the others", function()
		local engine, server, ana = start({ Wild = true }, { { Name = "Ana", Ping = 0.08 } })
		local simulation = server:Require("Server/Services/SimulationService")
		local function awake(): string
			local list = {}
			for index, arena in simulation.Arenas do
				if arena.Awake then
					table.insert(list, index)
				end
			end
			return table.concat(list, " ")
		end
		check.equal(awake(), "1")
		check.equal(play.serverWorld(server, 2).Tick, 0, "ticks of an arena where nobody has been")

		-- What Ana sees keeps the same clock: it never jumps nor stops.
		local last, worst = nil, 0
		ana:OnFrame(function(dt: number)
			local now = world(ana).DrawTick
			if last then
				worst = math.max(worst, math.abs(now - last - dt * TICK_RATE))
			end
			last = now
		end)
		local order = { "Teams", "LastCell", "Frenzy", "Classic" }
		for _, mode in order do
			local before = simulation.Tick
			choose(engine, mode, ana)
			local index = play.modeOf(server, mode)
			check.equal(awake(), tostring(index), `awake with Ana in {mode}`)
			for _, colony in play.serverWorld(server, index).Colonies do
				check.that(mode == "Classic" or colony.BornTick >= before, `older than its arena in {mode}`)
			end
			check.equal(play.serverWorld(server, index).Tick, simulation.Tick, `clock of {mode}`)
			check.that(play.count(play.serverWorld(server, index).Colonies) > 10, `{mode} is empty`)
		end
		check.between(worst, 0, 1.5, "ticks that the clock has jumped")

		local slept = play.serverWorld(server, 4).Tick
		check.that(slept < simulation.Tick, "the last arena is still awake")
		engine:Leave(ana)
		engine:Run(1)
		check.equal(awake(), "", "with nobody in the server")
		check.equal(play.serverWorld(server, 4).Tick, slept)
		checkQuiet(engine)
	end)

	test("the menu tells how many play in each arena, not how many look at it", function()
		local engine, server, ana, beto, carla = start({}, { { Name = "Ana" }, { Name = "Beto" }, { Name = "Carla" } })
		local function crowds(client: any): string
			return table.concat(world(client).Crowds, " ")
		end
		check.equal(crowds(carla), "0 0 0 0", "nobody has left the menu")
		play.join(engine, ana, beto)
		check.equal(crowds(carla), "2 0 0 0")
		choose(engine, "Teams", carla)
		check.equal(crowds(carla), "2 0 0 0", "Carla only looks")
		play.join(engine, carla)
		check.equal(crowds(ana), "2 1 0 0")
		-- Between two lives they are still there.
		absorb(engine, server, ana, beto)
		check.equal(crowds(ana), "2 1 0 0")
		-- Somebody who waits for a round will play too.
		choose(engine, "LastCell", beto)
		check.equal(crowds(ana), "1 1 0 0")
		beto:Click(canvas(beto).Menu.Play)
		engine:Run(0.5)
		check.equal(crowds(ana), "1 1 1 0")
		engine:Leave(beto)
		engine:Run(0.5)
		check.equal(crowds(ana), "1 1 0 0")
		checkQuiet(engine)
	end)

	test("whoever is in a hurry ends where they wanted", function()
		local engine, server, ana = start({}, { { Name = "Ana", Ping = 0.5 } })
		play.dismiss(engine, ana)
		-- PLAY just after the card: the server does not even know that she is going there.
		ana:Click(canvas(ana).Menu.Frenzy)
		ana:Click(canvas(ana).Menu.Play)
		engine:Run(2)
		check.equal(world(ana).Ground.Rules.Id, "Frenzy")
		check.that(world(ana).Playing, "she has to press it again")

		-- With so many changes in a row the server does not listen to all of them, and the last
		-- one is what counts, also when the answer to another one arrives later.
		for _, arena in { 1, 2, 3, 4, 1, 2, 1, 3, 2 } do
			world(ana):RequestArena(arena)
			engine:Run(0.1)
			check.equal(world(ana).WantedArena, arena, "the card that is lit")
		end
		engine:Run(8)
		check.equal(world(ana).Arena, 2)
		check.equal(play.contender(server, ana).Arena, 2)
		checkQuiet(engine)
	end)

	test("a modified client cannot go wherever it wants, nor all the time", function()
		local engine, server, ana = start({}, { { Name = "Ana" } })
		local remote = ana:Find("Shared/Remotes/ChooseMode")
		for _, rubbish in { 0, 5, -1, 1.5, 0 / 0, math.huge, "2", true, {} } :: { any } do
			remote:FireServer(rubbish)
		end
		remote:FireServer()
		engine:Run(1)
		check.equal(play.contender(server, ana).Arena, 1)
		play.join(engine, ana)
		local cells = play.colony(server, ana)
		remote:FireServer(1)
		engine:Run(0.5)
		check.equal(play.colony(server, ana), cells, "she was already there")
		-- None of those spends its turns, but going back and forth does.
		local moves, seen = 0, 1
		for index = 1, 40 do
			remote:FireServer(if index % 2 == 0 then 1 else 2)
			engine:Run(0.05)
			local arena = play.contender(server, ana).Arena
			if arena ~= seen then
				moves += 1
				seen = arena
			end
		end
		check.that(moves > 0 and moves <= 6, `{moves} changes in two seconds`)
		checkQuiet(engine)
	end)

	-- The last cell -----------------------------------------------------------------

	test("a round of the last cell starts for everybody at once", function()
		local engine, server, ana, beto, carla = start(
			{ Pellets = 0 },
			{ { Name = "Ana" }, { Name = "Beto" }, { Name = "Carla" } }
		)
		local index = play.modeOf(server, "LastCell")
		choose(engine, "LastCell", ana, beto, carla)
		check.equal(roundOf(ana).State, "Gathering")
		check.equal(roundOf(ana).EndTick, 0, "it does not start until somebody wants to play")
		check.equal(canvas(ana).Menu.Status.Text, "")

		ana:Click(canvas(ana).Menu.Play)
		engine:Run(0.5)
		check.that(world(ana).Waiting and not world(ana).Playing)
		check.equal(canvas(ana).Menu.Play.Label.Text, "CANCEL")
		check.that(
			string.find(canvas(ana).Menu.Status.Text, "^Starts in 0:1?0?9?") ~= nil,
			canvas(ana).Menu.Status.Text
		)
		check.equal(play.count(play.serverWorld(server, index).Colonies), 0)
		-- The others see the countdown, and have time to join.
		check.equal(canvas(beto).Menu.Status.Text, canvas(ana).Menu.Status.Text)
		engine:Run(5)
		beto:Click(canvas(beto).Menu.Play)
		engine:Run(3)
		check.that(not world(ana).Playing and not world(beto).Playing, "it has started too soon")
		engine:Run(2.5)
		local colonies = play.serverWorld(server, index).Colonies
		local born = {}
		for _, client in { ana, beto } do
			check.that(world(client).Playing, `{client.Player.Name} is not playing`)
			check.that(not world(client).Waiting)
			table.insert(born, colonies[play.contender(server, client).Owner].BornTick)
		end
		check.equal(born[1], born[2], "they appear on the same tick")
		check.equal(play.count(colonies), 2, "Carla did not want to")
		check.equal(roundOf(ana).State, "Playing")
		check.near(play.mass(server, ana), 40, 0.5, "mass at the start")
		check.that(canvas(ana).Round.Visible, "the time and how many are left")
		check.equal(canvas(ana).Round.Alive.Text, "2")
		checkQuiet(engine)
	end)

	test("waiting can be cancelled, and then nothing starts", function()
		local engine, server, ana = start({}, { { Name = "Ana" } })
		local index = play.modeOf(server, "LastCell")
		choose(engine, "LastCell", ana)
		ana:Click(canvas(ana).Menu.Play)
		engine:Run(4)
		check.that(world(ana).Waiting)
		ana:Click(canvas(ana).Menu.Play)
		engine:Run(0.5)
		check.that(not world(ana).Waiting)
		check.equal(canvas(ana).Menu.Play.Label.Text, "PLAY")
		engine:Run(8)
		check.equal(roundOf(ana).State, "Gathering")
		check.equal(roundOf(ana).EndTick, 0, "the countdown goes on alone")
		check.equal(play.count(play.serverWorld(server, index).Colonies), 0)

		-- Going to another arena cancels it too.
		ana:Click(canvas(ana).Menu.Play)
		engine:Run(1)
		choose(engine, "Classic", ana)
		check.that(not world(ana).Waiting and not world(ana).Playing)
		engine:Run(12)
		check.equal(play.count(play.serverWorld(server, index).Colonies), 0)
		play.join(engine, ana)
		checkQuiet(engine)
	end)

	test("whoever falls stays out until the next round, and the last one wins", function()
		local engine, server, ana, beto, carla = start({}, { { Name = "Ana" }, { Name = "Beto" }, { Name = "Carla" } })
		local index = play.modeOf(server, "LastCell")
		local prizes = server:Require("Shared/Config").Modes[index].Round.Prizes
		startLastCell(engine, ana, beto, carla)
		play.put(server, carla, { 300, 0, 60 })

		absorb(engine, server, ana, beto)
		engine:Run(0.5)
		check.equal(canvas(beto).Summary.Heading.Text, "Ana absorbed you")
		check.that(string.find(canvas(beto).Summary.Note.Text, "3", 1, true) ~= nil, canvas(beto).Summary.Note.Text)
		check.that(profileOf(beto).Experience >= prizes[3], "the prize of the third place")
		-- They ask to play again: not yet.
		beto:Click(canvas(beto).Summary.PlayAgain)
		engine:Run(1)
		check.that(world(beto).Waiting and not world(beto).Playing)
		check.equal(play.colony(server, beto), nil)
		check.equal(roundOf(ana).State, "Playing", "two are left")

		absorb(engine, server, ana, carla)
		engine:Run(1)
		local winner = play.contender(server, ana)
		check.equal(roundOf(ana).State, "Over")
		check.equal(roundOf(ana).Winner, winner.Owner)
		check.equal(canvas(ana).Summary.Heading.Text, "You are the last cell!")
		check.equal(profileOf(ana).Wins, 1)
		check.equal(profileOf(carla).Wins, 0)
		check.that(profileOf(ana).Experience >= prizes[1], "the prize of the winner")
		check.that(profileOf(carla).Experience >= prizes[2], "the prize of the second place")
		check.equal(play.count(play.serverWorld(server, index).Colonies), 0, "nobody is playing")

		-- The next one starts after a pause, for those who want to: Beto is already in line.
		ana:Click(canvas(ana).Summary.PlayAgain)
		engine:Run(10)
		check.that(world(ana).Playing and world(beto).Playing, "the next round")
		check.that(not world(carla).Playing, "Carla did not ask for it")
		check.near(play.mass(server, ana), 40, 6, "everything starts again")
		check.equal(roundOf(carla).State, "Playing")
		carla:Click(canvas(carla).Summary.PlayAgain)
		engine:Run(1)
		check.that(world(carla).Playing, "that she fell in the last one is forgotten")
		checkQuiet(engine)
	end)

	test("when the time runs out the biggest one wins, and the arena waits as it was", function()
		local engine, server, ana, beto = start({}, { { Name = "Ana" }, { Name = "Beto" } })
		startLastCell(engine, ana, beto)
		play.put(server, ana, { 0, 0, 100 })
		play.put(server, beto, { 200, 0, 300 })
		engine:Run(10)
		check.equal(roundOf(ana).State, "Playing")
		server:Require("Server/Services/RoundService"):Skip(play.arena(server, play.modeOf(server, "LastCell")))
		engine:Run(1)
		check.equal(roundOf(ana).State, "Over")
		check.equal(roundOf(ana).Winner, play.contender(server, beto).Owner)
		check.equal(profileOf(beto).Wins, 1)
		check.equal(profileOf(ana).Wins, 0)
		check.that(string.find(canvas(ana).Summary.Note.Text, "2", 1, true) ~= nil, canvas(ana).Summary.Note.Text)
		-- The border was about to close: with nobody to play, it stays where it is.
		engine:Run(35)
		local arena = play.arena(server, play.modeOf(server, "LastCell"))
		check.equal(roundOf(ana).State, "Gathering")
		check.equal(arena.Ground:RadiusAt(arena.World.Tick), 420, "the border in the server")
		check.equal(world(ana).Ground:RadiusAt(world(ana).DrawTick), 420, "the border of Ana")
		checkQuiet(engine)
	end)

	test("it is possible to get in for a while after the start, and then only to wait", function()
		local engine, server, ana, beto, carla = start({}, { { Name = "Ana" }, { Name = "Beto" }, { Name = "Carla" } })
		startLastCell(engine, ana)
		check.equal(roundOf(ana).State, "Playing", "with a single cell it waits for the others")
		engine:Run(12)
		choose(engine, "LastCell", beto, carla)
		beto:Click(canvas(beto).Menu.Play)
		engine:Run(1)
		check.that(world(beto).Playing, "Beto was in time")
		engine:Run(10)
		carla:Click(canvas(carla).Menu.Play)
		engine:Run(1)
		check.that(world(carla).Waiting and not world(carla).Playing, "Carla was late")
		check.that(
			string.find(canvas(carla).Menu.Status.Text, "at most", 1, true) ~= nil,
			canvas(carla).Menu.Status.Text
		)
		-- She can look, meanwhile.
		check.that(world(carla).Followed ~= 0, "Carla sees nobody")
		checkQuiet(engine)
	end)

	test("a round without players does not make anybody wait", function()
		local engine, server, ana, beto = start({ Wild = true }, { { Name = "Ana" }, { Name = "Beto" } })
		local index = play.modeOf(server, "LastCell")
		choose(engine, "LastCell", beto)
		startLastCell(engine, ana)
		local wild = play.serverWorld(server, index)
		check.that(play.count(wild.Colonies) > 15, "wild cells")
		local left = 0
		for owner in wild.Colonies do
			if owner ~= play.contender(server, ana).Owner then
				left += 1
				if left > 6 then
					wild:RemoveColony(owner)
				end
			end
		end
		-- Ana, the only player, falls. At first somebody else could still get in.
		local owner = play.contender(server, ana).Owner
		wild:RemoveColony(owner)
		engine:Run(5)
		check.equal(roundOf(beto).State, "Playing")
		beto:Click(canvas(beto).Menu.Play)
		engine:Run(1)
		check.that(world(beto).Playing, "Beto was in time")
		play.put(server, beto, { 0, 0, 3000 })
		engine:Run(20)
		check.that(play.count(wild.Colonies) <= 7, "wild cells that come back in the middle of the round")
		check.equal(roundOf(beto).State, "Playing", "there is still a player")
		wild:RemoveColony(play.contender(server, beto).Owner)
		engine:Run(0.5)
		check.equal(roundOf(beto).State, "Over", "there is nobody to wait for")
		check.that(roundOf(beto).Winner ~= 0, "a wild cell has won")
		checkQuiet(engine)
	end)

	test("the border closes in at the same time for everybody, and nobody can stay outside", function()
		local engine, server, ana, beto = start({
			-- The same as always, but faster; and Ana can stay alone in it.
			Changes = {
				{
					"Modes",
					"Closing = { AfterSeconds = 30, Seconds = 130",
					"Closing = { AfterSeconds = 4, Seconds = 16",
				},
				{ "Modes", "JoinSeconds = 20,", "JoinSeconds = 200," },
			},
		}, { { Name = "Ana", Ping = 0.1 }, { Name = "Beto", Ping = 0.06 } })
		local index = play.modeOf(server, "LastCell")
		startLastCell(engine, ana)
		local arena = play.arena(server, index)
		play.put(server, ana, { 400, 0, 80 })
		engine:Run(2)
		check.equal(arena.Ground:RadiusAt(arena.World.Tick), 420, "before it starts to move")
		check.equal(canvas(ana).Round.Caption.Text, "TO CLOSE")
		engine:Run(8)
		-- Somebody who arrives in the middle of it sees the same border.
		choose(engine, "LastCell", beto)
		engine:Run(1)
		for _, client in { ana, beto } do
			for _, tick in { arena.World.Tick, arena.World.Tick + 100, arena.World.Tick + 1000 } do
				local there, here = arena.Ground:RadiusAt(tick), world(client).Ground:RadiusAt(tick)
				check.equal(here, there, `border of {client.Player.Name} on tick {tick}`)
			end
		end
		local now = arena.Ground:RadiusAt(arena.World.Tick)
		check.that(now < 300 and now > 70, `radius {now}`)
		check.equal(canvas(ana).Round.Caption.Text, "CLOSING IN")

		-- The ring that Ana sees is where her border is.
		local ring = {}
		for _, part in play.drawn(ana.Game:GetService("Workspace").Arena, "Border") do
			local place = part.CFrame.Position
			table.insert(ring, math.sqrt(place.X ^ 2 + place.Z ^ 2))
		end
		check.that(#ring > 0, "the border is not drawn")
		local seen = world(ana).Ground:RadiusAt(world(ana).DrawTick)
		local Border = ana:Require("Shared/Config").Arena.Border
		check.near(ring[1] - Border.Width / 2, seen, 1, "the inner side of the ring")

		engine:Run(10)
		check.equal(arena.Ground:RadiusAt(arena.World.Tick), 70, "at the end")
		local piece = play.colony(server, ana).Pieces[1]
		check.that(math.sqrt(piece.X ^ 2 + piece.Z ^ 2) <= 70, "Ana is outside")
		local own = play.own(ana)
		check.near(own.X, piece.X, 2, "Ana sees herself where she is")
		checkQuiet(engine)
	end)

	-- Teams ---------------------------------------------------------------------------

	test("teams stay balanced as players arrive and leave", function()
		local clients = {}
		for index = 1, 7 do
			clients[index] = { Name = `Player{index}` }
		end
		local engine, server, a, b, c, d, e, f, g = start({ Wild = true }, clients)
		choose(engine, "Teams", a, b, c, d, e, f)
		local function counts(): (string, string)
			local players, all = { 0, 0, 0 }, { 0, 0, 0 }
			for _, contender in server:Require("Server/Services/RosterService"):In(2) do
				all[contender.Team] += 1
				if contender.UserId ~= 0 then
					players[contender.Team] += 1
				end
			end
			table.sort(all)
			return table.concat(players, " "), table.concat(all, " ")
		end
		local players = counts()
		check.equal(players, "2 2 2")
		play.join(engine, a, b, c, d, e, f)
		engine:Run(8)
		-- The wild cells that are left over go away, at the latest, when a round ends.
		local Rounds = server:Require("Server/Services/RoundService")
		for _ = 1, 2 do
			Rounds:Skip(play.arena(server, 2))
			engine:Run(0.5)
		end
		local _, all = counts()
		check.equal(all, "8 8 8", "with the wild cells")

		-- Two from the same team leave: the next one goes with whoever has been left alone.
		local alone = play.contender(server, a).Team
		for _, client in { a, b, c, d, e, f } do
			if play.contender(server, client).Team == alone then
				engine:Leave(client)
			end
		end
		choose(engine, "Teams", g)
		check.equal(play.contender(server, g).Team, alone)
		checkQuiet(engine)
	end)

	test("a player goes where there are fewer players, and a wild cell where there are fewer cells", function()
		local _, server = start({}, {})
		local Roster = server:Require("Server/Services/RosterService")
		local wild = { Roster:Add("a", 0, 2), Roster:Add("b", 0, 2), Roster:Add("c", 0, 2) }
		check.equal(`{wild[1].Team} {wild[2].Team} {wild[3].Team}`, "1 2 3")
		check.equal(Roster:Add("Ana", 1, 2).Team, 1)
		Roster:Remove(wild[1])
		check.equal(Roster:Add("Beto", 2, 2).Team, 2, "every team has a cell, but Ana is in the first one")
		check.equal(Roster:Add("Carla", 3, 2).Team, 3)
		check.equal(Roster:Add("d", 0, 2).Team, 1, "the team with a single cell")
	end)

	test("the members of a team wear its colour, go through each other and know where they are", function()
		local engine, server, ana, beto, carla, dani = start({}, {
			{ Name = "Ana" },
			{ Name = "Beto" },
			{ Name = "Carla" },
			{ Name = "Dani" },
		})
		choose(engine, "Teams", ana, beto, carla, dani)
		play.join(engine, ana, beto, carla, dani)
		-- With three teams, the fourth one is with the first.
		local mine = play.contender(server, ana).Team
		local told = false
		for _, label in canvas(ana):GetChildren() do
			told = told
				or (label.Name == "News" and label.Text == `You are with {({ "Coral", "Azure", "Amber" })[mine]}`)
		end
		check.that(told, "nobody has told Ana which team is hers")
		check.equal(play.contender(server, dani).Team, mine)
		check.that(play.contender(server, beto).Team ~= mine)
		play.put(server, ana, { 0, 0, 900 })
		play.put(server, dani, { 4, 0, 50 })
		play.put(server, beto, { 100, 100, 50 })
		play.put(server, carla, { -400, 0, 50 }) -- out of sight
		engine:Run(1.5)
		check.that(play.mass(server, dani) > 45, "absorbed by a friend")
		local ranking = ana:Require("Client/Controllers/RankingController").Ranking
		check.equal(#ranking.Allies, 1, "friends on the map")
		check.near(ranking.Allies[1].X, play.colony(server, dani).Pieces[1].X, 1, "where Dani is")
		check.equal(#ranking.Teams, 3)
		check.near(ranking.Teams[mine], play.mass(server, ana) + play.mass(server, dani), 20, "mass of the team")

		local Theme = ana:Require("Shared/Config").Theme
		check.equal(play.tint(server, ana, dani), Theme.Teams[mine])
		check.equal(play.tint(server, ana, ana), Theme.Teams[mine])
		check.equal(play.tint(server, ana, beto), Theme.Teams[play.contender(server, beto).Team])
		-- And that is what is drawn, whatever paint they had chosen.
		local bodies = {}
		for _, part in play.drawn(ana.Game:GetService("Workspace").Cells, "Body") do
			bodies[tostring(part.Color)] = true
		end
		for _, team in { mine, play.contender(server, beto).Team } do
			check.that(bodies[tostring(Theme.Teams[team])], `nobody is drawn with the colour of the team {team}`)
		end
		check.equal(play.count(bodies), 2, "colours of the cells in sight")

		play.put(server, beto, { 4, 4, 50 })
		engine:Run(0.6)
		check.equal(play.colony(server, beto), nil, "the others can be absorbed")
		checkQuiet(engine)
	end)

	test("the shares of the teams always add up to 100", function()
		local engine, _, ana = start({}, { {} })
		local view = ana:Require("Client/View/RoundView").new(canvas(ana))
		for _, teams in { { 315, 416, 276 }, { 1, 1, 1 }, { 334, 333, 334 }, { 1005, 1005, 990 }, { 25, 25, 50 } } do
			view.Show({ Time = "1:00", Caption = "", IsUrgent = false, Alive = 3, Teams = teams, Team = 1 })
			local total, all = 0, teams[1] + teams[2] + teams[3]
			for team, mass in teams do
				local percent = play.number(view.Frame[`Team{team}`].Share.Text)
				check.near(percent, mass / all * 100, 1, `share of the team {team}`)
				total += percent
			end
			check.equal(total, 100, table.concat(teams, " "))
		end
		checkQuiet(engine)
	end)

	test("the team with most mass wins, and each member is paid for the time played", function()
		local engine, server, ana, beto, carla, dani = start({
			Changes = { { "Modes", "Seconds = 360,", "Seconds = 40," } },
		}, { { Name = "Ana" }, { Name = "Beto" }, { Name = "Carla" }, { Name = "Dani" } })
		choose(engine, "Teams", ana, beto, carla, dani)
		local prizes = server:Require("Shared/Config").Modes[2].Round.Prizes
		local prizeOf: { [any]: number } = {}
		for _, client in { ana, beto, carla, dani } do
			client:Require("Client/Netcode/onWorldEvent")("LifeOver", function(over: any)
				prizeOf[client] = if over.Life.Round then over.Life.Round.Prize else -1
			end)
		end
		play.join(engine, ana, beto, carla)
		play.put(server, ana, { 0, 0, 700 })
		play.put(server, beto, { 200, 0, 400 })
		play.put(server, carla, { -200, 0, 100 })
		local seconds = (roundOf(ana).EndTick - play.serverWorld(server, 2).Tick) / TICK_RATE
		check.that(seconds > 30, "the round is about to end")
		-- Dani, of the team of Ana, only plays the last seconds, and is not there at the end.
		engine:Run(seconds - 7)
		play.join(engine, dani)
		play.put(server, dani, { 210, 0, 30 })
		engine:Run(1)
		check.equal(play.colony(server, dani), nil, "Beto absorbs Dani")
		check.equal(prizeOf[dani], -1, "the round is not over yet")
		engine:Run(6)

		local round, team = roundOf(ana), play.contender(server, ana).Team
		check.equal(round.State, "Over")
		check.equal(round.Winner, team)
		check.equal(#round.Masses, 3)
		check.that(round.Masses[team] > 500, "mass of the winners")
		check.equal(canvas(ana).Summary.Heading.Text, "Your team wins!")
		check.equal(canvas(beto).Summary.Heading.Text, "Your team is number 2")
		check.equal(canvas(carla).Summary.Heading.Text, "Your team is number 3")
		check.equal(canvas(dani).Summary.Heading.Text, "Your team wins!")
		check.equal(profileOf(ana).TeamWins, 1)
		check.equal(profileOf(ana).Wins, 0, "that is for the last cell")
		check.equal(profileOf(beto).TeamWins, 0)
		check.equal(prizeOf[ana], prizes[1])
		check.equal(prizeOf[beto], prizes[2])
		check.equal(prizeOf[carla], 0)
		check.that(prizeOf[dani] > 0 and prizeOf[dani] < prizes[1] / 3, `Dani gets {prizeOf[dani]}`)
		check.equal(play.count(play.serverWorld(server, 2).Colonies), 0)

		-- Whoever wants to go on waits for the next one, which starts by itself.
		ana:Click(canvas(ana).Summary.PlayAgain)
		engine:Run(1)
		check.that(world(ana).Waiting)
		check.that(string.find(canvas(ana).Menu.Status.Text, "^Next round in 0:") ~= nil, canvas(ana).Menu.Status.Text)
		engine:Run(12)
		check.equal(roundOf(ana).State, "Playing")
		check.that(world(ana).Playing, "Ana is in the next round")
		check.near(play.mass(server, ana), 30, 6, "everything starts again")
		-- With teams, it is possible to come back as many times as they want.
		play.join(engine, beto)
		play.put(server, ana, { 0, 0, 500 })
		play.put(server, beto, { 4, 0, 30 })
		engine:Run(0.6)
		check.equal(play.colony(server, beto), nil)
		play.join(engine, beto)
		table.clear(prizeOf)
		server:Require("Server/Services/RoundService"):Skip(play.arena(server, 2))
		engine:Run(1)
		check.equal(roundOf(ana).State, "Over")
		check.that(prizeOf[ana] ~= nil and prizeOf[beto] ~= nil, "they have played")
		check.equal(prizeOf[carla], nil, "Carla has not played this one")
		check.equal(prizeOf[dani], nil, "nor has Dani")
		checkQuiet(engine)
	end)
end
