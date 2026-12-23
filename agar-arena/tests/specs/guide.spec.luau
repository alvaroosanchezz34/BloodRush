--[[
	The first minutes of somebody who has just arrived: they play at once, and the game
	explains each thing when it is about to be useful.
]]

local roblox = require("@lune/roblox")

local Engine = require("../harness/Engine")
local check = require("../harness/check")
local layout = require("../harness/layout")
local play = require("../harness/play")
local screens = require("../harness/screens")

local KeyCode = roblox.Enum.KeyCode
local canvas, checkQuiet, start, world = play.canvas, play.quiet, play.start, play.world

return function(test)
	local GUIDE = Engine.new():Sandbox():Require("Shared/Config").Guide

	local function known(lives: number): any
		return play.savedData(1, { Version = 2, Lives = lives, LevelPaid = 1, Experience = 1 })
	end

	-- What the card says now, or nothing.
	local function card(client: any): string?
		local guide = canvas(client).Guide
		return if guide.Visible then (string.gsub(guide.Text.Text, "\n", " ")) else nil
	end

	local function isDone(client: any): boolean
		return canvas(client).Guide.Check.Visible
	end

	-- The pictures that it has now.
	local function pictures(client: any): string
		local names = {}
		for _, child in canvas(client).Guide:GetChildren() do
			if child:IsA("Frame") and child.Visible and not string.match(child.Name, "^Key") then
				table.insert(names, child.Name)
			end
		end
		return table.concat(names, " ")
	end

	-- Runs until there is another card, for at most that long.
	local function waitForCard(engine: any, client: any, seconds: number): string?
		local before = card(client)
		for _ = 1, seconds * 60 do
			engine:Run(1 / 60)
			local now = card(client)
			if now and now ~= before then
				return now
			elseif now == nil then
				before = nil
			end
		end
		return nil
	end

	-- Where the dangers of the arena are now: the crystals and the whirlpools.
	local function dangers(client: any): ({ any }, { any })
		local Whirlpools = client:Require("Shared/Simulation/Whirlpools")
		local all, now = client:Require("Client/Controllers/EventController").Crystals, world(client).DrawTick
		local crystals, whirlpools = {}, {}
		for index = 1, client:Require("Shared/Simulation/Crystals").COUNT do
			table.insert(crystals, { all:At(index, now) })
		end
		for index = 1, Whirlpools.count(world(client).Ground) do
			table.insert(whirlpools, { Whirlpools.place(world(client).Ground, index, now) })
		end
		return crystals, whirlpools
	end

	-- A place at that distance from one of `near` and far from all the other dangers.
	local function placeBy(near: { any }, distance: number, ...: { any }): (number, number)
		for _, danger in near do
			for degrees = 0, 350, 10 do
				local x = danger[1] + distance * math.cos(math.rad(degrees))
				local z = danger[2] + distance * math.sin(math.rad(degrees))
				local isFar = x * x + z * z < 950 ^ 2
				for _, list in { ... } do
					for _, other in list do
						local space = (other[1] - x) ^ 2 + (other[2] - z) ^ 2
						isFar = isFar and (other == danger or space > (distance + 40) ^ 2)
					end
				end
				if isFar then
					return x, z
				end
			end
		end
		error("there is no such place")
	end

	-- Next to a crystal, and next to a whirlpool.
	local function byCrystal(client: any, distance: number): (number, number)
		local crystals, whirlpools = dangers(client)
		return placeBy(crystals, distance, crystals, whirlpools)
	end

	local function byWhirlpool(client: any, distance: number): (number, number)
		local crystals, whirlpools = dangers(client)
		return placeBy(whirlpools, distance, crystals, whirlpools)
	end

	-- The first visit ------------------------------------------------------------

	test("who comes for the first time plays at once, and is given the welcome after that life", function()
		local engine, server, ana, beto = start({ PlaysAtOnce = true, Data = known(1) }, {
			{ UserId = 1, Name = "Ana" }, -- who has played before
			{ UserId = 2, Name = "Beto", Ping = 0.15 },
		})
		check.equal(world(ana).Playing, false, "Ana wants to see the menu")
		check.equal(canvas(ana).Menu.Visible, true)
		check.equal(world(beto).Playing, true, "Beto is not playing")
		check.equal(canvas(beto).Menu.Visible, false)
		check.equal(canvas(beto).Reward.Visible, false, "the welcome is over the arena")
		check.equal(canvas(beto).Connecting.Visible, false)
		engine:Run(5)
		check.equal(canvas(beto).Menu.Visible, false, "the menu, after a while")
		check.equal(canvas(beto).Reward.Visible, false)

		play.join(engine, ana)
		play.put(server, beto, { 0, 0, 30 })
		play.put(server, ana, { 3, 0, 4000 })
		engine:Run(3)
		check.equal(world(beto).Playing, false)
		check.equal(canvas(beto).Summary.Visible, true, "the summary of the first life")
		check.equal(canvas(beto).Reward.Visible, true, "the welcome")
		play.dismiss(engine, beto)
		beto:Click(canvas(beto).Summary.Menu)
		engine:Run(0.5)
		check.equal(canvas(beto).Menu.Visible, true, "from now on there is a menu")
		check.equal(canvas(beto).Menu.Sparks.Amount.Text ~= "0", true, "what they have been given")
		engine:Run(5)
		check.equal(world(beto).Playing, false, "they play when they want")
		checkQuiet(engine)
	end)

	test("while it is not known who has come, it says that the arena is on its way", function()
		local engine = Engine.new({ Wild = false, Hazards = false })
		engine:StartServer()
		local ana = engine:Join({ Ping = 0.3 })
		local seen = { Connecting = 0, Menu = 0, Reward = 0 }
		for _ = 1, 180 do
			engine:Run(1 / 60)
			local root = canvas(ana)
			for name in seen do
				seen[name] += if root[name].Visible then 1 else 0
			end
		end
		check.that(seen.Connecting > 10, `it has been there for {seen.Connecting} frames`)
		check.equal(seen.Menu + seen.Reward, 0, "frames with something of the menu")
		check.equal(canvas(ana).Connecting.Visible, false, "after a while")
		check.that(world(ana).Playing, "they are not playing")
		checkQuiet(engine)
	end)

	test("without their progress, or when it takes long, there is a menu", function()
		-- Nothing can be read: nobody knows whether they have been here.
		local broken = Engine.newData()
		broken.Broken.Progress1 = true
		local engine, server, ana = start({ PlaysAtOnce = true, Data = broken, Studio = false }, { {} })
		check.equal(canvas(ana).Menu.Visible, false, "nobody knows yet whether it is the first time")
		engine:Run(GUIDE.ProfileSeconds)
		check.equal(canvas(ana).Menu.Visible, true, "with nothing to read")
		engine:Run(40)
		check.equal(world(ana).Playing, false)
		check.equal(ana:Require("Client/Controllers/ProfileController").Profile.Saved, false)
		play.warned(server, "loading 1 failed")
		-- It takes some attempts.
		local slow = Engine.newData()
		slow.Broken.Progress1 = true
		engine, _, ana = start({ PlaysAtOnce = true, Data = slow, Studio = false }, { {} })
		engine:Run(GUIDE.ProfileSeconds + 0.5)
		check.equal(canvas(ana).Menu.Visible, true, "after waiting")
		slow.Broken.Progress1 = nil
		engine:Run(20)
		check.equal(world(ana).Playing, false, "they were already choosing how to play")
		check.equal(canvas(ana).Reward.Visible, true, "the welcome, now that there is a menu")
		-- A place that is not published, in Studio: nothing is saved, and whoever is making the
		-- game is somebody new each time.
		local nothing = Engine.newData()
		nothing.Published = false
		engine, _, ana = start({ PlaysAtOnce = true, Data = nothing }, { {} })
		check.equal(ana:Require("Client/Controllers/ProfileController").Arrived, true)
		check.equal(canvas(ana).Menu.Visible, true, "at once")
		engine:Run(5)
		check.equal(world(ana).Playing, false)
	end)

	test("if there is no cell for who has just arrived, they see the menu after a moment", function()
		local engine = Engine.new({ Wild = false, Hazards = false })
		engine:StartServer()
		local ana = engine:Join({ Ping = 0.3 })
		local asked = 0
		ana:Require("Client/Controllers/WorldController").RequestSpawn = function()
			asked += 1 -- and nobody answers
		end
		engine:Run(1.5)
		check.equal(asked, 1)
		check.equal(canvas(ana).Menu.Visible, false, "too soon")
		engine:Run(2)
		check.equal(world(ana).Playing, false)
		check.equal(canvas(ana).Menu.Visible, true)
		check.equal(asked, 1, "they choose now")
		checkQuiet(engine)
	end)

	test("who comes after a friend plays where they are, or waits for the round in the menu", function()
		for _, mode in { "Frenzy", "LastCell" } do
			local data = known(5)
			data.Stores.Progress1.player_3 = data.Stores.Progress1.player_1
			local engine, server, ana, carla = start(
				{ PlaysAtOnce = true, Data = data, Friends = { "1 2" } },
				{ { UserId = 1, Name = "Ana" }, { UserId = 3, Name = "Carla" } }
			)
			for _, client in { ana, carla } do
				client:Click(canvas(client).Menu[mode])
				engine:Run(1)
				client:Click(canvas(client).Menu.Play)
				engine:Run(0.5)
			end
			if mode == "LastCell" then
				local arena = play.arena(server, play.modeOf(server, mode))
				server:Require("Server/Services/RoundService"):Skip(arena)
				-- The first seconds it is still possible to get in.
				engine:Run(ana:Require("Shared/Config").Modes[play.modeOf(server, mode)].Round.JoinSeconds + 1)
			end
			check.that(world(ana).Playing, "Ana is not playing")
			local beto = engine:Join({ UserId = 2, Name = "Beto", Follows = 1, Ping = 0.1 })
			local places = {}
			for _ = 1, 180 do
				engine:Run(1 / 60)
				if world(beto).Playing then
					places[world(beto).Arena] = true
				end
			end
			check.equal(world(beto).Arena, play.modeOf(server, mode))
			if mode == "LastCell" then
				check.equal(next(places), nil, "where they have played")
				check.equal(canvas(beto).Menu.Visible, true, "where they can see what they are waiting for")
				check.equal(world(beto).Waiting, true)
			else
				check.equal(play.count(places), 1, "they have played somewhere else before")
				check.equal(canvas(beto).Menu.Visible, false)
			end
			checkQuiet(engine)
		end
		-- A stranger does not get into the group: after a moment, they choose what to do.
		local engine, _, ana = start({ PlaysAtOnce = true, Data = known(5) }, { { UserId = 1, Name = "Ana" } })
		play.join(engine, ana)
		local carla = engine:Join({ UserId = 3, Name = "Carla", Follows = 1 })
		engine:Run(GUIDE.ProfileSeconds + 0.5)
		check.equal(canvas(carla).Menu.Visible, true)
		checkQuiet(engine)
	end)

	-- The cards ------------------------------------------------------------------

	test("each thing is explained when it is about to be useful, and once", function()
		local engine, server, ana, beto = start({ Pellets = 0, Hazards = true }, {
			{ UserId = 1, Name = "Ana" },
			{ UserId = 2, Name = "Beto" },
		})
		play.join(engine, ana, beto)
		play.put(server, beto, { -900, 0, 20 })
		play.put(server, ana, { 0, 700, 20 })
		-- Far from everything that has to be explained later.
		engine:Run(0.5)
		check.equal(card(ana), "Point with the mouse to move. Eat the lights to grow.")
		check.equal(pictures(ana), "Move")
		check.equal(isDone(ana), false)
		play.put(server, ana, { 0, 700, 20 + GUIDE.Grow + 1 })
		engine:Run(0.5)
		check.equal(isDone(ana), true, "after eating")
		check.equal(pictures(ana), "Check")
		check.equal(waitForCard(engine, ana, 6), nil, "there is nothing else to explain yet")

		-- Somebody else.
		play.put(server, beto, { 45, 700, 27 })
		check.equal(waitForCard(engine, ana, 3), "Cover the smaller cells to absorb them. Run from the bigger ones.")
		check.equal(isDone(ana), false)
		check.equal(pictures(ana), "Absorb")
		engine:Run(GUIDE.TipSeconds + 0.5)
		check.equal(card(ana), nil, "a tip goes away on its own")

		-- Dividing, when they are big enough for it to be good for something.
		play.put(server, ana, { 0, 700, GUIDE.SplitMass - 2 })
		check.equal(waitForCard(engine, ana, 3), nil, "too soon")
		play.put(server, ana, { 0, 700, GUIDE.SplitMass + 3 })
		check.equal(waitForCard(engine, ana, 2), "Divide: half of you is launched forwards and gets further.")
		check.equal(pictures(ana), "Split", "with the one before")
		local keys = canvas(ana).Guide.KeySplit.KeyView
		check.equal(keys.Visible, true)
		check.equal(keys.Cap.Key.Text, "SPACE")
		ana:Press(KeyCode.Space)
		engine:Run(0.3)
		check.equal(isDone(ana), true, "after dividing")

		-- Throwing mass, but not at once: there is a moment without any card.
		play.put(server, ana, { 0, 700, 200 })
		engine:Run(GUIDE.DoneSeconds)
		check.equal(card(ana), nil)
		check.equal(waitForCard(engine, ana, GUIDE.RestSeconds - 0.4), nil, "too soon after the other one")
		check.equal(waitForCard(engine, ana, 1), "Throw some mass: as bait, or to feed a friend.")
		check.equal(canvas(ana).Guide.KeyThrow.KeyView.Cap.Key.Text, "W")
		check.equal(canvas(ana).Guide.KeySplit.Visible, false, "the key of something else")
		ana:Press(KeyCode.W)
		engine:Run(0.3)
		check.equal(isDone(ana), true, "after throwing mass")
		engine:Run(5)

		-- The dangers, when there is one near.
		local x, z = byCrystal(ana, GUIDE.Near + 40)
		play.put(server, ana, { x, z, 30 })
		check.equal(waitForCard(engine, ana, 1), nil, "there is nothing near")
		x, z = byCrystal(ana, GUIDE.Near - 15)
		play.put(server, ana, { x, z, 30 })
		check.equal(
			waitForCard(engine, ana, 2),
			"Small cells can hide in the crystals. Big ones are shattered by them."
		)
		engine:Run(GUIDE.TipSeconds + GUIDE.RestSeconds)
		x, z = byWhirlpool(ana, GUIDE.Near - 10)
		play.put(server, ana, { x, z, 30 })
		check.equal(waitForCard(engine, ana, 2), "Whirlpools trap the giants and tear their mass away.")
		engine:Run(GUIDE.TipSeconds + 0.5)

		-- Nothing is said twice: neither now nor in the next life.
		play.put(server, ana, { 0, 700, 20 })
		play.put(server, beto, { 2, 700, 3000 })
		engine:Run(3)
		play.join(engine, ana)
		play.put(server, beto, { 45, 700, 27 })
		play.put(server, ana, { 0, 700, 300 })
		check.equal(waitForCard(engine, ana, 6), nil, "something that is already known")
		check.equal(canvas(ana).Keys.Visible, false)
		checkQuiet(engine)
	end)

	test("what is done before it is explained needs no card, and what is not done comes back", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { { UserId = 1 }, { UserId = 2 } })
		play.join(engine, ana, beto)
		play.put(server, beto, { -900, 0, 20 })
		play.put(server, ana, { 0, 700, 20 })
		engine:Run(1)
		-- They do nothing at all: the card does not stay for ever.
		check.that(card(ana), "how to move")
		engine:Run(GUIDE.TaskSeconds)
		check.equal(card(ana), nil, "after a while")
		-- They find out how to divide by themselves. With so little mass, a key does nothing.
		ana:Press(KeyCode.W)
		engine:Run(0.3)
		play.put(server, ana, { 0, 700, 50 })
		engine:Run(0.2)
		ana:Press(KeyCode.Space)
		engine:Run(0.5)
		check.equal(#play.colony(server, ana).Pieces, 2)
		play.put(server, ana, { 0, 700, 400 })
		check.equal(waitForCard(engine, ana, 4), "Throw some mass: as bait, or to feed a friend.")
		engine:Run(GUIDE.TaskSeconds + 1)
		check.equal(card(ana), nil)
		check.equal(waitForCard(engine, ana, 5), nil, "the same thing again in the same life")

		-- In the next life, how to move and how to throw mass are still to be learnt.
		play.put(server, ana, { 0, 700, 20 })
		play.put(server, beto, { 2, 700, 3000 })
		engine:Run(3)
		play.join(engine, ana)
		play.put(server, beto, { -900, 0, 20 })
		play.put(server, ana, { 0, 700, 20 })
		engine:Run(0.3)
		check.equal(card(ana), "Point with the mouse to move. Eat the lights to grow.")
		play.put(server, ana, { 0, 700, 400 })
		engine:Run(0.3)
		check.equal(isDone(ana), true)
		check.equal(waitForCard(engine, ana, 5), "Throw some mass: as bait, or to feed a friend.")
		-- The life ends with the card on screen.
		play.put(server, ana, { 0, 700, 20 })
		play.put(server, beto, { 2, 700, 3000 })
		engine:Run(1)
		check.equal(card(ana), nil, "over the summary")
		checkQuiet(engine)
	end)

	test("how to move is learnt by eating, not by beginning with more mass", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 700, 20 })
		engine:Run(1)
		check.equal(isDone(ana), false)
		play.put(server, beto, { 2, 700, 3000 })
		engine:Run(3)
		-- In this arena everybody begins with three times as much.
		ana:Click(canvas(ana).Summary.Menu)
		engine:Run(0.5)
		play.dismiss(engine, ana)
		ana:Click(canvas(ana).Menu.Frenzy)
		engine:Run(1)
		play.join(engine, ana)
		engine:Run(1)
		check.that(play.mass(server, ana) > 20 + GUIDE.Grow, "it is not that arena")
		check.equal(card(ana), "Point with the mouse to move. Eat the lights to grow.")
		check.equal(isDone(ana), false, "they have not eaten yet")
		checkQuiet(engine)
	end)

	test("a crystal that has been shattered is not explained until it grows again", function()
		local engine, server, ana, beto = start({ Pellets = 0, Hazards = true }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 700, 20 })
		play.put(server, beto, { -900, 0, 20 })
		engine:Run(1)
		play.put(server, ana, { 0, 700, 20 + GUIDE.Grow + 1 })
		engine:Run(5) -- they know how to move
		local crystals, whirlpools = dangers(ana)
		local x, z = placeBy(crystals, GUIDE.Near - 15, crystals, whirlpools)
		-- The one that is near that place.
		local nearest, least = nil, math.huge
		for _, crystal in crystals do
			local far = (crystal[1] - x) ^ 2 + (crystal[2] - z) ^ 2
			if far < least then
				nearest, least = crystal, far
			end
		end
		play.put(server, beto, { nearest[1], nearest[2], 900 })
		engine:Run(0.5)
		check.that(#play.colony(server, beto).Pieces > 1, "it has not been shattered")
		play.put(server, beto, { -900, 0, 20 })
		engine:Run(0.3)
		play.put(server, ana, { x, z, 30 })
		check.equal(waitForCard(engine, ana, 4), nil, "there is nothing there now")
		checkQuiet(engine)
	end)

	test("after the first lives there is only a reminder of the keys, and then nothing", function()
		for _, case in
			{
				{ Lives = GUIDE.NewLives - 1, Card = true, Keys = false },
				{ Lives = GUIDE.NewLives, Card = false, Keys = true },
				{ Lives = GUIDE.HintLives - 1, Card = false, Keys = true },
				{ Lives = GUIDE.HintLives, Card = false, Keys = false },
				{ Lives = GUIDE.NewLives, Card = false, Keys = false, Touch = true },
			}
		do
			local name = `after {case.Lives} lives`
			local engine, server, ana = start({ Pellets = 0, Data = known(case.Lives) }, { { Touch = case.Touch } })
			play.join(engine, ana)
			play.put(server, ana, { 0, 0, 100 })
			engine:Run(0.5)
			check.equal(card(ana) ~= nil, case.Card, `{name}: a card`)
			check.equal(canvas(ana).Keys.Visible, case.Keys, `{name}: the keys`)
			if case.Keys then
				check.equal(canvas(ana).Keys.Split.Cap.Key.Text, "SPACE")
				check.equal(canvas(ana).Keys.WordSplit.Text, "divide")
				check.equal(canvas(ana).Keys.Throw.Cap.Key.Text, "W")
			end
			engine:Run(GUIDE.HintSeconds)
			check.equal(canvas(ana).Keys.Visible, false, `{name}: the keys after a while`)
			checkQuiet(engine)
		end
	end)

	test("each device has its own words, also when it changes, and touch shows which button it is", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Touch = true, Locale = "es-es" } })
		play.join(engine, ana)
		play.put(server, ana, { 0, 0, 20 })
		engine:Run(0.3)
		check.equal(card(ana), "Arrastra el dedo para moverte. Come las luces para crecer.")
		ana:SetDevice("Gamepad")
		engine:Run(0.1)
		check.equal(card(ana), "Muévete con el stick. Come las luces para crecer.")
		check.equal(canvas(ana).Guide.KeyMove.KeyView.Visible, true, "the stick")
		ana:SetTouch(true)
		engine:Run(0.1)
		check.equal(canvas(ana).Guide.KeyMove.KeyView.Visible, false, "there is no key for a finger")
		play.put(server, ana, { 0, 0, 58 })
		local actions = canvas(ana).Actions
		local function isMarked(name: string): boolean
			return actions[name]:FindFirstChildOfClass("UIStroke").Thickness > 2
		end
		check.equal(isMarked("Split"), false)
		check.equal(waitForCard(engine, ana, 5), "Divídete: tu mitad sale lanzada hacia delante y llega más lejos.")
		check.equal(isMarked("Split"), true, "the button to divide")
		check.equal(isMarked("Throw"), false)
		ana:HoldButton(actions.Split)()
		engine:Run(0.2)
		check.equal(isDone(ana), true)
		check.equal(isMarked("Split"), false, "after using it")
		play.put(server, ana, { 0, 0, 100 })
		check.equal(waitForCard(engine, ana, 5), "Lanza un poco de masa: como cebo o para alimentar a un amigo.")
		check.equal(isMarked("Throw"), true, "the button to throw mass")
		engine:Run(GUIDE.TaskSeconds + 1)
		check.equal(isMarked("Throw"), false, "after a while")
		checkQuiet(engine)
	end)

	-- Every card on every screen.
	for _, screen in screens.LIST do
		test(`the cards hide nothing on a {screen.Name}`, function()
			local problems = {}
			for _, locale in screen.Locales do
				local engine, server, ana, beto = start({ Pellets = 0, Hazards = true }, {
					screens.client(screen, locale),
					{ Name = "Beto" },
				})
				play.join(engine, ana, beto)
				local seen = 0
				local function look()
					seen += 1
					local text = check.that(card(ana), `there is no card number {seen}`) or card(ana)
					for _, problem in layout.problems(ana, canvas(ana)) do
						table.insert(problems, `{text}: {problem}`)
					end
					-- All of the card, not only its letters.
					local root = canvas(ana)
					for _, other in { root.Mass, root.Ranking, root.Minimap, root.Actions.Split, root.Actions.Throw } do
						local isShown = other.Visible and other.Parent.Visible
						if isShown and layout.overlap(layout.box(root.Guide), layout.box(other)) then
							table.insert(problems, `{text}: the card is over {other.Name}`)
						end
					end
				end
				play.put(server, beto, { -900, 0, 20 })
				play.put(server, ana, { 0, 700, 20 })
				engine:Run(0.4)
				look()
				play.put(server, ana, { 0, 700, 59 })
				waitForCard(engine, ana, 5)
				look()
				ana:Require("Client/Controllers/InputController"):Press(1)
				engine:Run(0.3)
				play.put(server, ana, { 0, 700, 100 })
				waitForCard(engine, ana, 5)
				look()
				ana:Require("Client/Controllers/InputController"):Press(2)
				engine:Run(0.3)
				check.equal(isDone(ana), true)
				play.put(server, beto, { 45, 700, 90 })
				waitForCard(engine, ana, 5)
				look()
				local x, z = byCrystal(ana, 45)
				play.put(server, ana, { x, z, 30 })
				waitForCard(engine, ana, 12)
				look()
				engine:Run(GUIDE.TipSeconds)
				x, z = byWhirlpool(ana, 50)
				play.put(server, ana, { x, z, 30 })
				waitForCard(engine, ana, 5)
				look()
				check.equal(seen, 6)
				checkQuiet(engine)
			end
			check.equal(table.concat(problems, "\n"), "")
		end)
	end
end
