--[[
	What is on offer and what is won: the dates, the luck and the rules, without a server.
]]

local Engine = require("../harness/Engine")
local check = require("../harness/check")

-- Seconds since 1970, from a real calendar.
local DATES = {
	-- date, time, Monday of its week, months since the year 0, first of the next month
	{ "2024-02-29 23:59:59", 1709251199, "2024-02-26", 2024 * 12 + 1, "2024-03-01" },
	{ "2024-03-01 00:00:00", 1709251200, "2024-02-26", 2024 * 12 + 2, "2024-04-01" },
	{ "2026-12-31 23:59:59", 1798761599, "2026-12-28", 2026 * 12 + 11, "2027-01-01" },
	{ "2027-01-01 00:00:00", 1798761600, "2026-12-28", 2027 * 12, "2027-02-01" },
	{ "2027-01-03 12:00:00", 1798977600, "2026-12-28", 2027 * 12, "2027-02-01" },
	{ "2027-01-04 00:00:00", 1799020800, "2027-01-04", 2027 * 12, "2027-02-01" },
	{ "2100-02-28 12:00:00", 4107499200, "2100-02-22", 2100 * 12 + 1, "2100-03-01" },
}
local MIDNIGHTS = {
	["2024-02-26"] = 1708905600,
	["2024-03-01"] = 1709251200,
	["2024-04-01"] = 1711929600,
	["2026-12-28"] = 1798416000,
	["2027-01-01"] = 1798761600,
	["2027-01-04"] = 1799020800,
	["2027-02-01"] = 1801440000,
	["2100-02-22"] = 4106937600,
	["2100-03-01"] = 4107542400,
}
local DAY, WEEK = 86400, 7 * 86400

