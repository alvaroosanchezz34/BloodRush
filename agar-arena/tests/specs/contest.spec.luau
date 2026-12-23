--[[
	Winning and losing: ranking, crown, what each life is worth, levels and what they give.
]]

local Engine = require("../harness/Engine")
local check = require("../harness/check")
local play = require("../harness/play")

local checkQuiet, start, world, serverWorld = play.quiet, play.start, play.world, play.serverWorld

return function(test)
	local sandbox = Engine.new():Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local Choices = sandbox:Require("Shared/Progress/Choices")
	local Items = sandbox:Require("Shared/Progress/Items")
	local Levels = sandbox:Require("Shared/Progress/Levels")

	local CONTEST = Config.Contest

	-- Levels

	test("levels need more and more experience and end at the last one", function()
		local total, level = 0, 1
		check.equal((Levels.of(0)), 1)
		while level < CONTEST.Levels.Max do
			local step = Levels.step(level)
			check.equal(step, CONTEST.Levels.First + (level - 1) * CONTEST.Levels.Step)
			local before, into, needed = Levels.of(total + step - 1)
			check.equal(before, level, "one point before")
			check.equal(into, step - 1)
			check.equal(needed, step)
			total += step
			level += 1
			local after, rest = Levels.of(total)
			check.equal(after, level)
			check.equal(rest, 0)
		end
		local last, into, needed = Levels.of(total * 10)
		check.equal(last, CONTEST.Levels.Max)
		check.equal(into, needed, "the bar of the last level")
	end)

	test("a life is worth what it did", function()
		local worth = CONTEST.Experience
		local life = {
			Mode = 1,
			BestMass = 800,
			Pellets = 300,
			Players = 3,
			Wild = 4,
			Seconds = 200,
			KingSeconds = 50,
			Dethroned = 1,
			BestPlace = 1,
		}
		local start = Config.Modes[1].StartMass
		local usual = (800 - start) * worth.PerMass
			+ 3 * worth.PerPlayer
			+ 4 * worth.PerWild
			+ 200 * worth.PerSecond
			+ 50 * worth.PerKingSecond
			+ worth.Dethroned
		check.equal(Levels.worth(life, 0), math.floor(usual))
		check.equal(Levels.worth(life, 0.5), math.floor(usual * 1.5), "with a bonus")
		-- In the modes where everything grows faster it is worth less.
		local frenzy = table.clone(life)
		frenzy.Mode = play.modeOf(sandbox, "Frenzy")
		frenzy.BestMass += Config.Modes[frenzy.Mode].StartMass - start
		check.equal(Levels.worth(frenzy, 0), math.floor(usual * Config.Modes[frenzy.Mode].Experience))
		-- And a round gives its prize on top of it, also to whoever had no cells at the end.
		local last = table.clone(life)
		last.Round = { Place = 1, Prize = 200 }
		check.equal(Levels.worth(last, 0), math.floor(usual + 200))
		local nothing = Levels.emptyLife(1)
		check.equal(Levels.worth(nothing, 0), 0)
		nothing.Round = { Place = 2, Prize = 40 }
		check.equal(Levels.worth(nothing, 0), 40)
		-- What everybody has at the start is not a merit, and nobody loses anything either.
		for index, mode in Config.Modes do
			local still = Levels.emptyLife(index)
			for _, mass in { 0, mode.StartMass / 2, mode.StartMass } do
				still.BestMass = mass
				check.equal(Levels.worth(still, 0), 0, `{mass} of mass in {mode.Id}`)
			end
		end
	end)

	-- Choices

	local function profile(fields: { [string]: any }?): any
		local made = {
			Saved = true,
			Experience = 0,
			BestMass = 0,
			Absorbed = 0,
			KingSeconds = 0,
			Lives = 0,
			Wins = 0,
			TeamWins = 0,
			Owned = {},
			Look = Choices.defaultLook(),
			Settings = Choices.defaultSettings(),
		}
		for name, value in fields or {} do
			made[name] = value
		end
		return made
	end

	test("each cosmetic asks for what it says", function()
		local sources = {}
		for _, item in Items.All do
			local unlock = item.Unlock
			sources[unlock.Kind] = true
			if unlock.Kind == "Level" then
				local experience = 0
				for level = 1, unlock.Value - 1 do
					experience += Levels.step(level)
				end
				check.equal(Items.isOwned(item, profile({ Experience = experience })), true, item.Id)
				if unlock.Value > 1 then
					check.equal(Items.isOwned(item, profile({ Experience = experience - 1 })), false, item.Id)
				end
			elseif Items.FEATS[unlock.Kind] then
				check.equal(Items.isOwned(item, profile({ [unlock.Kind] = unlock.Value })), true, item.Id)
				check.equal(Items.isOwned(item, profile({ [unlock.Kind] = unlock.Value - 1 })), false, item.Id)
			else
				-- Whatever they have done, it has to be given to them.
				local veteran = profile({ Experience = 1e9, BestMass = 1e6, Absorbed = 1e6, KingSeconds = 1e6 })
				check.equal(Items.isOwned(item, veteran), false, item.Id)
				check.equal(Items.isOwned(item, profile({ Owned = { [item.Id] = true } })), true, item.Id)
			end
			check.equal(Items.find(item.Id), item)
			check.equal(Items.at(item.Kind, item.Index), item)
		end
		for _, kind in { "Level", "Absorbed", "BestMass", "KingSeconds", "Wins", "TeamWins", "Chest", "Gacha" } do
			check.that(sources[kind], `nothing comes from {kind}`)
		end
		check.equal(Items.find("Nothing"), nil)
		check.equal(Items.at("Hat", 0), nil)
	end)

	test("only choices that exist and are allowed are valid", function()
		local beginner = profile({ Owned = { Royal = true } })
		local valid = {
			{ "Skin", "Classic" },
			{ "Skin", "Ring" },
			{ "Skin", "Royal" }, -- given to them
			{ "Paint", "" },
			{ "Paint", Config.Paints[12].Id },
			{ "Hat", "" },
			{ "Trail", "" },
			{ "Burst", "" },
			{ "Music", 0 },
			{ "Quality", 3 },
			{ "Names", 0 },
		}
		local wrong = {
			{ "Skin", "Galaxy" }, -- not unlocked yet
			{ "Skin", 1 },
			{ "Skin", "" },
			{ "Skin", Config.Paints[1].Id }, -- of another kind
			{ "Paint", 1 },
			{ "Paint", "Gold" },
			{ "Hat", "Classic" },
			{ "Hat", {} },
			{ "Color", 1 },
			{ "Music", 101 },
			{ "Music", -1 },
			{ "Music", 33.3 },
			{ "Music", 0 / 0 },
			{ "Music", math.huge },
			{ "Music", "50" },
			{ "Quality", true },
			{ "Experience", 1e9 },
			{ "Sparks", 1e9 },
			{ "Mass", 1000 },
			{ 1, 1 },
			{ {}, {} },
		}
		for _, case in valid do
			check.equal(Choices.isValid(case[1], case[2], beginner), true, `{case[1]} = {case[2]}`)
		end
		for _, case in wrong do
			check.equal(Choices.isValid(case[1], case[2], beginner), false, `{case[1]} = {case[2]}`)
		end
		check.equal(Choices.isValid(nil, nil, beginner), false)
	end)

	test("what a player has chosen becomes what the others draw", function()
		local look = Choices.defaultLook()
		local outfit = Choices.outfit(look, 7)
		check.equal(outfit.Skin, 1)
		check.equal(outfit.Paint, 7, "the colour of whoever has not chosen")
		for _, kind in { "Hat", "Trail", "Burst" } do
			check.equal(outfit[kind], 0, kind)
		end
		look.Paint, look.Hat = Config.Paints[3].Id, Config.Hats[5].Id
		outfit = Choices.outfit(look, 7)
		check.equal(outfit.Paint, 3)
		check.equal(outfit.Hat, 5)
	end)

	-- Ranking and crown

	local function ranking(client: any): any
		return client:Require("Client/Controllers/RankingController").Ranking
	end
	-- The texts that a client has shown at the top of the screen since this was called.
	local function listen(client: any): { string }
		local said = {}
		local controller = client:Require("Client/Controllers/NewsController")
		local real = controller.Say
		controller.Say = function(self: any, message: string, color: any)
			if world(client).Playing then
				table.insert(said, message)
			end
			real(self, message, color)
		end
		return said
	end

	test("everybody sees the same ranking, each one with their own place", function()
		local engine, server, ana, beto, carla = start({ Pellets = 0 }, { {}, {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { -300, 0, 100 })
		play.put(server, beto, { 300, 0, 200 }, { 330, 0, 40 })
		engine:Run(1.5)
		for client, place in { [ana] = 2, [beto] = 1, [carla] = 0 } do
			local shown = ranking(client)
			check.equal(shown.Place, place, `place of {client.Player.Name}`)
			check.equal(shown.Total, 2)
			check.equal(#shown.Top, 2)
			check.equal(shown.Top[1].Owner, play.contender(server, beto).Owner)
			check.near(shown.Top[1].Mass, 240, 2, "mass of all the cells of the first one")
			check.near(shown.Top[2].Mass, 100, 1)
		end
		-- The best place is remembered.
		play.put(server, beto, { 300, 0, 30 })
		engine:Run(1.5)
		play.put(server, beto, { 300, 0, 200 })
		engine:Run(1.5)
		check.equal(play.colony(server, ana).BestPlace, 1)
		check.equal(ranking(ana).Place, 2)
		checkQuiet(engine)
	end)

	test("only the best ones are sent, however many there are", function()
		local engine, server, ana = start({ Pellets = 0, Wild = true }, { {} })
		play.join(engine, ana)
		play.put(server, ana, { 0, 0, 20 })
		play.colony(server, ana).ShieldTick = math.huge
		engine:Run(3)
		local shown = ranking(ana)
		check.that(shown.Total > CONTEST.Ranking.Places + 2, `only {shown.Total} in the arena`)
		check.equal(#shown.Top, CONTEST.Ranking.Places)
		check.that(shown.Place > CONTEST.Ranking.Places, `place {shown.Place}`)
	end)

	test("the crown needs mass, and somebody clearly bigger to change hands", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		local king = CONTEST.King
		local anaOwner, betoOwner = play.contender(server, ana).Owner, play.contender(server, beto).Owner
		local function masses(ofAna: number, ofBeto: number, expected: number, moment: string)
			play.put(server, ana, { -300, 0, ofAna })
			play.put(server, beto, { 300, 0, ofBeto })
			engine:Run(1.2)
			check.equal(play.arena(server).King, expected, `king {moment}`)
			check.equal(ranking(ana).King, expected, `king for a client {moment}`)
		end
		masses(king.MinMass - 5, 100, 0, "when nobody is big enough")
		masses(king.MinMass + 10, 100, anaOwner, "with one big enough")
		check.near(ranking(beto).KingX, -300, 1, "place of the king")
		masses(400, 400 * king.Margin - 8, anaOwner, "with somebody a little bigger")
		masses(400, 400 * king.Margin + 8, betoOwner, "with somebody clearly bigger")
		masses(400, king.MinMass - 5, anaOwner, "when the king becomes small")
		masses(100, 100, 0, "when both are small")
		checkQuiet(engine)
	end)

	test("wearing the crown is counted and everybody hears about it", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		local forAna, forBeto = listen(ana), listen(beto)
		play.put(server, ana, { -300, 0, 500 })
		play.put(server, beto, { 300, 0, 20 })
		engine:Run(10)
		check.near(play.colony(server, ana).KingSeconds, 10, 1)
		check.equal(play.colony(server, beto).KingSeconds, 0)
		local Text = Config.Text.en
		check.equal(table.concat(forAna, "|"), Text.YouAreKing)
		check.equal(table.concat(forBeto, "|"), (string.gsub(Text.NewKing, "{name}", ana.Player.Name)))

		-- Beto absorbs the king.
		play.put(server, ana, { 0, 0, 500 })
		play.put(server, beto, { 5, 0, 900 })
		engine:Run(1.5)
		check.equal(play.colony(server, ana), nil)
		check.equal(play.colony(server, beto).Dethroned, 1)
		check.equal(play.colony(server, beto).Players, 1)
		check.equal(play.arena(server).King, play.contender(server, beto).Owner)
		local heard = table.concat(forBeto, "|")
		for _, text in { Text.YouTookCrown, Text.YouAreKing } do
			check.that(string.find(heard, text, 1, true), `Beto did not hear "{text}": {heard}`)
		end
		checkQuiet(engine)
	end)

	-- Lives

	test("losing a life is told to its player, with everything that they did", function()
		local engine, server, ana, beto = start({}, { {}, {} })
		play.join(engine, ana, beto)
		local lives = {}
		ana:Find("Shared/Remotes/WorldEvent").OnClientEvent:Connect(function(kind: string, payload: any)
			if kind == "LifeOver" then
				table.insert(lives, payload)
			end
		end)
		local profiles = ana:Require("Client/Controllers/ProfileController")
		local stop = play.hunt(ana)
		engine:Run(15)
		stop()
		local eaten = play.colony(server, ana).Pellets
		check.that(eaten > 5, "hardly anything was eaten")
		play.put(server, ana, { 0, 0, 100 })
		play.put(server, beto, { 5, 0, 900 })
		engine:Run(1)

		check.equal(#lives, 1)
		local over = lives[1]
		check.equal(over.By, play.contender(server, beto).Owner)
		check.near(over.Life.BestMass, 100, 3)
		check.that(over.Life.Pellets >= eaten, "pellets")
		check.near(over.Life.Seconds, 16, 1.5)
		local outcome = over.Outcome
		check.equal(outcome.Earned, Levels.worth(over.Life, 0))
		check.equal(outcome.Points, outcome.Earned, "points for the pass")
		check.equal(outcome.Record, false, "the first life is not a record")
		check.equal(over.Life.Mode, 1)
		check.equal(over.Life.Round, nil, "there are no rounds here")
		check.equal(profiles.Profile.Experience, outcome.Earned)
		local levelUps = (Levels.of(outcome.Earned) - 1) * Config.Economy.LevelUp.Count
		check.equal(profiles.Profile.Sparks, Config.Shop.Welcome[1].Count + outcome.Sparks + levelUps)
		check.equal(profiles.Profile.Lives, 1)
		check.equal(profiles.Profile.BestMass, math.round(over.Life.BestMass))
		check.equal(world(ana).Playing, false)

		-- Another life, bigger than the first one.
		ana:Click(play.canvas(ana).Summary.PlayAgain)
		engine:Run(1)
		check.equal(world(ana).Playing, true)
		play.put(server, ana, { 5, 0, 300 })
		engine:Run(1)
		check.equal(#lives, 2)
		check.equal(lives[2].Outcome.Record, true)
		check.equal(profiles.Profile.Lives, 2)
		check.equal(profiles.Profile.Experience, lives[1].Outcome.Earned + lives[2].Outcome.Earned)
		checkQuiet(engine)
	end)

	test("absorbing wild cells counts apart from absorbing players", function()
		local engine, server, ana = start({ Wild = true, Pellets = 0 }, { {} })
		play.join(engine, ana)
		local colony = play.colony(server, ana)
		colony.ShieldTick = 1e9
		engine:Run(3)
		local prey
		for owner, other in table.clone(serverWorld(server).Colonies) do
			if owner ~= colony.Owner then
				if prey then
					serverWorld(server):RemoveColony(owner)
				end
				prey = prey or other
			end
		end
		play.arrange(server, serverWorld(server), prey, { 5, 0, 30 })
		play.put(server, ana, { 0, 0, 900 })
		engine:Run(0.3)
		check.equal(colony.Wild, 1)
		check.equal(colony.Players, 0)
		checkQuiet(engine)
	end)

	test("while waiting, a player sees the arena: the best one, or who absorbed them", function()
		local engine, server, ana, beto, carla = start({ Pellets = 0 }, { {}, {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { -300, 0, 100 })
		play.put(server, beto, { 300, 0, 400 })
		engine:Run(1.5)
		local anaOwner, betoOwner = play.contender(server, ana).Owner, play.contender(server, beto).Owner
		check.equal(world(carla).Followed, betoOwner, "who has never played")
		check.that(play.count(world(carla).Cells) == 1, "they see somebody else")
		-- Changing all the time would be dizzying: only when it is much smaller.
		play.put(server, ana, { -300, 0, 500 })
		engine:Run(1.5)
		check.equal(world(carla).Followed, betoOwner, "with somebody a little bigger")
		play.put(server, ana, { -300, 0, 900 })
		engine:Run(1.5)
		check.equal(world(carla).Followed, anaOwner, "with somebody much bigger")

		play.join(engine, carla)
		play.put(server, carla, { 303, 0, 100 })
		engine:Run(1)
		check.equal(world(carla).Playing, false)
		check.equal(world(carla).Followed, betoOwner, "after being absorbed by them")
		local camera = carla:Require("Client/Controllers/CameraController")
		engine:Run(2)
		check.near(camera.X, 300, 30, "place of the camera")
		checkQuiet(engine)
	end)

	test("new levels and what they give are announced", function()
		local roblox = require("@lune/roblox")
		local engine, _, ana = start({ Pellets = 0 }, { {} })
		play.join(engine, ana)
		local said = listen(ana)
		ana:Press(roblox.Enum.KeyCode.X) -- experience, only in Studio
		engine:Run(1)
		local profiles = ana:Require("Client/Controllers/ProfileController")
		local level = Levels.of(profiles.Profile.Experience)
		check.that(level > 3, `level {level}`)
		local heard = table.concat(said, "|")
		check.that(string.find(heard, `Level {level}!`, 1, true), heard)
		check.that(string.find(heard, "New: Eyes", 1, true), heard)
		checkQuiet(engine)
	end)
end
