--!strict
--[[
	Economy
	The rules about what players earn, open, buy and claim, over their Profile. There are no
	services here: whoever calls says what time it is and gives the random numbers.

	Everything that a player asks for can be refused: then nothing changes and the second
	value says why ("Sparks": there are not enough; "Gone": it is not on offer, or not any
	more; "Owned": it is already theirs; "Unknown": it does not exist).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Goods = require(Shared.Config.Goods)
local Shop = require(Shared.Config.Shop)
local Calendar = require(Shared.Economy.Calendar)
local Cup = require(Shared.Economy.Cup)
local Loot = require(Shared.Economy.Loot)
local Missions = require(Shared.Economy.Missions)
local Offers = require(Shared.Economy.Offers)
local Pass = require(Shared.Economy.Pass)
local Choices = require(Shared.Progress.Choices)
local Items = require(Shared.Progress.Items)
local Levels = require(Shared.Progress.Levels)

local Codes = require(script.Parent.Codes)
local Profile = require(script.Parent.Profile)

type Profile = Profile.Profile
type Random = () -> number

-- Something that a player has received, as the client shows it.
export type Won = {
	Kind: string,
	Count: number,
	Item: string?,
	Refund: number?, -- sparks given instead of an item that the player already had
}

-- What a life was worth.
export type Outcome = {
	Earned: number, -- experience
	Sparks: number,
	Points: number, -- for the pass
	Cup: number, -- points that it has added to the ones of this week
	Record: boolean, -- a new personal best
	Missions: { { Period: string, Index: number } }, -- finished with this life
	Won: { Won }, -- for the levels and the goals reached, and what was left of the last season
}

local ECONOMY = Config.Economy
local SHOP = Config.Shop
local PASS = Config.Pass

local Economy = {}

-- Gives some goods. An item that the player already has turns into sparks, unless it comes
-- from something that can be paid with Robux: those never give sparks.
local function give(profile: Profile, goods: { Goods.Good }, isPaid: boolean?): { Won }
	local owned = table.clone(profile:View().Owned)
	local changes: Profile.Data = { Sparks = 0, Stock = {}, Owned = {} }
	local won: { Won } = {}
	for _, good in goods do
		local prize: Won = { Kind = good.Kind, Count = good.Count, Item = good.Item }
		if good.Item then
			local item = Items.find(good.Item) :: Items.Item
			if not owned[good.Item] then
				owned[good.Item], changes.Owned[good.Item] = true, true
			elseif isPaid then
				continue
			else
				prize.Refund = Config.Rarities[item.Rarity].Refund
				changes.Sparks += prize.Refund :: number
			end
		elseif good.Kind == "Sparks" then
			changes.Sparks += good.Count
		else
			changes.Stock[good.Kind] = (changes.Stock[good.Kind] or 0) + good.Count
		end
		table.insert(won, prize)
	end
	local room = ECONOMY.MaxSparks - profile:View().Sparks
	changes.Sparks = math.min(changes.Sparks, room)
	profile:Change(changes)
	return won
end

Economy.give = give

local function pay(profile: Profile, price: number): boolean
	if profile:View().Sparks < price then
		return false
	end
	profile:Change({ Sparks = -price })
	return true
end

-- Uses something of the stock, if there is enough.
local function take(profile: Profile, kind: string, count: number): boolean
	if (profile:View().Stock[kind] or 0) < count then
		return false
	end
	profile:Change({ Stock = { [kind] = -count } })
	return true
end

-- Changes something of the current day, week or month.
local function mark(profile: Profile, period: Calendar.Period, now: number, changes: Profile.Data)
	changes.Period = Calendar.period(period, now)
	profile:Change({ [period] = changes })
end

-- Gives what is completed in the pass of a month and has not been claimed. Also returns
-- whether there was something.
local function claim(profile: Profile, term: Choices.Term): ({ Won }, boolean)
	local free: { Goods.Good }, premium: { Goods.Good }, names: Choices.Names = {}, {}, {}
	for _, reward in Pass.pending(term) do
		names[reward.Key] = true
		table.insert(if reward.Track == "Free" then free else premium, reward.Good)
	end
	if next(names) == nil then
		return {}, false
	end
	profile:Change({ Month = { Period = term.Period, Claimed = names } })
	local won = give(profile, free)
	table.move(give(profile, premium, true), 1, #premium, #won + 1, won)
	return won, true
end

-- What was completed in the pass of a month that has ended and nobody claimed. It has to be
-- given before anything of the new month is written: from then on only that one is remembered.
local function closeMonth(profile: Profile, now: number): { Won }
	local month = profile:View().Month
	return if month.Period < Calendar.period("Month", now) then (claim(profile, month)) else {}
end

local function append(won: { Won }, more: { Won })
	table.move(more, 1, #more, #won + 1, won)
end

-- The prizes of the levels that have been reached and not paid yet.
local function payLevels(profile: Profile): { Won }
	local level, paid = Levels.of(profile:View().Experience), profile:LevelPaid()
	if level <= paid or not profile.Known then
		return {}
	end
	local goods: { Goods.Good } = {}
	local sparks = 0
	for reached = math.max(paid, 1) + 1, level do
		sparks += ECONOMY.LevelUp.Count
		if reached % ECONOMY.BigLevelUp.Every == 0 then
			table.insert(goods, ECONOMY.BigLevelUp.Good)
		end
	end
	if sparks > 0 then
		table.insert(goods, 1, Goods.sparks(sparks))
	end
	profile:Change({ LevelPaid = level })
	return give(profile, goods)
end

-- Puts a profile up to date: call it when it has been read and from time to time. It
-- gives the welcome, what was left to claim in the pass of a month that has ended and the
-- prizes of the levels reached before there were any.
function Economy.settle(profile: Profile, now: number): { Won }
	local won: { Won } = {}
	if not profile.Known then
		return won
	elseif profile:IsNew() then
		won = give(profile, SHOP.Welcome)
	end
	append(won, closeMonth(profile, now))
	append(won, payLevels(profile))
	return won
end

-- How much more experience the player gets now: 0.5 is half again.
function Economy.bonus(profile: Profile, now: number): number
	local bonus = ECONOMY.Bonus
	return math.min(profile.Friends, bonus.MaxFriends) * bonus.PerFriend
		+ (if Calendar.isWeekend(now) then bonus.Weekend else 0)
end

-- What each statistic of a life adds to the missions.
local function countsOf(life: Levels.Life): { [string]: number }
	local round = life.Round
	return {
		Pellets = life.Pellets,
		Absorbed = life.Players + life.Wild,
		Seconds = math.round(life.Seconds),
		BestMass = math.round(life.BestMass),
		KingSeconds = life.KingSeconds,
		Rounds = if round then 1 else 0,
		Wins = if round and round.Place == 1 then 1 else 0,
	}
end

local function finishMissions(profile: Profile, now: number, outcome: Outcome)
	for _, period in Missions.PERIODS do
		local term = Choices.term(profile:View(), period, now)
		for index, mission in Missions.at(period, term.Period) do
			local key = tostring(index)
			if not term.Done[key] and (term.Counts[mission.Stat] or 0) >= mission.Goal then
				mark(profile, period, now, { Done = { [key] = true } })
				give(profile, { Goods.sparks(mission.Sparks) })
				outcome.Points += Pass.points(mission.Points, now)
				outcome.Sparks += mission.Sparks
				table.insert(outcome.Missions, { Period = period, Index = index })
			end
		end
	end
end

-- Adds the points of a life to the cup of this week, and gives what the goals that it
-- reaches are worth.
local function compete(profile: Profile, life: Levels.Life, now: number, outcome: Outcome)
	local before = Cup.points(Choices.term(profile:View(), "Week", now).Best)
	mark(profile, "Week", now, { Best = { Cup.worth(life) } })
	local week = Choices.term(profile:View(), "Week", now)
	local points = Cup.points(week.Best)
	outcome.Cup = points - before
	local reached: Choices.Names, goods: { Goods.Good } = {}, {}
	for index, goal in Config.Cup.Goals do
		local key = tostring(index)
		if points >= goal.Points and not week.Claimed[key] then
			reached[key] = true
			table.insert(goods, goal.Good)
		end
	end
	if #goods > 0 and profile.Known then
		mark(profile, "Week", now, { Claimed = reached })
		append(outcome.Won, give(profile, goods))
	end
end

-- Gives the prize of the cup of a week that has ended, only once. `place` is nil for whoever
-- was not in its list.
function Economy.payCup(profile: Profile, week: number, place: number?): { Won }
	if week <= profile:CupPaid() then
		return {}
	end
	profile:Change({ CupPaid = week })
	return if place then give(profile, Cup.prize(place)) else {}
end

-- Adds a finished life. `isPrivate` says that it was in a private server, where nothing
-- counts for the cup.
function Economy.finishLife(profile: Profile, life: Levels.Life, now: number, isPrivate: boolean?): Outcome
	local left = closeMonth(profile, now)
	local before = profile:View()
	local mode, counts = Config.Modes[life.Mode], countsOf(life)
	local earned = Levels.worth(life, Economy.bonus(profile, now))
	-- The fractions of a spark are not lost: they count together with the next life.
	local share = ECONOMY.SparksPerExperience
	local sparks = math.floor((before.Experience + earned) * share) - math.floor(before.Experience * share)
	local best = if mode.Ranked then counts.BestMass else 0
	local outcome: Outcome = {
		Earned = earned,
		Sparks = sparks,
		Points = Pass.points(earned, now),
		Cup = 0,
		Record = best > before.BestMass and before.BestMass > 0,
		Missions = {},
		Won = left,
	}
	profile:Change({
		Experience = earned,
		Lives = if life.Seconds > 0 then 1 else 0,
		Absorbed = counts.Absorbed,
		Pellets = counts.Pellets,
		Seconds = counts.Seconds,
		KingSeconds = counts.KingSeconds,
		Rounds = counts.Rounds,
		Wins = if mode.Teams == 0 then counts.Wins else 0,
		TeamWins = if mode.Teams > 0 then counts.Wins else 0,
		BestMass = best,
	})
	give(profile, { Goods.sparks(sparks) })
	for _, period in Missions.PERIODS do
		mark(profile, period, now, { Counts = counts })
	end
	finishMissions(profile, now, outcome)
	mark(profile, "Month", now, { Points = outcome.Points })
	append(outcome.Won, payLevels(profile))
	if not isPrivate then
		compete(profile, life, now, outcome)
	end
	return outcome
end

-- Opens a chest: one that the player already has or, if there is none, one that is paid.
function Economy.openChest(profile: Profile, id: string, random: Random): ({ Won }?, string?)
	local chest = Loot.chest(id)
	if chest == nil then
		return nil, "Unknown"
	elseif not take(profile, id, 1) and not pay(profile, chest.Price) then
		return nil, "Sparks"
	end
	local prize = Loot.open(id, profile:View().Owned, random)
	return give(profile, { Goods.item(prize.Item) }), nil
end

-- One turn of the gachapon or ten at once, with tickets if there are enough.
function Economy.pull(profile: Profile, turns: number, now: number, random: Random): ({ Won }?, string?)
	if turns ~= 1 and turns ~= 10 then
		return nil, "Unknown"
	end
	local price = if turns == 1 then SHOP.Gacha.Price else SHOP.Gacha.Ten
	if not take(profile, "Ticket", turns) and not pay(profile, price) then
		return nil, "Sparks"
	end
	local featured = Loot.featured(Calendar.period("Week", now))
	local won: { Won } = {}
	for turn = 1, turns do
		local view = profile:View()
		local prize, luck = Loot.pull(view.Owned, view.Luck, featured, random)
		local saved = {}
		for index, count in luck do
			saved[tostring(index)] = count
		end
		profile:Change({ Luck = saved })
		won[turn] = give(profile, { Goods.item(prize.Item) })[1]
	end
	return won, nil
end

-- `number` is the day, the week or the month in which the player saw the offer: it can
-- have changed meanwhile.
function Economy.buyOffer(
	profile: Profile,
	period: Calendar.Period,
	number: number,
	slot: number,
	now: number
): ({ Won }?, string?)
	local offer = Offers.at(now)[period][slot]
	local term = Choices.term(profile:View(), period, now)
	local key = tostring(slot)
	if offer == nil or term.Period ~= number or term.Bought[key] then
		return nil, "Gone"
	end
	for _, good in offer.Goods do
		if good.Item and profile:View().Owned[good.Item] then
			return nil, "Owned"
		end
	end
	if not pay(profile, offer.Price) then
		return nil, "Sparks"
	end
	mark(profile, period, now, { Bought = { [key] = true } })
	return give(profile, offer.Goods), nil
end

-- Buys one of the cosmetics that come in chests, without depending on luck.
function Economy.buyItem(profile: Profile, id: string): ({ Won }?, string?)
	local item = Items.find(id)
	if item == nil or item.Unlock.Kind ~= "Chest" then
		return nil, "Unknown"
	elseif profile:View().Owned[id] then
		return nil, "Owned"
	elseif not pay(profile, Config.Rarities[item.Rarity].Price) then
		return nil, "Sparks"
	end
	return give(profile, { Goods.item(id) }), nil
end

-- The premium track of this month, with sparks.
function Economy.buyPass(profile: Profile, now: number): ({ Won }?, string?)
	local view = profile:View()
	local term = Choices.term(view, "Month", now)
	if term.Premium or Pass.isComplete(Pass.season(term.Period), view.Owned) then
		return nil, "Owned"
	elseif not pay(profile, PASS.Sparks) then
		return nil, "Sparks"
	end
	return Economy.openPremium(profile, now), nil
end

-- Everything that is completed in the pass and has not been claimed.
function Economy.claimPass(profile: Profile, now: number): ({ Won }?, string?)
	local won = closeMonth(profile, now)
	local more, any = claim(profile, Choices.term(profile:View(), "Month", now))
	if not any and #won == 0 then
		return nil, "Gone"
	end
	append(won, more)
	return won, nil
end

function Economy.claimGift(profile: Profile, now: number): ({ Won }?, string?)
	local today, last = Calendar.period("Day", now), profile:View().Gift
	if last.Day >= today then
		return nil, "Gone"
	end
	local step = last.Step % #ECONOMY.Gifts + 1
	profile:Change({ Gift = { Day = today, Step = step } })
	return give(profile, { ECONOMY.Gifts[step] }), nil
end

function Economy.redeem(profile: Profile, text: string, now: number): ({ Won }?, string?)
	local name = string.upper((string.gsub(text, "%s", "")))
	local code = Codes[name]
	if code == nil or (code.Until and now > code.Until) then
		return nil, "Unknown"
	elseif profile:Has("Codes", name) then
		return nil, "Owned"
	end
	profile:Change({ Codes = { [name] = true } })
	return give(profile, code.Goods), nil
end

-- Opens the premium track of this month, which has been paid.
function Economy.openPremium(profile: Profile, now: number): { Won }
	local won = closeMonth(profile, now)
	mark(profile, "Month", now, { Premium = true })
	return won
end

function Economy.givePack(profile: Profile, pack: Shop.Pack): { Won }
	local goods: { Goods.Good } = {}
	for _, id in pack.Items do
		table.insert(goods, Goods.item(id))
	end
	return give(profile, goods, true)
end

-- What somebody has paid with Robux. `receipt` identifies the purchase: Roblox can tell
-- about the same one several times. Returns nil when nobody knows that product.
function Economy.deliver(profile: Profile, product: number, receipt: string, now: number): { Won }?
	if profile:Has("Receipts", receipt) then
		return {}
	elseif product == 0 then
		return nil
	elseif product == PASS.Product then
		profile:Change({ Receipts = { [receipt] = true } })
		return Economy.openPremium(profile, now)
	end
	for _, pack in SHOP.Packs do
		if pack.Product == product then
			profile:Change({ Receipts = { [receipt] = true } })
			return Economy.givePack(profile, pack)
		end
	end
	return nil
end

return Economy