return function(test)
	local sandbox = Engine.new():Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local Calendar = sandbox:Require("Shared/Economy/Calendar")
	local Dice = sandbox:Require("Shared/Economy/Dice")
	local Items = sandbox:Require("Shared/Progress/Items")
	local Levels = sandbox:Require("Shared/Progress/Levels")
	local Loot = sandbox:Require("Shared/Economy/Loot")
	local Missions = sandbox:Require("Shared/Economy/Missions")
	local Offers = sandbox:Require("Shared/Economy/Offers")
	local Pass = sandbox:Require("Shared/Economy/Pass")
	local Choices = sandbox:Require("Shared/Progress/Choices")
	local Profile = sandbox:Require("Server/Progress/Profile")
	local Economy = sandbox:Require("Server/Progress/Economy")
	local Codes = sandbox:Require("Server/Progress/Codes")

	local SHOP, PASS, ECONOMY = Config.Shop, Config.Pass, Config.Economy
	local NOW = Engine.DATE

	-- A generator that always gives the same numbers.
	local function dice(seed: number): () -> number
		return function(): number
			seed = seed * 16807 % 2147483647
			return seed / 2147483647
		end
	end

	-- A player who is not new, with this many sparks.
	local function player(sparks: number?, more: any?): any
		local profile = Profile.new()
		local data = { Lives = 1, LevelPaid = 1, Sparks = sparks or 0 }
		for name, value in more or {} do
			data[name] = value
		end
		profile:Load(data)
		return profile
	end

	local function life(fields: { [string]: any }?, mode: number?): any
		local made = Levels.emptyLife(mode or 1)
		for name, value in fields or {} do
			made[name] = value
		end
		return made
	end

	-- Dates

	test("days, weeks and months are the ones of the calendar", function()
		for _, date in DATES do
			local now = date[2]
			check.equal(Calendar.period("Month", now), date[4], `month of {date[1]}`)
			check.equal(Calendar.endOf("Month", now), MIDNIGHTS[date[5]], `end of the month of {date[1]}`)
			check.equal(Calendar.endOf("Week", now), MIDNIGHTS[date[3]] + WEEK, `end of the week of {date[1]}`)
			check.equal(
				Calendar.period("Week", now),
				Calendar.period("Week", MIDNIGHTS[date[3]]),
				`the week of {date[1]} starts on Monday`
			)
			check.equal(Calendar.period("Week", MIDNIGHTS[date[3]] - 1), Calendar.period("Week", now) - 1)
			check.equal(Calendar.endOf("Day", now), (math.floor(now / DAY) + 1) * DAY)
		end
	end)

	test("each period follows the one before, for a hundred years", function()
		for _, kind in Calendar.PERIODS do
			local now = 1767225600 -- the 1st of January of 2026
			local step = if kind == "Day" then 40 else 1
			while now < 4.9e9 do
				local number, finish = Calendar.period(kind, now), Calendar.endOf(kind, now)
				check.that(finish > now, `{kind} {number} ends before it starts`)
				check.equal(Calendar.period(kind, finish - 1), number, `last second of {kind} {number}`)
				check.equal(Calendar.period(kind, finish), number + 1, `first second after {kind} {number}`)
				now = finish + (step - 1) * DAY
			end
		end
	end)

	test("the weekend is Saturday and Sunday", function()
		local monday = MIDNIGHTS["2027-01-04"]
		for day = 0, 13 do
			local expected = day % 7 >= 5
			check.equal(Calendar.isWeekend(monday + day * DAY), expected, `day {day}`)
			check.equal(Calendar.isWeekend(monday + day * DAY + DAY - 1), expected, `end of day {day}`)
		end
	end)

	-- Dice

	test("the dice are fair, and the same for everybody", function()
		local counts = table.create(10, 0)
		for index = 1, 20000 do
			local roll = Dice.roll(index, 7)
			check.that(roll >= 0 and roll < 1, `a roll of {roll}`)
			check.equal(Dice.roll(index, 7), roll, "the same seeds")
			counts[math.floor(roll * 10) + 1] += 1
		end
		for part, count in counts do
			check.between(count, 1800, 2200, `rolls in part {part}`)
		end
		-- Worked out by hand from the definition of the hash (MurmurHash3).
		check.near(Dice.roll(1), Dice.roll(1 + 2 ^ 32), 0, "seeds are of 32 bits")
		check.that(Dice.roll(1, 2) ~= Dice.roll(2, 1), "the order of the seeds matters")
	end)

	test("a shuffle has every number once, and each one can be anywhere", function()
		local first = table.create(6, 0)
		for seed = 1, 6000 do
			local seen = {}
			local order = Dice.shuffle(6, seed)
			for _, number in order do
				check.that(number >= 1 and number <= 6 and not seen[number], "a wrong shuffle")
				seen[number] = true
			end
			check.equal(#order, 6)
			first[order[1]] += 1
		end
		for number, count in first do
			check.between(count, 850, 1150, `times that {number} was the first`)
		end
	end)

	test("in turns, nothing is repeated until everything has come out", function()
		for start = 0, 40, 5 do
			local seen = {}
			for turn = start * 5, start * 5 + 4 do
				local number = Dice.take(5, turn, 9)
				check.that(not seen[number], `{number} is repeated`)
				seen[number] = true
			end
		end
	end)

	-- Luck

	test("chests give what they say", function()
		for _, chest in SHOP.Chests do
			local random, counts = dice(77), table.create(#Config.Rarities, 0)
			local opened = 40000
			for _ = 1, opened do
				local prize = Loot.open(chest.Id, {}, random)
				local item = Items.find(prize.Item)
				check.equal(item.Unlock.Kind, "Chest", "where it comes from")
				check.equal(item.Rarity, prize.Rarity)
				check.equal(prize.Refund, 0, "refund of something new")
				counts[prize.Rarity] += 1
			end
			for rarity, chance in chest.Odds do
				check.near(counts[rarity] / opened, chance, 0.01, `{chest.Id}, rarity {rarity}`)
				if chance == 0 then
					check.equal(counts[rarity], 0)
				end
			end
		end
	end)

	test("nothing is repeated while there is something new of its rarity", function()
		local function empty(source: string, turn: (owned: any) -> any)
			local owned, missing = {}, 0
			for _ in Items.from(source) do
				missing += 1
			end
			for _ = 1, 20000 do
				local prize = turn(owned)
				local left = 0
				for _, item in Items.from(source) do
					left += if item.Rarity == prize.Rarity and not owned[item.Id] then 1 else 0
				end
				check.equal(prize.Refund, if left > 0 then 0 else Config.Rarities[prize.Rarity].Refund)
				missing -= if left > 0 then 1 else 0
				owned[prize.Item] = true
			end
			check.equal(missing, 0, `what never came out of the {source}`)
		end
		local random, luck = dice(5), table.create(#SHOP.Gacha.Guarantees, 0)
		empty("Chest", function(owned)
			return Loot.open(if random() < 0.5 then "SilverChest" else "GoldChest", owned, random)
		end)
		empty("Gacha", function(owned)
			local prize
			prize, luck = Loot.pull(owned, luck, 1, random)
			return prize
		end)
	end)

	test("the guarantees of the gachapon are kept", function()
		local random, luck = dice(3), table.create(#SHOP.Gacha.Guarantees, 0)
		local since = table.clone(luck)
		local turns, counts, featured = 60000, table.create(#Config.Rarities, 0), 0
		for _ = 1, turns do
			local prize
			prize, luck = Loot.pull({}, luck, 2, random)
			check.equal(Items.find(prize.Item).Unlock.Kind, "Gacha")
			counts[prize.Rarity] += 1
			featured += if Items.find(prize.Item).Unlock.Value == 2 then 1 else 0
			for index, guarantee in SHOP.Gacha.Guarantees do
				since[index] = if prize.Rarity >= guarantee.Rarity then 0 else since[index] + 1
				check.that(since[index] < guarantee.Turns, `{since[index]} turns without rarity {guarantee.Rarity}`)
				check.equal(luck[index], since[index], "the counter")
			end
		end
		-- With the guarantees, the good ones come a little more often than what the odds say.
		check.that(counts[4] / turns >= SHOP.Gacha.Odds[4] and counts[4] / turns < 0.08, "legendaries")
		check.near(counts[5] / turns, SHOP.Gacha.Odds[5], 0.004, "mythics")
		check.equal(counts[1], 0)
		-- Half of them, and its part of the other half.
		check.between(featured / turns, 0.55, 0.72, "share of the featured collection")
	end)

	test("the chances that are shown are the ones of the next turn", function()
		local fresh = Loot.gachaOdds({ 0, 0 })
		for rarity, chance in SHOP.Gacha.Odds do
			check.near(fresh[rarity], chance, 1e-9)
		end
		local epic = Loot.gachaOdds({ SHOP.Gacha.Guarantees[1].Turns - 1, 0 })
		check.equal(epic[2], 0)
		check.near(epic[3] + epic[4] + epic[5], 1, 1e-9)
		local legendary = Loot.gachaOdds({ 0, SHOP.Gacha.Guarantees[2].Turns - 1 })
		check.equal(legendary[3], 0)
		check.near(legendary[4] + legendary[5], 1, 1e-9)
	end)

	test("every collection is featured in turn", function()
		local seen = {}
		for week = 100, 99 + #SHOP.Gacha.Collections do
			seen[Loot.featured(week)] = true
		end
		check.equal(#seen, #SHOP.Gacha.Collections)
	end)

	-- Offers and missions

	test("offers are always cheaper, never repeated at once and change with the date", function()
		local seen = { Day = {}, Week = {}, Month = {} }
		for day = 0, 400 do
			local offers, taken = Offers.at(NOW + day * DAY), {}
			for _, period in Calendar.PERIODS do
				check.equal(#offers[period], #SHOP.Offers[period])
				local names = ""
				for slot, offer in offers[period] do
					check.equal(offer.Slot, slot)
					check.that(offer.Price > 0 and offer.Price < offer.Full, `{period} {slot} costs {offer.Price}`)
					check.equal(offer.Price % 1, 0, "price")
					for _, good in offer.Goods do
						if good.Item then
							local item = Items.find(good.Item)
							check.equal(item.Unlock.Kind, "Chest")
							check.that(not taken[good.Item], `{good.Item} is twice on offer`)
							taken[good.Item] = true
						end
						names ..= `{good.Kind}{good.Item or ""}{good.Count} `
					end
				end
				seen[period][names] = true
			end
		end
		local function count(set: { [string]: boolean }): number
			local total = 0
			for _ in set do
				total += 1
			end
			return total
		end
		check.that(count(seen.Day) > 300, "days with the same offers")
		check.that(count(seen.Week) > 20, "weeks with the same offers")
		check.that(count(seen.Month) >= 3, "months with the same offers")
	end)

	test("what is sold on its own can be on offer sooner or later", function()
		local pending = {}
		for _, item in Items.from("Chest") do
			pending[item.Id] = true
		end
		for day = 0, 500 do
			for _, list in Offers.at(NOW + day * DAY) do
				for _, offer in list do
					for _, good in offer.Goods do
						if good.Item then
							pending[good.Item] = nil
						end
					end
				end
			end
		end
		check.equal(next(pending), nil, "never on offer")
	end)

	test("each day and each week have different missions", function()
		for _, period in Missions.PERIODS do
			local combinations = {}
			for number = 1, 60 do
				local seen, name = {}, ""
				local missions = Missions.at(period, number)
				check.equal(#missions, Config.Missions[period].Count)
				for _, mission in missions do
					check.that(not seen[mission.Stat], `{mission.Stat} is twice`)
					check.that(mission.Goal > 0 and mission.Points > 0 and mission.Sparks > 0, "an empty mission")
					seen[mission.Stat] = true
					name ..= mission.Stat .. mission.Goal
				end
				combinations[name] = true
			end
			local count = 0
			for _ in combinations do
				count += 1
			end
			check.that(count > 30, `only {count} combinations`)
		end
	end)

	-- Pass

	test("points complete the tiers one by one", function()
		check.equal((Pass.tier(0)), 0)
		check.equal((Pass.tier(PASS.Points - 1)), 0)
		check.equal((Pass.tier(PASS.Points)), 1)
		check.equal((select(2, Pass.tier(PASS.Points * 2.5))), PASS.Points / 2)
		check.equal((Pass.tier(PASS.Points * 1000)), PASS.Tiers)
		check.equal((select(2, Pass.tier(PASS.Points * 1000))), PASS.Points)
	end)

	test("every season gives something in each tier, and it is of that season", function()
		for season in PASS.Seasons do
			local given = {}
			for tier = 1, PASS.Tiers do
				local free, premium = Pass.reward(season, "Free", tier), Pass.reward(season, "Premium", tier)
				check.that(free, `nothing free in tier {tier}`)
				check.that(free.Item or free.Count > 0, `an empty prize in tier {tier}`)
				for _, good in { free, premium } do
					if good and good.Item then
						local item = Items.find(good.Item)
						check.equal(item.Unlock.Kind, "Pass", good.Item)
						check.equal(item.Unlock.Value, season, good.Item)
						given[good.Item] = true
					end
				end
				-- What costs Robux never has anything to do with luck.
				check.that(premium == nil or premium.Item ~= nil, "the premium track gives something else")
			end
			for _, item in Items.from("Pass", season) do
				check.that(given[item.Id], `{item.Id} is not in its season`)
			end
		end
	end)

	test("each month has a season, and in its last days there are more points", function()
		local first = Pass.season(Calendar.period("Month", NOW))
		check.that(Pass.season(Calendar.period("Month", NOW) + 1) ~= first, "the season does not change")
		check.equal(Pass.season(Calendar.period("Month", NOW) + #PASS.Seasons), first, "it comes back")
		local finish = Calendar.endOf("Month", NOW)
		check.equal(Pass.points(100, NOW), 100)
		check.equal(Pass.points(100, finish - 1), 100 * PASS.FinalBoost)
		check.equal(Pass.points(100, finish - PASS.FinalDays * DAY - 1), 100)
	end)

	test("a season that is added later does not change the months that have already been", function()
		local january = 2027 * 12
		local function year(since: string): { number }
			local changes = { { "Pass", 'Id = "Candy",', `Id = "Candy",\n\t\tSince = "{since}",` } }
			local rules = Engine.new({ Changes = changes }):Sandbox():Require("Shared/Economy/Pass")
			local seasons = {}
			-- The answer is the same whichever month is asked for first.
			for month = 12, 1, -1 do
				seasons[month] = rules.season(january + month - 1)
			end
			return seasons
		end
		local without, with = year("2050-01"), year("2027-06")
		for month = 1, 5 do
			check.equal(with[month], without[month], `month {month}`)
		end
		check.equal(with[6], 3, "the month in which it starts")
		for month = 7, 12 do
			check.that(with[month] ~= with[month - 1] and with[month] ~= with[month - 2], "they do not take turns")
		end
		check.equal(Pass.season(0), 1, "somebody who has never played in any month")
	end)

	-- Rules

	test("somebody new gets the welcome once", function()
		local profile = Profile.new()
		profile:Load(nil)
		check.equal(#Economy.settle(profile, NOW), #SHOP.Welcome)
		local sparks = profile:View().Sparks
		check.that(sparks > 0, "no sparks")
		-- Before the first life ends, and also after coming back.
		check.equal(#Economy.settle(profile, NOW), 0, "twice")
		check.equal(profile:View().Sparks, sparks)
	end)

	test("nothing is given while nobody knows what the player had", function()
		local profile = Profile.new()
		check.equal(#Economy.settle(profile, NOW), 0)
		local outcome = Economy.finishLife(profile, life({ Players = 500, Seconds = 60 }), NOW)
		check.that(outcome.Earned > 0, "experience")
		check.equal(#outcome.Won, 0, "prizes of the levels")
		-- Once it is known, they are given for the levels that really are new.
		profile:Load({ Experience = 0, Lives = 3, LevelPaid = 1 })
		check.that(#Economy.settle(profile, NOW) > 0, "the prizes are lost")
	end)

	test("a life gives experience, sparks and points, and nothing is lost by rounding", function()
		local profile, total, prizes = player(), 0, 0
		for _ = 1, 50 do
			local outcome = Economy.finishLife(profile, life({ Seconds = 3, BestMass = 30 }), NOW)
			total += outcome.Earned
			check.equal(outcome.Points, outcome.Earned, "points")
			for _, won in outcome.Won do
				prizes += won.Count
			end
		end
		local view = profile:View()
		check.equal(view.Experience, total)
		check.equal(view.Lives, 51)
		check.equal(view.Month.Points, total)
		check.equal(prizes, (Levels.of(total) - 1) * ECONOMY.LevelUp.Count, "for the levels")
		check.equal(view.Sparks, math.floor(total * ECONOMY.SparksPerExperience) + prizes)
	end)

	test("friends and the weekend give more", function()
		local profile = player()
		local wednesday, saturday = NOW, NOW + 3 * DAY
		check.equal(Economy.bonus(profile, wednesday), 0)
		check.near(Economy.bonus(profile, saturday), ECONOMY.Bonus.Weekend, 1e-9)
		profile:SetFriends(2)
		check.near(Economy.bonus(profile, wednesday), 2 * ECONOMY.Bonus.PerFriend, 1e-9)
		profile:SetFriends(20)
		local most = ECONOMY.Bonus.MaxFriends * ECONOMY.Bonus.PerFriend
		check.near(Economy.bonus(profile, saturday), most + ECONOMY.Bonus.Weekend, 1e-9)
		local plain = Levels.worth(life({ Players = 10 }), 0)
		check.equal(Levels.worth(life({ Players = 10 }), 0.5), math.floor(plain * 1.5))
	end)

	test("only the modes that count change the personal best", function()
		for index, mode in Config.Modes do
			local profile = player(0, { BestMass = 100 })
			local outcome = Economy.finishLife(profile, life({ BestMass = 900, Seconds = 10 }, index), NOW)
			check.equal(outcome.Record, mode.Ranked, mode.Id)
			check.equal(profile:View().BestMass, if mode.Ranked then 900 else 100, mode.Id)
		end
	end)

	test("a round that is won counts for its mode", function()
		for index, mode in Config.Modes do
			if mode.Round then
				local profile = player()
				local won = life({ Seconds = 60, Round = { Place = 1, Prize = 200 } }, index)
				local lost = life({ Seconds = 60, Round = { Place = 2, Prize = 0 } }, index)
				local first, second = Economy.finishLife(profile, won, NOW), Economy.finishLife(profile, lost, NOW)
				check.equal(first.Earned - second.Earned, 200, "prize")
				local view = profile:View()
				check.equal(view.Wins, if mode.Teams == 0 then 1 else 0)
				check.equal(view.TeamWins, if mode.Teams > 0 then 1 else 0)
			end
		end
	end)

	test("missions advance with each life, end once and start again the next day", function()
		local profile = player()
		local today = Missions.at("Day", Calendar.period("Day", NOW))
		local all = { Seconds = 1e5, Pellets = 1e5, Players = 1e4, BestMass = 1e4, KingSeconds = 1e4 }
		all.Round = { Place = 1, Prize = 0 }
		-- First a life that is not enough for anything.
		local small = Economy.finishLife(profile, life({ Seconds = 1, Pellets = 1 }), NOW)
		check.equal(#small.Missions, 0)
		local outcome = nil
		for _ = 1, 12 do
			outcome = Economy.finishLife(profile, life(all, 3), NOW)
			if #outcome.Missions > 0 then
				break
			end
		end
		check.that(#outcome.Missions >= 4, `{#outcome.Missions} missions with a perfect life`)
		local points, sparks = 0, 0
		for _, done in outcome.Missions do
			local mission = Missions.at(done.Period, Calendar.period(done.Period, NOW))[done.Index]
			points += mission.Points
			sparks += mission.Sparks
		end
		check.near(outcome.Points, Pass.points(outcome.Earned, NOW) + points, 1e-6, "points of the missions")
		check.near(outcome.Sparks, outcome.Earned * ECONOMY.SparksPerExperience + sparks, 1, "sparks of the missions")
		for _ = 1, 12 do
			Economy.finishLife(profile, life(all, 3), NOW)
		end
		local term = Choices.term(profile:View(), "Day", NOW)
		for index in today do
			check.equal(term.Done[tostring(index)], true, `mission {index}`)
		end
		check.equal(#Economy.finishLife(profile, life(all, 3), NOW).Missions, 0, "the same day")
		check.equal(next(Choices.term(profile:View(), "Day", NOW + DAY).Done), nil, "the next day")
		check.that(#Economy.finishLife(profile, life(all, 3), NOW + DAY).Missions > 0, "nothing the next day")
	end)

	test("the biggest mass of a mission is of a single life", function()
		local profile = player()
		for _ = 1, 5 do
			Economy.finishLife(profile, life({ BestMass = 200, Pellets = 10 }), NOW)
		end
		local counts = Choices.term(profile:View(), "Day", NOW).Counts
		check.equal(counts.BestMass, 200)
		check.equal(counts.Pellets, 50)
	end)

	test("each level is paid once, also the ones from before there were prizes", function()
		local profile = Profile.new()
		-- Somebody who comes from the first version of the game.
		profile:Load({ Experience = 1e5, Lives = 200, Skin = "Galaxy", Color = 5 })
		local level = Levels.of(1e5)
		local won = Economy.settle(profile, NOW)
		check.equal(won[1].Kind, "Sparks")
		check.equal(won[1].Count, (level - 1) * ECONOMY.LevelUp.Count, "sparks of the levels")
		check.equal(
			profile:View().Stock.SilverChest,
			math.floor(level / ECONOMY.BigLevelUp.Every),
			"chests of the levels"
		)
		check.equal(#Economy.settle(profile, NOW), 0, "twice")
		check.equal(profile:View().Look.Skin, "Galaxy")
		check.equal(profile:View().Look.Paint, Config.Paints[5].Id)
	end)

	test("a chest uses the ones that the player has before their sparks", function()
		local chest = SHOP.Chests[1]
		local profile, random = player(chest.Price, { Stock = { [chest.Id] = 1 } }), dice(8)
		check.equal(#Economy.openChest(profile, chest.Id, random), 1)
		check.equal(profile:View().Sparks >= chest.Price, true, "it has cost sparks")
		check.equal(profile:View().Stock[chest.Id], 0)
		check.equal(#Economy.openChest(profile, chest.Id, random), 1)
		check.that(profile:View().Sparks < chest.Price, "it has been free")
		local _, reason = Economy.openChest(profile, chest.Id, random)
		check.equal(reason, "Sparks")
		check.equal(select(2, Economy.openChest(profile, "Sparks", random)), "Unknown")
		check.equal(select(2, Economy.openChest(profile, "Ticket", random)), "Unknown")
	end)

	test("what is repeated turns into sparks", function()
		local profile = player(0, { Owned = { Stripes = true } })
		local won = Economy.give(profile, { { Kind = "Item", Count = 1, Item = "Stripes" } })
		check.equal(won[1].Refund, Config.Rarities[1].Refund)
		check.equal(profile:View().Sparks, Config.Rarities[1].Refund)
		-- Also when it comes twice at once.
		won = Economy.give(profile, {
			{ Kind = "Item", Count = 1, Item = "Checker" },
			{ Kind = "Item", Count = 1, Item = "Checker" },
		})
		check.equal(won[1].Refund, nil)
		check.equal(won[2].Refund, Config.Rarities[1].Refund)
	end)

	test("the gachapon takes tickets or sparks, but not a bit of each", function()
		local price, ten = SHOP.Gacha.Price, SHOP.Gacha.Ten
		local profile, random = player(ten, { Stock = { Ticket = 9 } }), dice(4)
		check.equal(#Economy.pull(profile, 10, NOW, random), 10)
		check.equal(profile:View().Stock.Ticket, 9, "tickets")
		check.that(profile:View().Sparks < price, "ten turns at the price of fewer")
		for _ = 1, 9 do
			check.equal(#Economy.pull(profile, 1, NOW, random), 1)
		end
		check.equal(profile:View().Stock.Ticket, 0)
		check.equal(profile:View().Luck[2] >= 0, true)
		local poor = player(price - 1)
		check.equal(select(2, Economy.pull(poor, 1, NOW, random)), "Sparks")
		check.equal(select(2, Economy.pull(poor, 3, NOW, random)), "Unknown")
		check.equal(poor:View().Sparks, price - 1)
	end)

	test("luck is remembered between visits", function()
		local profile, random = player(1e6), dice(11)
		for _ = 1, 7 do
			Economy.pull(profile, 1, NOW, random)
		end
		check.that(profile:View().Luck[2] > 0, "after seven turns it is as if there were none")
		local again = Profile.new()
		again:Load(Profile.merge(Profile.read(nil), profile:BeginSave()))
		for index in SHOP.Gacha.Guarantees do
			check.equal(again:View().Luck[index], profile:View().Luck[index])
		end
	end)

	test("an offer is bought once, at its price and only while it lasts", function()
		local offers = Offers.at(NOW)
		for _, period in Calendar.PERIODS do
			local number, offer = Calendar.period(period, NOW), offers[period][1]
			local profile = player(offer.Price - 1)
			check.equal(select(2, Economy.buyOffer(profile, period, number, 1, NOW)), "Sparks")
			profile = player(offer.Price)
			check.equal(select(2, Economy.buyOffer(profile, period, number, 99, NOW)), "Gone")
			check.equal(select(2, Economy.buyOffer(profile, period, number - 1, 1, NOW)), "Gone", "yesterday")
			check.equal(#Economy.buyOffer(profile, period, number, 1, NOW), #offer.Goods)
			check.equal(profile:View().Sparks, 0)
			check.equal(profile:View().Owned[offer.Goods[1].Item], true)
			profile:Change({ Sparks = 1e5 })
			check.equal(select(2, Economy.buyOffer(profile, period, number, 1, NOW)), "Gone", "twice")
			-- And nobody pays for what they already have.
			local owner = player(1e5, { Owned = { [offer.Goods[1].Item] = true } })
			check.equal(select(2, Economy.buyOffer(owner, period, number, 1, NOW)), "Owned")
			check.equal(owner:View().Sparks, 1e5)
		end
	end)

	test("only what comes in chests is sold on its own", function()
		local profile = player(1e6)
		for _, item in Items.All do
			local won, reason = Economy.buyItem(profile, item.Id)
			if item.Unlock.Kind == "Chest" then
				check.equal(won[1].Item, item.Id)
				check.equal(select(2, Economy.buyItem(profile, item.Id)), "Owned")
			else
				check.equal(reason, "Unknown", item.Id)
			end
		end
	end)

	test("the pass gives each thing once, and the premium track when it is bought", function()
		local month = Calendar.period("Month", NOW)
		local profile = player(PASS.Sparks, { Month = { Period = month, Points = PASS.Points * 6 } })
		check.equal(#Economy.claimPass(profile, NOW), 6, "free tiers")
		check.equal(select(2, Economy.claimPass(profile, NOW)), "Gone", "twice")
		profile:Change({ Sparks = PASS.Sparks })
		check.equal(#Economy.buyPass(profile, NOW), 0)
		check.equal(select(2, Economy.buyPass(profile, NOW)), "Owned")
		-- The premium of the tiers that were already completed: 1, 2, 4 and 6.
		check.equal(#Economy.claimPass(profile, NOW), 4, "premium tiers")
		check.equal(select(2, Economy.claimPass(profile, NOW)), "Gone")
	end)

	test("what was left to claim is given when the season ends", function()
		local month = Calendar.period("Month", NOW)
		local profile = player(0, { Month = { Period = month - 1, Points = PASS.Points * 5, Premium = true } })
		local won = Economy.settle(profile, NOW)
		check.equal(#won, 5 + 3)
		check.equal(#Economy.settle(profile, NOW), 0, "twice")
		check.equal(Choices.term(profile:View(), "Month", NOW).Points, 0)
		check.equal(Choices.term(profile:View(), "Month", NOW).Premium, false)
	end)

	test("a season that has just ended is given whatever is the first thing of the new one", function()
		local month = Calendar.period("Month", NOW)
		local first = PASS.Seasons[Pass.season(month - 1)].Premium[1]
		local actions: { [string]: (profile: any) -> { any } } = {
			life = function(profile)
				return Economy.finishLife(profile, life({ Seconds = 1 }), NOW).Won
			end,
			claim = function(profile)
				return (Economy.claimPass(profile, NOW))
			end,
			premium = function(profile)
				return (Economy.buyPass(profile, NOW))
			end,
		}
		for name, act in actions do
			local ended = { Period = month - 1, Points = PASS.Points, Premium = true }
			local profile = player(PASS.Sparks, { Month = ended })
			check.equal(#act(profile), 2, `given by {name}`)
			check.that(profile:View().Owned[first], `{first} is lost with {name}`)
			check.equal(#Economy.settle(profile, NOW), 0, "twice")
		end
	end)

	test("the premium track is not sold to whoever already has everything in it", function()
		local month = Calendar.period("Month", NOW)
		local season = Pass.season(month)
		local owned = {}
		for _, id in PASS.Seasons[season].Premium do
			owned[id] = true
		end
		local profile = player(PASS.Sparks, { Owned = owned })
		check.equal(select(2, Economy.buyPass(profile, NOW)), "Owned")
		check.equal(profile:View().Sparks, PASS.Sparks, "sparks")
		local last = PASS.Seasons[season].Premium[PASS.Tiers]
		owned[last] = nil
		profile = player(PASS.Sparks, { Owned = owned })
		check.equal(#Economy.buyPass(profile, NOW), 0)
		check.equal(profile:View().Month.Premium, true)
	end)

	test("nothing that can be paid with Robux ends up in sparks", function()
		local month, season = Calendar.period("Month", NOW), Pass.season(Calendar.period("Month", NOW))
		local owned = {}
		for _, item in Items.from("Pass", season) do
			owned[item.Id] = true
		end
		for _, item in Items.from("Pack") do
			owned[item.Id] = true
		end
		local term = { Period = month, Points = 1e9, Premium = true }
		for tier = 1, PASS.Tiers do
			term.Claimed = term.Claimed or {}
			term.Claimed[Pass.key("Free", tier)] = true
		end
		local profile = player(0, { Month = term, Owned = owned })
		check.equal(#Economy.claimPass(profile, NOW), 0, "everything was already theirs")
		for _, pack in SHOP.Packs do
			check.equal(#Economy.givePack(profile, pack), 0)
		end
		check.equal(profile:View().Sparks, 0)
		-- And there is nothing with luck, nor sparks, in what is sold for Robux.
		for index, pack in SHOP.Packs do
			for _, id in pack.Items do
				local item = Items.find(id)
				check.equal(item.Unlock.Kind, "Pack", id)
				check.equal(item.Unlock.Value, index, id)
			end
		end
	end)

	test("there is a gift each day, and missing one loses nothing", function()
		local profile = player()
		for step, gift in ECONOMY.Gifts do
			local now = NOW + step * 2 * DAY -- every other day
			local won = Economy.claimGift(profile, now)
			check.equal(won[1].Kind, gift.Kind, `gift {step}`)
			check.equal(won[1].Count, gift.Count)
			check.equal(select(2, Economy.claimGift(profile, now + 3600)), "Gone", "the same day")
		end
		local again = Economy.claimGift(profile, NOW + 100 * DAY)
		check.equal(again[1].Kind, ECONOMY.Gifts[1].Kind, "after the last one")
	end)

	test("a code works once, however it is written", function()
		local name, code = next(Codes)
		local profile = player()
		check.equal(#Economy.redeem(profile, ` {string.lower(name)} `, NOW), #code.Goods)
		check.equal(select(2, Economy.redeem(profile, name, NOW)), "Owned")
		check.equal(select(2, Economy.redeem(profile, "NOTHING", NOW)), "Unknown")
		check.equal(select(2, Economy.redeem(profile, "", NOW)), "Unknown")
		-- One that ends on a date.
		Codes.OLD = { Goods = code.Goods, Until = NOW }
		check.equal(select(2, Economy.redeem(profile, "OLD", NOW + 1)), "Unknown", "it was over")
		check.equal(#Economy.redeem(profile, "OLD", NOW), #code.Goods, "at the last moment")
		Codes.OLD = nil
	end)

	test("sparks never go below zero nor over the most", function()
		local profile = player(ECONOMY.MaxSparks - 10)
		Economy.give(profile, { { Kind = "Sparks", Count = 500 } })
		check.equal(profile:View().Sparks, ECONOMY.MaxSparks)
		-- Two servers that spend the same sparks: the player keeps both things, but the
		-- account does not become negative for them.
		local stored = { Lives = 1, LevelPaid = 1, Sparks = 100 }
		local first, second = Profile.new(), Profile.new()
		first:Load(stored)
		second:Load(stored)
		local chest = SHOP.Chests[1]
		Economy.openChest(first, chest.Id, dice(1))
		Economy.openChest(second, chest.Id, dice(2))
		local merged = Profile.merge(Profile.read(stored), first:BeginSave())
		merged = Profile.merge(Profile.read(merged), second:BeginSave())
		local last = Profile.new()
		last:Load(merged)
		check.that(last:View().Sparks >= 0, "negative sparks")
	end)
end
