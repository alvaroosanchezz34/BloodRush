--[[
	What is saved of each player: nothing can be lost, whatever happens with the data
	stores, and nothing wrong can get in.
]]

local Engine = require("../harness/Engine")
local check = require("../harness/check")
local play = require("../harness/play")

local checkQuiet, start = play.quiet, play.start

return function(test)
	local sandbox = Engine.new():Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local Choices = sandbox:Require("Shared/Progress/Choices")
	local Items = sandbox:Require("Shared/Progress/Items")
	local Levels = sandbox:Require("Shared/Progress/Levels")
	local Profile = sandbox:Require("Server/Progress/Profile")
	local Economy = sandbox:Require("Server/Progress/Economy")

	local PROGRESS = Config.Progress
	local STORE, RECORDS = PROGRESS.StoreName, PROGRESS.RecordsName
	local COUNTERS = { "Experience", "BestMass", "Absorbed", "KingSeconds", "Lives", "Wins", "TeamWins", "Sparks" }

	local function life(fields: { [string]: number }?): any
		local made = Levels.emptyLife(1)
		made.Seconds = 1
		for name, value in fields or {} do
			made[name] = value
		end
		return made
	end

	-- Profile

	test("whatever is stored, only what has the right shape is read", function()
		local garbage = {
			0,
			"text",
			true,
			{},
			{ Experience = "many", Lives = -3, BestMass = 0 / 0, Skin = 5, Color = 99, Settings = 7 },
			{ Skin = "Gone", Color = 1.5, Settings = { Music = 1000, Names = "yes", Other = 3 } },
			{ Look = { Skin = "Violet", Paint = 3, Hat = "Gone", Trail = {}, Burst = "Classic" } },
			{ Look = { Skin = "" }, Owned = { "Royal", Royal = 1 }, Stock = { Ticket = "5", [3] = 2 }, Luck = 8 },
			{ Gift = { Day = "today" }, Day = 5, Week = { Counts = {} }, Month = { Period = 0 / 0, Premium = true } },
		}
		for index, raw in garbage do
			local profile = Profile.new()
			profile:Load(raw)
			local view = profile:View()
			for _, name in COUNTERS do
				check.equal(view[name], 0, `{name} in {index}`)
			end
			check.equal(view.Look.Skin, "Classic", `skin in {index}`)
			for _, kind in { "Paint", "Hat", "Trail", "Burst" } do
				check.equal(view.Look[kind], "", `{kind} in {index}`)
			end
			for _, setting in Config.Settings do
				check.equal(view.Settings[setting.Name], setting.Default, setting.Name)
			end
			check.equal(view.Settings.Other, nil)
			check.equal(next(view.Owned), nil, `things owned in {index}`)
			check.equal(next(view.Stock), nil, `stock in {index}`)
			check.equal(view.Gift.Day, 0)
			for _, term in { view.Day, view.Week, view.Month } do
				check.equal(term.Period, 0, `period in {index}`)
				check.equal(term.Premium, false)
			end
		end
	end)

	test("what the first version saved is still there", function()
		local profile = Profile.new()
		profile:Load({
			Version = 1,
			Experience = 90,
			BestMass = 640,
			Absorbed = 12,
			KingSeconds = 30,
			Lives = 7,
			Skin = "Ring",
			Color = 3,
			Settings = { Music = 20 },
		})
		local view = profile:View()
		check.equal(view.Experience, 90)
		check.equal(view.BestMass, 640)
		check.equal(view.Absorbed, 12)
		check.equal(view.Lives, 7)
		check.equal(view.Look.Skin, "Ring")
		check.equal(view.Look.Paint, "Amber", "the third colour")
		check.equal(view.Settings.Music, 20)
		check.equal(view.Sparks, 0)
		-- And it is written with the shape of this one.
		local saved = Profile.merge(Profile.read({ Skin = "Ring", Color = 3 }), {})
		check.equal(saved.Look.Skin, "Ring")
		check.equal(saved.Skin, nil)
		check.equal(saved.Version, 2)
	end)

	-- Does what a data store does with a profile.
	local function save(profile: any, stored: any, works: boolean): any
		local changes = profile:BeginSave()
		local result = if works then Profile.merge(Profile.read(stored), changes) else stored
		profile:EndSave(works, if works then result else nil)
		return result
	end
	local function addLife(profile: any, fields: { [string]: number }): any
		return Economy.finishLife(profile, life(fields), Engine.DATE)
	end

	test("an old server does not erase what a newer version has saved", function()
		local newer = {
			Version = 7,
			Experience = 300,
			LevelPaid = 3,
			Pets = { Cat = true },
			Owned = { SkinOfTomorrow = true },
			Stock = { ChestOfTomorrow = 2 },
			Look = { Skin = "SkinOfTomorrow", Paint = "Violet", Aura = "Gold" },
			Settings = { Music = 10, Shake = 1 },
		}
		local profile = Profile.new()
		profile:Load(newer)
		check.equal(profile:View().Look.Skin, "Classic", "something that is not known here")
		check.that(profile:Choose("Music", 20))
		check.that(profile:Choose("Paint", ""))
		profile:Change({ Experience = 50 })
		local saved = Profile.save(newer, profile:BeginSave())
		check.equal(saved.Version, 7)
		check.equal(saved.Experience, 350)
		check.that(saved.Pets.Cat and saved.Owned.SkinOfTomorrow, "what is only in the new version")
		check.equal(saved.Stock.ChestOfTomorrow, 2)
		check.equal(saved.Look.Skin, "SkinOfTomorrow", "their skin")
		check.equal(saved.Look.Aura, "Gold")
		check.equal(saved.Look.Paint, "", "what has been chosen here")
		check.equal(saved.Settings.Music, 20)
		check.equal(saved.Settings.Shake, 1)
	end)

	test("each save only adds what is new", function()
		local profile, stored = Profile.new(), nil
		profile:Load(nil)
		addLife(profile, { BestMass = 500, Players = 2, Wild = 1, Seconds = 30 })
		local experience, sparks = profile:View().Experience, profile:View().Sparks
		check.that(experience > 0 and sparks > 0, "the life is worth nothing")
		stored = save(profile, stored, true)
		check.equal(stored.Experience, experience)
		check.equal(stored.Sparks, sparks)
		check.equal(stored.Absorbed, 3)
		check.equal(profile:HasChanges(), false)
		check.equal(profile:View().Experience, experience, "the view after saving")
		addLife(profile, { BestMass = 100 })
		stored = save(profile, stored, true)
		check.equal(stored.Lives, 2)
		check.equal(stored.BestMass, 500, "the best mass is not lost")
	end)

	test("what could not be saved waits for the next time, in the right order", function()
		local profile = Profile.new()
		profile:Load({ Experience = 100, Lives = 1 })
		check.equal(profile:Choose("Music", 10), true)
		addLife(profile, { Players = 1 })
		save(profile, nil, false)
		check.equal(profile:HasChanges(), true)
		check.equal(profile:View().Settings.Music, 10)
		-- Changed again while a save is on its way, which then fails.
		profile:BeginSave()
		profile:Choose("Music", 90)
		profile:Choose("Paint", "Violet")
		addLife(profile, { Players = 1 })
		check.equal(profile:View().Lives, 3, "the view in the middle of a save")
		profile:EndSave(false, nil)
		check.equal(profile:View().Settings.Music, 90, "the last choice wins")
		local stored = save(profile, { Experience = 100, Lives = 1 }, true)
		check.equal(stored.Lives, 3)
		check.equal(stored.Settings.Music, 90)
		check.equal(stored.Look.Paint, "Violet")
	end)

	test("two servers that save the same player at once do not erase each other", function()
		local first, second = Profile.new(), Profile.new()
		local month = 2027 * 12
		local stored: any = {
			Experience = 1000,
			Lives = 10,
			BestMass = 700,
			LevelPaid = 100, -- so that only the lives count
			Sparks = 500,
			Stock = { Ticket = 2 },
			Month = { Period = month, Points = 100 },
		}
		first:Load(stored)
		second:Load(stored)
		addLife(first, { BestMass = 900, Players = 5 })
		addLife(second, { BestMass = 800, Players = 3 })
		local earned = first:View().Experience + second:View().Experience - 2000
		local sparks = first:View().Sparks + second:View().Sparks - 500
		-- One of them spends while the other one receives.
		check.that(Economy.openChest(first, "BronzeChest", math.random), "the chest did not open")
		second:Change({ Stock = { Ticket = 3 }, Owned = { Royal = true } })
		stored = save(first, stored, true)
		stored = save(second, stored, true)
		check.equal(stored.Lives, 12)
		check.equal(stored.Absorbed, 8)
		check.equal(stored.BestMass, 900)
		check.equal(stored.Experience, 1000 + earned)
		check.equal(stored.Sparks, sparks - Config.Shop.Chests[1].Price)
		check.equal(stored.Stock.Ticket, 5)
		check.equal(stored.Owned.Royal, true)
		check.equal(play.count(stored.Owned), 2, "what both of them gave")
		check.that(stored.Month.Points >= 100 + earned, "points of both")
	end)

	test("of two periods only the last one counts, whoever is saved first", function()
		for _, order in { { 1, 2 }, { 2, 1 } } do
			local changes = {
				{
					Day = { Period = 50, Counts = { Pellets = 10, BestMass = 300 }, Done = { ["1"] = true } },
					Gift = { Day = 50, Step = 3 },
				},
				{
					Day = { Period = 51, Counts = { Pellets = 4, BestMass = 200 }, Bought = { ["2"] = true } },
					Gift = { Day = 51, Step = 4 },
				},
			}
			local stored = Profile.read(nil)
			for _, index in order do
				stored = Profile.read(Profile.merge(stored, changes[index]))
			end
			check.equal(stored.Day.Period, 51)
			check.equal(stored.Day.Counts.Pellets, 4)
			check.equal(stored.Day.Done["1"], nil)
			check.equal(stored.Day.Bought["2"], true)
			check.equal(stored.Gift.Day, 51, "the gift of the day")
			check.equal(stored.Gift.Step, 4)
			-- And inside the same one, everything is added up except for the biggest mass.
			stored = Profile.merge(stored, { Day = { Period = 51, Counts = { Pellets = 6, BestMass = 150 } } })
			check.equal(stored.Day.Counts.Pellets, 10)
			check.equal(stored.Day.Counts.BestMass, 200)
		end
	end)

	test("only a bigger mass is a personal best, and the first life is not one", function()
		local profile = Profile.new()
		profile:Load(nil)
		check.equal(addLife(profile, { BestMass = 300 }).Record, false, "the first life")
		check.equal(addLife(profile, { BestMass = 250 }).Record, false, "a smaller one")
		check.equal(addLife(profile, { BestMass = 301 }).Record, true, "a bigger one")
	end)

	-- In a real server

	-- So that a spec does not have to wait for minutes.
	local OFTEN = {
		{ "Progress", "AutosaveSeconds = %d+", "AutosaveSeconds = 30" },
		{ "Progress", "RetrySeconds = %d+", "RetrySeconds = 0.5" },
	}

	local function profileOf(client: any): any
		return client:Require("Client/Controllers/ProfileController").Profile
	end
	-- A server only opens the stores of one of the two kinds: Studio or the published game.
	local function kept(data: any, name: string): any
		return data.Stores[`{name}/Studio`] or data.Stores[name] or {}
	end
	local function stored(data: any, userId: number): any
		return kept(data, STORE)[`player_{userId}`]
	end
	-- Plays a life of this mass that ends absorbed by nobody: the player just leaves.
	local function live(engine: any, server: any, client: any, mass: number)
		play.join(engine, client)
		play.put(server, client, { 0, 0, mass })
		engine:Run(1)
	end

	test("the progress survives leaving and coming back", function()
		local data = Engine.newData()
		local engine, server, ana = start({ Data = data, Pellets = 0 }, { {} })
		check.equal(profileOf(ana).Saved, true)
		live(engine, server, ana, 400)
		local profiles = ana:Require("Client/Controllers/ProfileController")
		profiles:Choose("Paint", "Violet")
		profiles:Choose("Skin", "Ring")
		profiles:Choose("Music", 0)
		engine:Run(1)
		check.equal(play.contender(server, ana).Outfit.Paint, 4, "colour for the others")
		check.equal(play.contender(server, ana).Outfit.Skin, 2, "skin for the others")
		engine:Leave(ana)
		engine:Run(1)
		local saved = stored(data, 1)
		check.near(saved.BestMass, 400, 2)
		check.equal(saved.Lives, 1)
		check.that(saved.Experience > 30, "experience of the life that was going on")
		checkQuiet(engine)

		local another, _, again = start({ Data = data, Pellets = 0 }, { {} })
		local view = profileOf(again)
		check.equal(view.Experience, saved.Experience)
		check.equal(view.Sparks, saved.Sparks)
		check.equal(view.Look.Paint, "Violet")
		check.equal(view.Look.Skin, "Ring")
		check.equal(view.Settings.Music, 0)
		check.equal(play.world(again).Me.Outfit.Paint, 4)
		check.equal(play.world(again).Me.Outfit.Skin, 2)
		checkQuiet(another)
	end)

	test("somebody who comes back at once finds everything", function()
		local data = Engine.newData()
		local engine, server, ana = start({ Data = data, Pellets = 0, Studio = false }, { {} })
		live(engine, server, ana, 400)
		data.Failures = 2 -- the save takes a while, and so does the record
		engine:Leave(ana)
		local back = engine:Join({ UserId = ana.Player.UserId })
		engine:Run(1)
		check.equal(stored(data, 1), nil, "it is already saved")
		engine:Run(6)
		check.equal(stored(data, 1).Lives, 1)
		check.equal(profileOf(back).Lives, 1, "lives that they see")
		check.near(profileOf(back).BestMass, 400, 2)
		checkQuiet(engine)
	end)

	test("requests that fail are repeated, and nothing is lost if they fail for minutes", function()
		local data = Engine.newData()
		data.Failures = 2
		local options = { Data = data, Pellets = 0, Studio = false, Changes = OFTEN }
		local engine, server, ana = start(options, { {} })
		check.equal(profileOf(ana).Saved, true, "before the data store has answered")
		engine:Run(4)
		check.equal(profileOf(ana).Saved, true)
		live(engine, server, ana, 300)
		data.Failures = 1000
		server:Require("Server/Services/ProgressService"):AddLife(
			server:Require("Server/Services/PlayerService").Sessions[ana.ServerPlayer],
			life({ BestMass = 50, Players = 1 })
		)
		engine:Run(45)
		play.warned(server, "saving 1 failed")
		check.equal(stored(data, 1), nil, "nothing was saved yet")
		data.Failures = 0
		engine:Run(35)
		check.equal(stored(data, 1).Lives, 1)
		engine:Leave(ana)
		engine:Run(1)
		check.equal(stored(data, 1).Lives, 2)
		checkQuiet(engine)
	end)

	test("if the progress cannot be read, the player is told and what they do is added later", function()
		local data = Engine.newData()
		play.fill(data, STORE, { player_1 = { Experience = 5000, Lives = 80, BestMass = 2000 } })
		data.Failures = 1000
		local options = { Data = data, Pellets = 0, Studio = false, Changes = OFTEN }
		local engine, server, ana = start(options, { {} })
		engine:Run(15)
		play.warned(server, "loading 1 failed")
		check.equal(profileOf(ana).Saved, false)
		check.equal(play.canvas(ana).Menu.Notice.Text, Config.Text.en.NotSaved)
		check.equal(next(profileOf(ana).Stock), nil, "nobody knows whether they are new")
		data.Failures = 0
		live(engine, server, ana, 300)
		engine:Leave(ana)
		engine:Run(2)
		local saved = stored(data, 1)
		check.equal(saved.Lives, 81)
		check.equal(saved.BestMass, 2000)
		check.that(saved.Experience > 5000, "experience")
	end)

	test("in a place that is not published the game works without saving", function()
		local data = Engine.newData()
		data.Published = false
		local engine, server, ana = start({ Data = data, Pellets = 0, Changes = OFTEN }, { {} })
		live(engine, server, ana, 300)
		check.equal(profileOf(ana).Saved, false)
		ana:Require("Client/Controllers/ProfileController"):Choose("Music", 20)
		engine:Run(1)
		check.equal(profileOf(ana).Settings.Music, 20)
		check.equal(ana:Require("Client/Controllers/ProfileController").Records.Available, false)
		engine:Leave(ana)
		engine:Run(65)
		checkQuiet(engine)
	end)

	test("in Studio without access to the data stores it gives up at once", function()
		local data = Engine.newData()
		data.Failures = 1e9
		local engine, _, ana = start({ Data = data, Pellets = 0 }, { {} })
		engine:Run(20)
		check.equal(profileOf(ana).Saved, false)
		check.that(data.Requests <= 3, `{data.Requests} requests`)
		checkQuiet(engine)
	end)

	test("when the server closes, the lives that are going on are saved", function()
		local data = Engine.newData()
		local engine, server, ana, beto = start({ Data = data, Pellets = 0, Studio = false }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { -300, 0, 500 })
		play.put(server, beto, { 300, 0, 700 })
		engine:Run(1)
		data.Failures = 3 -- also with a bad day of the data stores
		check.equal(engine:Close(), true, "it finished in time")
		for userId, mass in { 500, 700 } do
			check.equal(stored(data, userId).Lives, 1, `lives of {userId}`)
			check.near(stored(data, userId).BestMass, mass, 2)
		end
	end)

	test("what is done in Studio is kept apart from the published game", function()
		local data = Engine.newData()
		data.Stores[STORE] = { player_1 = { Lives = 7, LevelPaid = 1, Sparks = 30, BestMass = 40 } }
		data.Stores[RECORDS] = { ["77"] = 900 }
		local engine, server, ana = start({ Data = data, Pellets = 0 }, { {} })
		check.equal(profileOf(ana).Lives, 0, "lives, in Studio")
		check.equal(#ana:Require("Client/Controllers/ProfileController").Records.List, 0, "records, in Studio")
		live(engine, server, ana, 9000)
		engine:Leave(ana)
		engine:Run(1)
		check.equal(stored(data, 1).Lives, 1)
		checkQuiet(engine)

		local real = data.Stores[STORE].player_1
		check.equal(real.Lives, 7)
		check.equal(real.Sparks, 30)
		check.equal(real.BestMass, 40)
		check.equal(play.count(data.Stores[RECORDS]), 1, "records of the published game")
		local published, _, beto = start({ Data = data, Pellets = 0, Studio = false }, { {} })
		published:Run(1)
		check.equal(profileOf(beto).Lives, 7)
		check.equal(#beto:Require("Client/Controllers/ProfileController").Records.List, 1)
		checkQuiet(published)
	end)

	test("a player cannot choose what they have not earned", function()
		local data = Engine.newData()
		local engine, server, ana, cheater = start({ Data = data, Pellets = 0 }, { {}, { Name = "Cheater" } })
		play.join(engine, ana, cheater)
		local remote = cheater:Find("Shared/Remotes/SaveChoice")
		for _, choice in
			{
				{ "Skin", "Royal" },
				{ "Paint", "Gold" },
				{ "Hat", "Classic" },
				{ "Trail", "" },
				{ "Experience", 1e9 },
				{ "Sparks", 1e9 },
				{ "Music", 0 / 0 },
				{ "BestMass", 12000 },
			}
		do
			remote:FireServer(table.unpack(choice))
			remote:FireServer(choice[1], { choice[2] })
			engine:Run(1)
		end
		remote:FireServer()
		engine:Run(1)
		local outfit = play.contender(server, cheater).Outfit
		check.equal(outfit.Skin, 1)
		check.equal(outfit.Hat, 0)
		local view = profileOf(cheater)
		check.equal(view.Experience, 0)
		check.equal(view.Sparks, Config.Shop.Welcome[1].Count)
		check.equal(view.Look.Skin, "Classic")
		check.equal(view.Look.Paint, "")
		check.equal(view.Settings.Music, 50)
		-- And a flood of requests does not become a flood of anything else.
		local answers = 0
		cheater:Find("Shared/Remotes/WorldEvent").OnClientEvent:Connect(function(kind: string)
			answers += if kind == "Profile" then 1 else 0
		end)
		for index = 1, 500 do
			remote:FireServer("Paint", Config.Paints[index % 5 + 1].Id)
		end
		engine:Run(1)
		check.that(answers <= 20, `{answers} answers`)
		checkQuiet(engine)
	end)

	test("each feat gives its cosmetic as soon as it is done, and not before", function()
		local kinds = {}
		for _, item in Items.All do
			local feat, value = item.Unlock.Kind, item.Unlock.Value
			if Items.FEATS[feat] then
				local before, after = Profile.new(), Profile.new()
				before:Load({ Lives = 1, [feat] = value - 1 })
				after:Load({ Lives = 1, [feat] = value })
				check.equal(Choices.isValid(item.Kind, item.Id, before:View()), false, `{item.Id} too soon`)
				check.equal(Choices.isValid(item.Kind, item.Id, after:View()), true, `{item.Id} is not given`)
				kinds[feat] = true
			end
		end
		check.equal(play.count(kinds), play.count(Items.FEATS), "feats that give something")
	end)

	test("a refused choice goes back to what the server says", function()
		local engine, server, ana = start({ Pellets = 0 }, { {} })
		local profiles = ana:Require("Client/Controllers/ProfileController")
		profiles:Choose("Skin", "Galaxy")
		check.equal(profiles.Profile.Look.Skin, "Classic", "one that is not unlocked")
		-- This client believes that it has everything.
		profiles.Profile.Experience = 1e6
		profiles.Profile.Owned.Royal = true
		for _, skin in { "Galaxy", "Royal" } do
			profiles:Choose("Skin", skin)
			check.equal(profiles.Profile.Look.Skin, skin)
			engine:Run(1)
			check.equal(profiles.Profile.Look.Skin, "Classic")
			check.equal(play.contender(server, ana).Outfit.Skin, 1)
			profiles.Profile.Experience = 1e6
			profiles.Profile.Owned.Royal = true
		end
		checkQuiet(engine)
	end)

	test("what is chosen is not undone by an answer that was already on its way", function()
		local data = Engine.newData()
		play.fill(data, STORE, { player_1 = { Lives = 1, LevelPaid = 1, Owned = { Royal = true } } })
		local engine, server, ana = start({ Data = data, Pellets = 0 }, { { UserId = 1, Ping = 0.4 } })
		local profiles = ana:Require("Client/Controllers/ProfileController")
		local session = server:Require("Server/Services/PlayerService").Sessions[ana.ServerPlayer]
		server:Require("Server/Services/ProgressService"):Refresh(session)
		engine:Run(0.1)
		profiles:Choose("Skin", "Royal")
		local seen = {}
		ana:OnFrame(function()
			seen[profiles.Profile.Look.Skin] = true
		end)
		engine:Run(2)
		check.equal(play.count(seen), 1, "the skin goes back and forth")
		check.that(seen.Royal)
		check.equal(play.contender(server, ana).Outfit.Skin, Items.find("Royal").Index)
		checkQuiet(engine)
	end)

	test("a slider sends its last value and not every one", function()
		local engine, server, ana = start({ Pellets = 0 }, { {} })
		local profiles = ana:Require("Client/Controllers/ProfileController")
		local received = {}
		server:Find("Shared/Remotes/SaveChoice").OnServerEvent:Connect(function(_: any, name: string, value: any)
			table.insert(received, `{name}={value}`)
		end)
		for value = 60, 100, 10 do
			profiles:Choose("Music", value)
			engine:Run(0.05)
		end
		check.equal(profiles.Profile.Settings.Music, 100, "applied at once")
		engine:Run(1)
		check.equal(table.concat(received, " "), "Music=100")
		check.equal(profiles.Profile.Settings.Music, 100)
	end)

	-- Records

	test("the records have the best mass of each player, from the biggest", function()
		local data = Engine.newData()
		play.fill(data, RECORDS, { ["1"] = 300, ["77"] = 5000, ["78"] = 2000 })
		local engine, server, ana, beto = start({ Data = data, Pellets = 0 }, { {}, {} })
		local controller = ana:Require("Client/Controllers/ProfileController")
		engine:Run(1)
		check.equal(controller.Records.Available, true)
		check.equal(#controller.Records.List, 3)
		check.equal(controller.Records.List[1].Mass, 5000)
		check.that(#controller.Records.List[1].Name > 0, "a record without a name")

		-- Ana improves hers, and Beto has one that is too small to count.
		play.join(engine, ana, beto)
		play.put(server, ana, { -300, 0, 3000 })
		play.put(server, beto, { 300, 0, PROGRESS.Records.MinMass - 10 })
		engine:Run(1)
		engine:Leave(ana)
		engine:Leave(beto)
		engine:Run(1)
		check.near(kept(data, RECORDS)["1"], 3000, 10)
		check.equal(kept(data, RECORDS)["2"], nil)
		check.equal(kept(data, RECORDS)["77"], 5000)

		-- A worse life does not replace it.
		local another, anotherServer, again = start({ Data = data, Pellets = 0 }, { {} })
		live(another, anotherServer, again, 500)
		another:Leave(again)
		another:Run(1)
		check.near(kept(data, RECORDS)["1"], 3000, 10)
		checkQuiet(engine)

		-- Not even when their profile is not known, so any life looks like the best one.
		play.fill(data, STORE, nil)
		local last, lastServer, unknown = start({ Data = data, Pellets = 0 }, { {} })
		live(last, lastServer, unknown, 500)
		last:Leave(unknown)
		last:Run(1)
		check.near(stored(data, 1).BestMass, 500, 5)
		check.near(kept(data, RECORDS)["1"], 3000, 10, "the record")

		-- The players of a local test in Studio have negative numbers: nobody has to see them.
		local studio, studioServer, tester = start({ Data = data, Pellets = 0 }, { { UserId = -1, Name = "Tester" } })
		live(studio, studioServer, tester, 9000)
		studio:Leave(tester)
		studio:Run(1)
		check.near(stored(data, -1).BestMass, 9000, 90, "their own progress")
		check.equal(kept(data, RECORDS)["-1"], nil)
	end)

	test("the list is refreshed from time to time without asking too much", function()
		local data = Engine.newData()
		local engine = start({ Data = data, Pellets = 0 }, { { Fps = 10 } })
		local before = data.Requests
		engine:Run(5 * PROGRESS.Records.RefreshSeconds + 5)
		-- One request for the list each time; this player has nothing new to save.
		check.between(data.Requests - before, 4, 6, "requests")
	end)
end
