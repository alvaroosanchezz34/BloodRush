--[[
	The weekly cup: what each life is worth, who is in which place, and that every prize gets
	to whoever has won it, once, whatever happens with the data stores.
]]

local roblox = require("@lune/roblox")

local Engine = require("../harness/Engine")
local check = require("../harness/check")
local layout = require("../harness/layout")
local play = require("../harness/play")

local KeyCode = roblox.Enum.KeyCode
local canvas, checkQuiet, start = play.canvas, play.quiet, play.start

local DAY, WEEK = 86400, 7 * 86400
-- Midnight of the Monday after the week with which servers start.
local MONDAY = (play.WEEK + 1) * WEEK - 3 * DAY

return function(test)
	local sandbox = Engine.new():Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local Calendar = sandbox:Require("Shared/Economy/Calendar")
	local Cup = sandbox:Require("Shared/Economy/Cup")
	local Items = sandbox:Require("Shared/Progress/Items")
	local Levels = sandbox:Require("Shared/Progress/Levels")
	local Profile = sandbox:Require("Server/Progress/Profile")
	local Economy = sandbox:Require("Server/Progress/Economy")

	local CUP = Config.Cup
	local NOW = Engine.DATE

	-- A life that is worth this many points for the cup, below Cup.Full.
	local function life(points: number, mode: number?): any
		local made = Levels.emptyLife(mode or 1)
		local rules, worth = Config.Modes[made.Mode], Config.Contest.Experience
		local plain = points / rules.Cup / rules.Experience
		made.Seconds = math.min(60, plain / worth.PerSecond)
		made.BestMass = rules.StartMass + (plain - made.Seconds * worth.PerSecond) / worth.PerMass
		check.near(Cup.worth(made), points, 1, "what this life is worth")
		return made
	end

	local function player(more: any?): any
		local profile = Profile.new()
		local data = { Lives = 1, LevelPaid = 100, Experience = 1e6 }
		for name, value in more or {} do
			data[name] = value
		end
		profile:Load(data)
		return profile
	end

	local function describe(won: { any }): string
		local texts = {}
		for index, each in won do
			texts[index] = `{each.Item or each.Kind} {each.Refund or each.Count}`
		end
		table.sort(texts)
		return table.concat(texts, ", ")
	end

	local function listOf(points: { number }): { any }
		local list = {}
		for index, each in points do
			list[index] = { UserId = index, Name = `P{index}`, Points = each }
		end
		return list
	end

	-- Rules

	test("a life is worth its experience, times what its mode says, and less and less over a limit", function()
		check.equal(Cup.worth(Levels.emptyLife(1)), 0)
		for index, mode in Config.Modes do
			local before = -1
			for mass = 0, 60000, 500 do
				local made = Levels.emptyLife(index)
				made.BestMass, made.Players = mass, 2
				local worth, plain = Cup.worth(made), Levels.worth(made, 0) * mode.Cup
				check.that(worth > before, `{mode.Id}: more mass is not worth more at {mass}`)
				check.that(worth % 1 == 0, "only whole points")
				if plain <= CUP.Full then
					check.near(worth, plain, 1, `{mode.Id} at {mass}`)
				else
					check.that(worth < plain and worth >= CUP.Full, `{mode.Id} at {mass}: {worth}`)
				end
				before = worth
			end
		end
		local short, long = life(CUP.Full), Levels.emptyLife(1)
		long.BestMass = short.BestMass * 100
		check.near(Cup.worth(long) / Cup.worth(short), 10, 0.2, "a life that is a hundred times better")
	end)

	test("only the best lives count, from the best one", function()
		local lives = {}
		for index = 1, CUP.Lives + 3 do
			lives = Cup.best(lives, { index * 7 % (CUP.Lives + 3) + 1 })
		end
		check.equal(#lives, CUP.Lives)
		for index, worth in lives do
			check.equal(worth, CUP.Lives + 4 - index, `number {index}`)
		end
		check.equal(table.concat(Cup.best({ 5, 3 }, { 5, 4 }), " "), "5 5 4 3", "two that are the same")
		check.equal(Cup.points({ 5, 5, 4 }), 14)
		check.equal(Cup.points({}), 0)
	end)

	test("the ones with the same points share the best place", function()
		local list = listOf({ 900, 700, 700, 500 })
		for userId, place in { 1, 2, 2, 4 } do
			check.equal(Cup.finalPlace(list, userId), place, `place of {userId}`)
			check.equal(Cup.place(list, userId, list[userId].Points), place)
		end
		check.equal(Cup.finalPlace(list, 9), nil, "somebody who is not there")
		check.equal(Cup.place(list, 9, 700), 2)
		check.equal(Cup.place(list, 9, 600), 4)
		check.equal(Cup.place(list, 9, CUP.MinPoints), 5)
		check.equal(Cup.place(list, 9, CUP.MinPoints - 1), nil, "with too few")
		check.equal(Cup.place(list, 4, 901), 1, "their own old points do not count against them")
		local full = {}
		for index = 1, CUP.Places do
			full[index] = 5000 - index
		end
		check.equal(Cup.place(listOf(full), 999, 5000 - CUP.Places), CUP.Places, "as many as the last one")
		check.equal(Cup.place(listOf(full), 999, 4999 - CUP.Places), nil, "after the last one")
		check.equal(Cup.missing(listOf(full), 1000), 5000 - CUP.Places - 1000)
		check.equal(Cup.missing(list, 20), CUP.MinPoints - 20, "a list where there is room")
	end)

	test("the list has the points that the player has now", function()
		local function describeList(list: { any }): string
			local texts = {}
			for index, entry in list do
				texts[index] = `{entry.UserId}:{entry.Points}`
			end
			return table.concat(texts, " ")
		end
		local list = listOf({ 900, 700, 500 })
		local function with(userId: number, points: number): string
			return describeList(Cup.with(list, { UserId = userId, Name = "Me", Points = points }))
		end
		check.equal(with(9, 0), "1:900 2:700 3:500")
		check.equal(with(9, CUP.MinPoints), `1:900 2:700 3:500 9:{CUP.MinPoints}`)
		check.equal(with(9, 1000), "9:1000 1:900 2:700 3:500")
		check.equal(with(3, 800), "1:900 3:800 2:700")
		check.equal(with(3, 700), "1:900 2:700 3:700")
		check.equal(with(3, 100), "1:900 2:700 3:500", "the list knows better")
		check.equal(describeList(list), "1:900 2:700 3:500", "the original one")
		local full = {}
		for index = 1, CUP.Places do
			full[index] = 5000 - index
		end
		local all = Cup.with(listOf(full), { UserId = 999, Name = "Me", Points = 4990 })
		check.equal(#all, CUP.Places)
		check.equal(all[11].UserId, 999)
	end)

	test("a better place never wins less, and every cosmetic of the cup can be won", function()
		local function value(place: number): number
			local total = 0
			for _, good in Cup.prize(place) do
				if good.Kind == "Sparks" then
					total += good.Count
				elseif good.Item then
					total += Config.Rarities[Items.find(good.Item).Rarity].Price
				else
					total += 400 * good.Count -- a chest is always worth something
				end
			end
			return total
		end
		local seen = {}
		for place = 1, CUP.Places do
			check.that(#Cup.prize(place) > 0, `nothing for the place {place}`)
			check.that(
				place == 1 or value(place) <= value(place - 1),
				`the place {place} wins more than the one before`
			)
			for _, good in Cup.prize(place) do
				if good.Item then
					seen[good.Item] = place -- the last one that wins it
				end
			end
		end
		check.equal(#Cup.prize(CUP.Places + 1), 0, "after the last one")
		local count = 0
		for _, item in Items.from("Cup") do
			count += 1
			check.equal(seen[item.Id], item.Unlock.Value, `the last place that wins {item.Id}`)
		end
		check.equal(count, play.count(seen))
		check.that(count >= 5, "there are too few")
	end)

	-- Profile and economy

	test("a life adds its points to the ones of its week", function()
		local profile = player()
		local first = Economy.finishLife(profile, life(300), NOW)
		check.equal(first.Cup, 300)
		check.equal(table.concat(profile:View().Week.Best, " "), "300")
		for index = 2, CUP.Lives do
			Economy.finishLife(profile, life(10 * index), NOW)
		end
		-- With all of them, only what is better than the worst one adds something.
		check.equal(Economy.finishLife(profile, life(20), NOW).Cup, 0, "as good as the worst one")
		check.equal(Economy.finishLife(profile, life(50), NOW).Cup, 30, "better than the worst one")
		check.equal(#profile:View().Week.Best, CUP.Lives)
		check.equal(Economy.finishLife(profile, life(1), NOW).Cup, 0)

		-- Another week starts from nothing.
		local later = Economy.finishLife(profile, life(40), NOW + WEEK)
		check.equal(later.Cup, 40)
		check.equal(table.concat(profile:View().Week.Best, " "), "40")
		check.equal(profile:View().Week.Period, play.WEEK + 1)
	end)

	test("each goal gives its chest once every week", function()
		local profile = player()
		local goals = CUP.Goals
		local won = Economy.finishLife(profile, life(CUP.Full), NOW).Won
		check.equal(#won, if CUP.Full >= goals[1].Points then 1 else 0)
		local reached = 0
		for _ = 1, 3 * CUP.Lives do
			local made = life(CUP.Full)
			made.BestMass *= 2
			for _, each in Economy.finishLife(profile, made, NOW).Won do
				reached += 1
				check.equal(each.Kind, goals[reached].Good.Kind, `goal {reached}`)
				check.that(
					Cup.points(profile:View().Week.Best) >= goals[reached].Points,
					`the goal {reached} was given too soon`
				)
			end
		end
		check.equal(reached, #goals, "goals")
		check.equal(play.count(profile:View().Week.Claimed), #goals)
		-- One enormous life can reach more than one at once, in another week.
		local huge = life(CUP.Full)
		huge.BestMass *= 100
		check.equal(
			describe(Economy.finishLife(profile, huge, NOW + WEEK).Won),
			"BronzeChest 1, GoldChest 1, SilverChest 1"
		)
		-- While nobody knows what they already had, nothing is given. It is not lost.
		local unknown = player()
		unknown.Known = false
		check.equal(#Economy.finishLife(unknown, huge, NOW).Won, 0, "without knowing")
		unknown.Known = true
		check.equal(#Economy.finishLife(unknown, life(50), NOW).Won, #goals, "once it is known")
	end)

	test("nothing counts for the cup in a private server", function()
		local profile = player()
		local made = life(CUP.Full)
		made.BestMass *= 100
		local outcome = Economy.finishLife(profile, made, NOW, true)
		check.equal(outcome.Cup, 0)
		check.equal(#outcome.Won, 0)
		check.that(outcome.Earned > 1000, "the experience is the same as anywhere")
		check.equal(#profile:View().Week.Best, 0)
	end)

	test("the prize of a week is given once, and never after the one of a later week", function()
		local profile = player({ CupPaid = 100 })
		check.equal(#Economy.payCup(profile, 100, 1), 0, "a week that is already paid")
		local before = profile:View().Sparks
		local won = Economy.payCup(profile, 101, 1)
		local expected = 5
		for _ in CUP.Prizes[1].Goods do
			expected += 1
		end
		check.equal(#won, expected)
		for _, item in Items.from("Cup") do
			check.equal(profile:View().Owned[item.Id], true, item.Id)
		end
		check.equal(profile:View().Sparks - before, CUP.Prizes[1].Goods[1].Count)
		check.equal(#Economy.payCup(profile, 101, 1), 0, "the same week again")
		check.equal(#Economy.payCup(profile, 99, 1), 0, "a week before")

		-- Who is not in the list wins nothing, and that week is over for them too.
		check.equal(#Economy.payCup(profile, 102, nil), 0)
		check.equal(profile:CupPaid(), 102)
		check.equal(#Economy.payCup(profile, 102, 1), 0)

		-- What they already have turns into sparks.
		before = profile:View().Sparks
		won = Economy.payCup(profile, 103, 50)
		local refund = Config.Rarities[Items.find("Medalist").Rarity].Refund
		check.equal(profile:View().Sparks - before, CUP.Prizes[5].Goods[1].Count + refund)
		check.equal(won[#won].Refund, refund)
	end)

	test("the week is saved, joined and read without anything wrong in it", function()
		local profile = player()
		Economy.finishLife(profile, life(300), NOW)
		local stored = { Week = { Period = play.WEEK, Best = { 500, 200 }, Claimed = { ["1"] = true }, Later = 5 } }
		local saved = Profile.save(stored, profile:BeginSave())
		check.equal(table.concat(saved.Week.Best, " "), "500 300 200")
		check.equal(saved.Week.Claimed["1"], true)
		check.equal(saved.Week.Later, 5, "what a later version has added to this week")
		-- What was there of another week is not kept.
		stored.Week.Period -= 1
		profile = player()
		Economy.finishLife(profile, life(300), NOW)
		saved = Profile.save(stored, profile:BeginSave())
		check.equal(table.concat(saved.Week.Best, " "), "300")
		check.equal(saved.Week.Later, nil)

		for _, best in { 5, "many", { "a", -3, 0 / 0, math.huge, 7.5 }, { x = 3 }, {} } :: { any } do
			local read = player({ Week = { Period = play.WEEK, Best = best } }):View().Week.Best
			for _, worth in read do
				check.that(worth > 0 and worth < math.huge, `{worth} points`)
			end
			check.that(#read <= 1, "what is not a number")
		end
		local many = table.create(500, 9)
		check.equal(#player({ Week = { Period = play.WEEK, Best = many } }):View().Week.Best, CUP.Lives)
		check.equal(player({ CupPaid = "x" }):CupPaid(), 0)
	end)

	-- Server

	-- The marks of a week, by user.
	local function marks(data: any, week: number, isStudio: boolean?): { [string]: number }
		local period = play.WEEK + week
		local name = `{CUP.StoreName}_{period % CUP.Lists + 1}`
		local found = {}
		for userId, value in data.Stores[if isStudio then name .. "/Studio" else name] or {} do
			if math.floor(value / 1e7) == period then
				found[userId] = value % 1e7
			end
		end
		return found
	end

	local function sessionOf(server: any, client: any): any
		return server:Require("Server/Services/PlayerService").Sessions[client.ServerPlayer]
	end

	-- Adds a life without having to play it.
	local function finish(server: any, client: any, points: number): any
		return server:Require("Server/Services/ProgressService"):AddLife(sessionOf(server, client), life(points))
	end

	local function cupOf(client: any): any
		return client:Require("Client/Controllers/CupController")
	end

	local function profileOf(client: any): any
		return client:Require("Client/Controllers/ProfileController").Profile
	end

	-- What a client is told that it has been given, in a list that goes on growing.
	local function rewards(client: any): { any }
		local list = {}
		client:Find("Shared/Remotes/WorldEvent").OnClientEvent:Connect(function(kind: string, data: any)
			if kind == "Reward" then
				table.insert(list, data)
			end
		end)
		return list
	end

	-- Somebody who has nothing else to receive.
	local KNOWN = { Version = 2, Lives = 1, LevelPaid = 100, Experience = 1e6 }

	local function newData(users: { number }): any
		local data = Engine.newData()
		local saved = {}
		for _, userId in users do
			saved[`player_{userId}`] = KNOWN
		end
		play.fill(data, "Progress1", saved)
		return data
	end

	test("the points of each player get to everybody, in every server", function()
		local data = newData({ 1, 2, 3 })
		local engine, server, ana, beto = start({ Data = data, Studio = false }, { {}, {} })
		engine:Run(2)
		check.equal(cupOf(beto).State.Available, true)
		check.equal(cupOf(beto).State.Week, play.WEEK)
		check.equal(#cupOf(beto).State.List, 0)
		finish(server, ana, 400)
		finish(server, beto, CUP.MinPoints - 40)
		engine:Run(2)
		check.equal(marks(data, 0)["1"], 400)
		check.equal(marks(data, 0)["2"], nil, "with too few points")
		check.equal(cupOf(ana):Place(), 1, "without waiting for the list")
		check.equal(cupOf(ana):Points(), 400)
		check.equal(cupOf(beto):Place(), nil)

		-- Another life arrives a little later, and the server does not ask all the time.
		finish(server, ana, 250)
		engine:Run(2)
		check.equal(marks(data, 0)["1"], 400)
		engine:Run(CUP.SubmitSeconds)
		check.equal(marks(data, 0)["1"], 650)

		engine:Run(CUP.RefreshSeconds)
		local list = cupOf(beto).State.List
		check.equal(#list, 1)
		check.equal(list[1].Name, "Name1")
		check.equal(list[1].Points, 650)

		local other, _, carla = start({ Data = data, Studio = false }, { { UserId = 3 } })
		other:Run(2)
		check.equal(cupOf(carla).State.List[1].UserId, 1)
		checkQuiet(engine)
		checkQuiet(other)
	end)

	test("a mark never goes down, and what is left of an old week is not of this one", function()
		local data = newData({ 1 })
		play.fillCup(data, -CUP.Lists, { [1] = 9000, [50] = 8000, [51] = 7000 })
		local name = `{CUP.StoreName}_{play.WEEK % CUP.Lists + 1}`
		data.Stores[name] = table.clone(data.Stores[name])
		data.Stores[name]["60"] = play.WEEK * 1e7 + 777
		local engine, server, ana = start({ Data = data, Studio = false }, { {} })
		engine:Run(2)
		check.equal(#cupOf(ana).State.List, 1, "the ones of this week")
		check.equal(cupOf(ana).State.List[1].Points, 777)
		check.equal(cupOf(ana):Place(), nil)
		finish(server, ana, 500)
		engine:Run(2)
		check.equal(marks(data, 0)["1"], 500, "over the one of five weeks ago")
		check.equal(cupOf(ana):Place(), 2)

		-- Another server knew about more lives than this one.
		data.Stores[name]["1"] = play.WEEK * 1e7 + 5000
		finish(server, ana, 300)
		engine:Run(CUP.SubmitSeconds + 2)
		check.equal(marks(data, 0)["1"], 5000)
		checkQuiet(engine)
	end)

	test("who leaves, or is there when the server closes, does not lose their last points", function()
		local data = newData({ 1, 2 })
		local engine, server, ana, beto = start({ Data = data, Studio = false }, { {}, {} })
		engine:Run(1)
		finish(server, ana, 200)
		finish(server, beto, 200)
		engine:Run(2)
		play.join(engine, ana, beto)
		play.put(server, ana, { -300, 0, 3000 })
		play.put(server, beto, { 300, 0, 3000 })
		engine:Run(1)
		engine:Leave(ana)
		engine:Run(1)
		check.between(marks(data, 0)["1"], 450, 600, "after leaving in the middle of a life")
		data.Failures = 3
		check.equal(engine:Close(true), true, "it finished in time")
		check.between(marks(data, 0)["2"], 450, 600, "after the server has closed")

		-- What another server could not send is sent from this one, as soon as they arrive.
		data.Stores[CUP.StoreName .. "_" .. play.WEEK % CUP.Lists + 1] = {}
		local other = start({ Data = data, Studio = false }, { { UserId = 2 } })
		other:Run(3)
		check.between(marks(data, 0)["2"], 450, 600, "in the next visit")
	end)

	test("when the week is over everybody who is in the list gets their prize, once", function()
		local data = newData({ 1, 2, 3, 4 })
		play.fillCup(data, -1, { [1] = 900, [2] = 700, [3] = 700, [77] = 300 })
		local engine, server, ana, beto, carla, dani = start({ Data = data, Studio = false }, { {}, {}, {}, {} })
		local given = rewards(dani)
		engine:Run(5)
		for client, place in { [ana] = 1, [beto] = 2, [carla] = 2 } do
			local profile = profileOf(client)
			check.equal(profile.Owned.Trophy, if place == 1 then true else nil, "the one of the winner")
			check.equal(profile.Owned.Wings, true)
			check.equal(profile.Stock.GoldChest, if place == 1 then 3 else 2)
			check.equal(
				canvas(client).Reward.Stage.Title.Text,
				if place == 1 then "NUMBER 1 IN THE CUP!" else "NUMBER 2 IN THE CUP!"
			)
			check.equal(play.shown(client).Reward, true)
		end
		check.equal(#given, 0, "somebody who was not in the list")
		check.equal(play.shown(dani).Reward, nil)

		-- Who won is told to everybody.
		local winners = cupOf(dani).State.Winners
		check.equal(#winners, 3)
		check.equal(winners[1].UserId, 1)

		-- Nobody gets it again: not later, not in another server.
		local sparks = profileOf(ana).Sparks
		engine:Run(2 * CUP.RefreshSeconds)
		check.equal(profileOf(ana).Sparks, sparks)
		engine:Leave(ana)
		engine:Run(2)
		check.equal(data.Stores.Progress1.player_1.CupPaid, play.WEEK - 1)
		local other, _, again = start({ Data = data, Studio = false }, { {} })
		other:Run(5)
		check.equal(profileOf(again).Sparks, sparks)
		check.equal(profileOf(again).Stock.GoldChest, 3)
		check.equal(play.shown(again).Reward, nil)
		checkQuiet(engine)
		checkQuiet(other)
		check.that(server.Connected, "the first server is still there")
	end)

	test("prizes wait for some weeks, and only the last ones that are kept can be collected", function()
		local data = newData({ 1, 2 })
		-- The list of five weeks ago is in the same place as the one of this week.
		play.fillCup(data, -CUP.Lists, { [2] = 5000 })
		play.fillCup(data, -4, { [1] = 500 })
		play.fillCup(data, -3, { [9] = 500 })
		play.fillCup(data, -2, { [1] = 100, [9] = 500 })
		local engine, _, ana, beto = start({ Data = data, Studio = false }, { {}, {} })
		engine:Run(5)
		-- One thing after another, from the oldest one.
		local stage = canvas(ana).Reward.Stage
		check.equal(stage.Title.Text, "NUMBER 1 IN THE CUP!")
		ana:Click(stage.Continue)
		engine:Run(5)
		check.equal(stage.Title.Text, "NUMBER 2 IN THE CUP!")
		ana:Click(stage.Continue)
		engine:Run(1)
		check.equal(play.shown(ana).Reward, nil)
		check.equal(profileOf(ana).Stock.GoldChest, 5)
		check.equal(profileOf(beto).Stock.GoldChest, nil, "after too long")
		checkQuiet(engine)
	end)

	test("a week can end while everybody is playing", function()
		local data = newData({ 1, 2 })
		play.fillCup(data, 0, { [50] = 600, [51] = 300 })
		local options = { Data = data, Studio = false, Date = MONDAY - 30 }
		local engine, server, ana, beto = start(options, { {}, {} })
		engine:Run(5)
		local given = rewards(ana)
		check.between(cupOf(ana):SecondsLeft(), 20, 26, "seconds left")
		check.equal(#cupOf(ana):List(), 2)
		finish(server, ana, 400)
		engine:Run(3)
		finish(server, ana, 100) -- waiting to be sent when the week ends
		engine:Run(25)
		check.equal(cupOf(ana):Points(), 0, "another week")
		check.equal(#cupOf(ana):List(), 0)
		check.equal(#cupOf(ana).State.Winners, 0, "it is not decided yet")
		finish(server, ana, 250)
		finish(server, beto, 350)
		engine:Run(5)
		check.equal(marks(data, 0)["1"], 500, "the last points of the old week")
		check.equal(marks(data, 1)["2"], 350)
		check.equal(marks(data, 0)["2"], nil)
		engine:Run(CUP.SettleSeconds - 60)
		check.equal(marks(data, 1)["1"], 250)
		check.equal(#given, 0, "too soon")
		engine:Run(60 + CUP.RefreshSeconds)
		check.equal(#given, 1)
		check.equal(given[1].Source, "Cup")
		check.equal(given[1].Place, 2)
		check.equal(cupOf(beto).State.Winners[1].UserId, 50)
		check.equal(cupOf(beto).State.Winners[2].Name, "Name1")
		check.equal(cupOf(ana):Place(), 2, "in the new week")
		checkQuiet(engine)
	end)

	test("if the lists cannot be read nobody loses their prize", function()
		local data = newData({ 1 })
		play.fillCup(data, -1, { [1] = 900 })
		play.fillCup(data, 0, { [5] = 450 })
		for index = 1, CUP.Lists do
			data.Broken[`{CUP.StoreName}_{index}`] = true
		end
		local engine, server, ana = start({ Data = data, Studio = false }, { {} })
		engine:Run(60)
		check.equal(profileOf(ana).Saved, true)
		check.equal(cupOf(ana).State.Available, false)
		finish(server, ana, 400)
		engine:Run(1)
		check.equal(cupOf(ana):Points(), 400)
		check.equal(cupOf(ana):Place(), nil, "nobody knows how the others are doing")
		check.equal(profileOf(ana).Stock.GoldChest, nil)
		data.Broken = {}
		engine:Run(2 * CUP.RefreshSeconds)
		check.equal(profileOf(ana).Stock.GoldChest, 3)
		check.equal(cupOf(ana).State.Available, true)
		check.equal(cupOf(ana).State.List[1].Points, 450)

		-- Once it has been read, the list stays while there is not another one.
		data.Failures = 1e9
		engine:Run(3 * CUP.RefreshSeconds)
		check.equal(cupOf(ana).State.Available, true)
		check.equal(#cupOf(ana).State.List, 2)
	end)

	test("the list of a week that is over is not shown as if it were the one of this week", function()
		local data = newData({ 1 })
		play.fillCup(data, 0, { [50] = 600, [51] = 300 })
		local engine, _, ana = start({ Data = data, Studio = false, Date = MONDAY - 20 }, { {} })
		engine:Run(5)
		check.equal(#cupOf(ana):List(), 2)
		data.Failures = 1e9 -- it takes half a minute to give up
		engine:Run(20)
		check.equal(cupOf(ana).State.Week, play.WEEK)
		check.equal(#cupOf(ana):List(), 0)
	end)

	test("nobody is paid while their progress cannot be read", function()
		local data = newData({ 1 })
		play.fillCup(data, -1, { [1] = 900 })
		data.Broken.Progress1 = true
		local engine, _, ana = start({ Data = data, Studio = false }, { {} })
		engine:Run(45)
		check.equal(cupOf(ana).State.Winners[1].UserId, 1, "the list has been read")
		check.equal(profileOf(ana).Saved, false)
		check.equal(profileOf(ana).Stock.GoldChest, nil, "it is not known whether they already have it")
		data.Broken.Progress1 = nil
		local other, _, again = start({ Data = data, Studio = false }, { {} })
		other:Run(5)
		check.equal(profileOf(again).Stock.GoldChest, 3)
		other:Run(10)
		check.equal(data.Stores.Progress1.player_1.Stock.GoldChest, 3, "it is saved at once")
	end)

	test("in a private server nothing goes to the lists, but the prizes can be collected", function()
		local data = newData({ 1, 2 })
		play.fillCup(data, -1, { [1] = 900 })
		local engine, server, ana, beto = start({ Data = data, Studio = false, Private = true }, { {}, {} })
		engine:Run(5)
		check.equal(profileOf(ana).Owned.Trophy, true)
		check.equal(cupOf(ana).State.Counts, false)
		finish(server, beto, 700)
		play.dismiss(engine, ana)
		play.join(engine, ana, beto)
		play.put(server, ana, { -300, 0, 9000 })
		engine:Run(1)
		engine:Leave(ana)
		engine:Leave(beto)
		engine:Run(CUP.SubmitSeconds + 1)
		check.equal(next(marks(data, 0)), nil, "marks for the cup")
		check.equal(play.count(data.Stores.BestMass1), 0, "records")
		check.near(data.Stores.Progress1.player_1.BestMass, 9000, 90, "their own best")
		checkQuiet(engine)

		-- A record made there does not hide a later one that everybody could have seen.
		local public, publicServer, again = start({ Data = data, Studio = false }, { {} })
		public:Run(2)
		play.dismiss(public, again)
		play.join(public, again)
		play.put(publicServer, again, { 0, 0, 4000 })
		public:Run(1)
		public:Leave(again)
		public:Run(1)
		check.near(data.Stores.BestMass1["1"], 4000, 40)
		check.that(marks(data, 0)["1"] > 300, "marks of the public server")
		checkQuiet(public)
	end)

	test("the players of a local test have no place in the lists", function()
		local data = newData({})
		local engine, server, tester = start({ Data = data }, { { UserId = -1, Name = "Tester" } })
		engine:Run(2)
		play.dismiss(engine, tester)
		finish(server, tester, 600)
		engine:Leave(tester)
		engine:Run(1)
		check.equal(next(marks(data, 0, true)), nil)
		checkQuiet(engine)
	end)

	test("in Studio everything of the cup can be tried with a key", function()
		local data = newData({ 1 })
		local engine, _, ana = start({ Data = data }, { {} })
		engine:Run(2)
		ana:Press(KeyCode.C)
		engine:Run(4)
		check.equal(canvas(ana).Reward.Stage.Title.Text, "NUMBER 1 IN THE CUP!")
		check.equal(profileOf(ana).Owned.Trophy, true)
		checkQuiet(engine)

		local published, _, cheater = start({ Data = newData({ 1 }), Studio = false }, { {} })
		published:Run(2)
		cheater:Press(KeyCode.C)
		published:Run(2)
		check.equal(profileOf(cheater).Owned.Trophy, nil)
	end)

	test("the lists are read only from time to time, and told only when they change", function()
		local data = newData({ 1 })
		local engine, _, ana = start({ Data = data, Studio = false }, { { Fps = 10 } })
		engine:Run(10)
		local before, told = data.Requests, 0
		cupOf(ana).Changed:Connect(function()
			told += 1
		end)
		engine:Run(5 * CUP.RefreshSeconds)
		local records = 5 * CUP.RefreshSeconds / Config.Progress.Records.RefreshSeconds
		check.between(data.Requests - before, 5 + math.floor(records), 6 + math.ceil(records), "requests")
		check.equal(told, 0, "messages with the same list")
	end)

	test("absorbing the same player again and again stops counting, and those of the group never do", function()
		local SAME = Config.Contest.SamePlayer
		local data = newData({ 1, 2, 3 })
		local engine, server, ana, beto, carla = start({ Data = data, Studio = false }, { {}, {}, {} })
		engine:Run(1)
		play.join(engine, ana, beto, carla)
		-- The victim always wears the crown when they are absorbed.
		local function absorb(victim: any)
			if play.serverWorld(server).Colonies[play.contender(server, victim).Owner] == nil then
				play.join(engine, victim)
			end
			play.put(server, ana, { 0, 0, 2000 })
			play.put(server, victim, { 2, 0, 50 })
			play.arena(server).King = play.contender(server, victim).Owner
			engine:Run(0.3)
			check.equal(play.serverWorld(server).Colonies[play.contender(server, victim).Owner], nil, "absorbed")
		end
		for _ = 1, SAME.Times + 2 do
			absorb(beto)
		end
		absorb(carla)
		check.equal(play.colony(server, ana).Players, SAME.Times + 1)
		check.equal(play.colony(server, ana).Dethroned, SAME.Times + 1)
		-- Neither in another life, until some time goes by. Going to another arena ends this one.
		for _, arena in { 2, 1 } do
			play.world(ana):RequestArena(arena)
			engine:Run(1)
			check.equal(play.contender(server, ana).Arena, arena)
		end
		play.join(engine, ana)
		absorb(beto)
		check.equal(play.colony(server, ana).Players, 0, "in the next life")
		engine:Run(SAME.Seconds)
		absorb(beto)
		absorb(beto)
		check.equal(play.colony(server, ana).Players, 1, "some time later")

		local group = ana:Require("Client/Controllers/PartyController")
		group:Invite(3)
		engine:Run(1)
		carla:Require("Client/Controllers/PartyController"):Answer(true)
		engine:Run(1)
		check.equal(#group.Members, 2)
		absorb(carla)
		check.equal(play.colony(server, ana).Players, 1, "somebody of the group")
		check.equal(play.colony(server, ana).Dethroned, 1, "a king of the group")
		checkQuiet(engine)
	end)

	-- What the player sees

	-- "1,234 points more and you are in the list"
	local function missing(points: number): string
		local thousands = math.floor(points / 1000)
		local text = if thousands > 0 then string.format("%d,%03d", thousands, points % 1000) else tostring(points)
		return `{text} points more and you are in the list`
	end

	test("the window of the cup tells how the week goes", function()
		local data = newData({ 1 })
		data.Stores.Progress1.player_1 = {
			Version = 2,
			Lives = 1,
			LevelPaid = 100,
			Experience = 1e6,
			Week = { Period = play.WEEK, Best = { 700, 500, 300 }, Claimed = { ["1"] = true } },
		}
		play.fillCup(data, 0, { [11] = 4000, [12] = 1500, [13] = 1200, [14] = 900 })
		play.fillCup(data, -1, { [11] = 5000, [15] = 4321 })
		local engine, server, ana = start({ Data = data }, { {} })
		engine:Run(3)
		local menu = canvas(ana).Menu
		check.equal(menu.Cup.Texts.Title.Text, "WEEKLY CUP")
		check.equal(menu.Cup.Texts.Note.Text, "You are number 2")
		local window = play.open(engine, ana, "Cup")
		local week = window.Content.Week
		local function rows(): string
			local texts = {}
			for index = 1, CUP.Places do
				local row = week.List:FindFirstChild(`Row{index}`)
				if row and row.Visible then
					local mark = if row.BackgroundTransparency < 1 then "*" else ""
					texts[index] = `{row.Place.Text}{mark} {row:FindFirstChild("Name").Text} {row.Points.Text}`
				end
			end
			return table.concat(texts, ", ")
		end
		check.equal(rows(), "1 Name11 4,000, 2 Name12 1,500, 2* Player1 1,500, 4 Name13 1,200, 5 Name14 900")
		check.equal(week.Own.CupPlace.Text, "2")
		check.equal(week.Own.CupPoints.Text, "1,500")
		check.equal(week.Own.Note.Text, "Your best 10 lives of the week add up")
		check.equal(week.Goals.Goal1.Check.Visible, true)
		check.equal(week.Goals.Goal2.Check.Visible, false)
		check.near(week.Goals.GoalsBar.Fill.Size.X.Scale, (1 + 500 / 1500) / 3, 1e-6, "how far the next goal is")
		check.equal(week.Last.Winner1.Text, "1.  Name11  ·  5,000")
		check.equal(week.Last.Winner2.Text, "2.  Name15  ·  4,321")
		check.equal(week.Last.Winner3.Text, "")
		check.equal(window.Content.Time.Text, "Ends in 4 d 11 h")

		-- A life that ends changes everything at once.
		finish(server, ana, 700)
		engine:Run(1.2)
		check.equal(week.Own.CupPoints.Text, "2,200")
		check.equal(week.List.Row2.Points.Text, "2,200")

		-- The prizes, with the ones of this player marked.
		ana:Click(window.Content.PrizesTab)
		local prizes = window.Content.Prizes
		check.equal(prizes.Visible, true)
		check.equal(week.Visible, false)
		local first = 1
		for index, prize in CUP.Prizes do
			local row = prizes[`Prize{index}`]
			check.equal(row.Place.Text, if first == prize.Place then `{first}` else `{first}-{prize.Place}`)
			local pictures = 0
			for _, child in row:GetChildren() do
				pictures += if child.Name == "Picture" then 1 else 0
			end
			check.equal(pictures, #Cup.prize(prize.Place), `what the prize {index} has`)
			check.equal(row.UIStroke.Transparency == 0, first <= 2 and prize.Place >= 2, `mark of the prize {index}`)
			first = prize.Place + 1
		end
		checkQuiet(engine)
	end)

	test("the window says what is missing, and when nothing counts", function()
		local data = newData({ 1, 2 })
		local full = {}
		for userId = 11, 10 + CUP.Places do
			full[userId] = 5000 - userId
		end
		play.fillCup(data, 0, full)
		local engine, server, ana = start({ Data = data }, { {} })
		engine:Run(3)
		local week = play.open(engine, ana, "Cup").Content.Week
		local last = 5000 - 10 - CUP.Places
		check.equal(week.Own.CupPlace.Text, "-")
		check.equal(week.Own.CupPoints.Text, "0")
		check.equal(week.Own.Note.Text, missing(last))
		check.equal(canvas(ana).Menu.Cup.Texts.Note.Text, "Ends in 4 d 11 h")
		finish(server, ana, 60)
		engine:Run(1.2)
		check.equal(week.Own.Note.Text, missing(last - 60))
		check.that(layout.isInView(week.List, week.List.Row1), "the first one is not in view")

		-- Who is far down in the list sees their own row without looking for it.
		for _ = 1, 6 do
			finish(server, ana, CUP.Full)
		end
		finish(server, ana, 40)
		engine:Run(1.2)
		local place = tonumber(week.Own.CupPlace.Text)
		check.between(place, 80, 100, "place")
		check.that(layout.isInView(week.List, week.List[`Row{place}`]), "their row is not in view")

		local private, privateServer, beto = start({ Data = data, Private = true }, { { UserId = 2 } })
		private:Run(3)
		check.equal(
			play.open(private, beto, "Cup").Content.Week.Own.Note.Text,
			"Lives in a private server do not count"
		)
		check.equal(finish(privateServer, beto, 500).Cup, 0)
		local unpublished = Engine.newData()
		unpublished.Published = false
		local offline, _, carla = start({ Data = unpublished }, { { Locale = "es-es" } })
		offline:Run(3)
		play.dismiss(offline, carla)
		check.equal(canvas(carla).Menu.Cup.Texts.Title.Text, "COPA SEMANAL")
		local content = play.open(offline, carla, "Cup").Content
		check.equal(content.Week.Message.Text, "La copa no está disponible ahora mismo")
		check.equal(content.Week.Own.Note.Text, "Suman tus 10 mejores vidas de la semana")
		checkQuiet(engine)
	end)

	test("the summary of a life tells what it has added to the cup", function()
		local data = newData({ 1 })
		local engine, server, ana, beto = start({ Data = data }, { {}, {} })
		engine:Run(1)
		play.join(engine, ana, beto)
		-- Ana reaches that mass and then Beto absorbs her.
		local function summaryOf(mass: number): any
			play.put(server, ana, { 0, 0, mass })
			engine:Run(0.2)
			play.put(server, beto, { 2, 0, 9000 })
			engine:Run(1)
			local summary = canvas(ana).Summary
			check.equal(summary.Visible, true, "the summary")
			return summary
		end
		local summary = summaryOf(3000)
		check.equal(summary.Cup.Visible, true)
		check.between(play.number(summary.Cup.Amount.Text), 290, 330, "points for the cup")
		-- The four of them are in the middle of the window.
		check.equal(summary.Experience.Position.X.Offset + summary.Cup.Position.X.Offset + 128, 620)

		-- A life that is worse than all the ones that count does not add anything.
		for _ = 1, CUP.Lives do
			finish(server, ana, 500)
		end
		play.join(engine, ana)
		summary = summaryOf(200)
		check.equal(summary.Cup.Visible, false)
		check.equal(summary.Experience.Position.X.Offset + summary.Pass.Position.X.Offset + 128, 620)
		checkQuiet(engine)
	end)

	test("the calendar of the spec is the one of the game", function()
		check.equal(Calendar.period("Week", NOW), play.WEEK)
		check.equal(Calendar.endOf("Week", NOW), MONDAY)
	end)
end
