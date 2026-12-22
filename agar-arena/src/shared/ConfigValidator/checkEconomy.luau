--!strict
--[[
	checkEconomy
	The part of ConfigValidator about what is earned, opened, bought and claimed. Most of
	these mistakes would only be noticed by the players: odds that do not add up, an offer
	that costs more than the same without it or something that nobody can get.
]]

local checkNumber = require(script.Parent.checkNumber)

type Check = checkNumber.Check

-- What the server counts for the missions (Economy.finishLife).
local STATS = { "Pellets", "Absorbed", "Seconds", "BestMass", "KingSeconds", "Rounds", "Wins" }

-- Every cosmetic, by Id.
local function collect(config: any): { [string]: any }
	local items: { [string]: any } = {}
	for _, list in { config.Skins, config.Paints, config.Hats, config.Trails, config.Bursts } do
		for _, item in list do
			items[item.Id] = item
		end
	end
	return items
end

-- How many cosmetics of a rarity come from somewhere.
local function count(items: { [string]: any }, source: string, rarity: number): number
	local total = 0
	for _, item in items do
		if item.Unlock.Kind == source and item.Rarity == rarity then
			total += 1
		end
	end
	return total
end

local function chestOf(config: any, id: string): any
	for _, chest in config.Shop.Chests do
		if chest.Id == id then
			return chest
		end
	end
	return nil
end

local function checkGoods(config: any, items: { [string]: any }, name: string, goods: { any }, check: Check)
	for _, good in goods do
		local isKnown = good.Kind == "Sparks" or good.Kind == "Ticket" or chestOf(config, good.Kind) ~= nil
		check(isKnown or items[good.Item or ""] ~= nil, `{name} gives something that does not exist`)
		check(good.Count >= 0 and good.Count % 1 == 0, `{name} gives a wrong amount: {good.Count}`)
	end
end

local function checkOdds(items: { [string]: any }, name: string, source: string, odds: { number }, check: Check)
	local total = 0
	for rarity, chance in odds do
		total += chance
		check(chance >= 0, `the odds of {name} must not be negative`)
		check(chance == 0 or count(items, source, rarity) > 0, `{name} can give a rarity that has nothing: {rarity}`)
	end
	check(math.abs(total - 1) < 1e-6, `the odds of {name} add up to {total} instead of 1`)
end

local function checkGacha(config: any, items: { [string]: any }, check: Check)
	local gacha = config.Shop.Gacha
	checkNumber(check, "Shop.Gacha.Price", gacha.Price, 1, 1e6, true)
	checkNumber(check, "Shop.Gacha.Ten", gacha.Ten, 1, 10 * gacha.Price, true)
	checkNumber(check, "Shop.Gacha.FeaturedShare", gacha.FeaturedShare, 0, 1)
	check(#gacha.Odds == #config.Rarities, "Shop.Gacha.Odds needs one chance for each rarity")
	checkOdds(items, "the gachapon", "Gacha", gacha.Odds, check)
	check(#gacha.Collections >= 1, "Shop.Gacha.Collections must not be empty")
	for index, guarantee in gacha.Guarantees do
		local chance = 0
		for rarity = guarantee.Rarity, #config.Rarities do
			chance += gacha.Odds[rarity]
		end
		check(guarantee.Turns >= 1 and chance > 0, `Shop.Gacha.Guarantees[{index}] can never be fulfilled`)
	end
end

-- What some goods cost without any offer.
local function worthOf(config: any, goods: { any }): number
	local worth = 0
	for _, good in goods do
		local chest = chestOf(config, good.Kind)
		worth += good.Count * (if chest then chest.Price elseif good.Kind == "Ticket" then config.Shop.Gacha.Price else 0)
	end
	return worth
end

-- In this order (see Offers.at): what a slot has chosen is not available for the next ones.
local OFFER_PERIODS = { "Month", "Week", "Day" }

local function checkOffers(config: any, items: { [string]: any }, check: Check)
	local before: { { number } } = {} -- the rarities of the slots that have already chosen
	for _, period in OFFER_PERIODS do
		for index, slot in config.Shop.Offers[period] do
			local name = `Shop.Offers.{period}[{index}]`
			check((slot.Rarities == nil) ~= (slot.Bundles == nil), `{name} needs either Rarities or Bundles`)
			if slot.Rarities then
				local options = 0
				for _, rarity in slot.Rarities do
					options += count(items, "Chest", rarity)
				end
				for _, rarities in before do
					for _, rarity in rarities do
						if table.find(slot.Rarities, rarity) then
							options -= 1
							break
						end
					end
				end
				check(options > 0, `{name} could have nothing left to offer`)
				table.insert(before, slot.Rarities)
				checkNumber(check, `{name}.Discount`, slot.Discount, 0, 0.9)
			end
			for position, bundle in slot.Bundles or {} do
				checkGoods(config, items, `{name}.Bundles[{position}]`, bundle.Goods, check)
				check(
					bundle.Price > 0 and bundle.Price < worthOf(config, bundle.Goods),
					`{name}.Bundles[{position}] is not cheaper than buying the same without the offer`
				)
			end
		end
	end
end

local function checkShop(config: any, items: { [string]: any }, check: Check)
	local shop = config.Shop
	for _, chest in shop.Chests do
		checkNumber(check, `the Price of {chest.Id}`, chest.Price, 1, 1e6, true)
		check(#chest.Odds == #config.Rarities, `{chest.Id} needs one chance for each rarity`)
		checkOdds(items, chest.Id, "Chest", chest.Odds, check)
		check(#(config.Theme.Chests[chest.Id] or {}) == 2, `Theme.Chests.{chest.Id} needs two colours`)
	end
	checkGacha(config, items, check)
	checkOffers(config, items, check)
	checkGoods(config, items, "Shop.Welcome", shop.Welcome, check)
	for index, pack in shop.Packs do
		check(#pack.Items > 0, `the pack {pack.Id} is empty`)
		checkNumber(check, `the Product of {pack.Id}`, pack.Product, 0, 2 ^ 53, true)
		for _, id in pack.Items do
			local item = items[id]
			check(
				item ~= nil and item.Unlock.Kind == "Pack" and item.Unlock.Value == index,
				`the pack {pack.Id} has something that does not belong to it: {id}`
			)
		end
	end
end

local function checkPass(config: any, items: { [string]: any }, check: Check)
	local pass = config.Pass
	checkNumber(check, "Pass.Tiers", pass.Tiers, 1, 100, true)
	checkNumber(check, "Pass.Points", pass.Points, 1, 1e6, true)
	checkNumber(check, "Pass.FinalDays", pass.FinalDays, 0, 28)
	checkNumber(check, "Pass.FinalBoost", pass.FinalBoost, 1, 10, true)
	checkNumber(check, "Pass.Sparks", pass.Sparks, 1, config.Economy.MaxSparks, true)
	checkNumber(check, "Pass.Product", pass.Product, 0, 2 ^ 53, true)
	check(#pass.Free == pass.Tiers, "Pass.Free needs something for each one of Pass.Tiers")
	checkGoods(config, items, "Pass.Free", pass.Free, check)
	check(pass.Seasons[1].Since == nil, "the first season of the pass has to be there from the start")
	for index, season in pass.Seasons do
		local month = tonumber(string.match(season.Since or "2027-01", "^%d%d%d%d%-(%d%d)$"))
		check(
			month ~= nil and month >= 1 and month <= 12,
			`Since of the season {season.Id} is not a month like 2027-09`
		)
		check(#(config.Theme.Seasons[season.Id] or {}) == 2, `Theme.Seasons.{season.Id} needs two colours`)
		for _, track in { "Free", "Premium" } do
			for tier, id in season[track] do
				local item = items[id]
				checkNumber(check, `the tier of {id}`, tier, 1, pass.Tiers, true)
				check(
					item ~= nil and item.Unlock.Kind == "Pass" and item.Unlock.Value == index,
					`the season {season.Id} has something that does not belong to it: {id}`
				)
			end
		end
		for tier, good in pass.Free do
			check(good.Count > 0 or season.Free[tier] ~= nil, `the tier {tier} of {season.Id} gives nothing`)
		end
	end
end

-- That what says that it comes from a season or from a pack is really there.
local function checkSources(config: any, items: { [string]: any }, check: Check)
	local given: { [string]: boolean } = {}
	for _, season in config.Pass.Seasons do
		for _, track in { season.Free, season.Premium } do
			for _, id in track do
				check(not given[id], `{id} is given twice in the pass`)
				given[id] = true
			end
		end
	end
	for _, pack in config.Shop.Packs do
		for _, id in pack.Items do
			given[id] = true
		end
	end
	for id, item in items do
		local source = item.Unlock.Kind
		check(
			given[id] or (source ~= "Pass" and source ~= "Pack"),
			`nobody can get {id}: its {source} does not have it`
		)
	end
end

local function checkMissions(config: any, check: Check)
	for period, group in config.Missions do
		checkNumber(check, `Missions.{period}.Count`, group.Count, 1, #group.Kinds, true)
		checkNumber(check, `Missions.{period}.Points`, group.Points, 0, 1e6, true)
		checkNumber(check, `Missions.{period}.Sparks`, group.Sparks, 0, 1e6, true)
		for _, kind in group.Kinds do
			check(
				table.find(STATS, kind.Stat) ~= nil,
				`Missions.{period} asks for something that is not counted: {kind.Stat}`
			)
			check(
				#kind.Goals > 0 and math.min(table.unpack(kind.Goals)) > 0,
				`Missions.{period} has a goal that is not above 0`
			)
		end
	end
end

return function(config: any, check: Check)
	local economy, items = config.Economy, collect(config)
	check(#config.Theme.Rarities == #config.Rarities, "Theme.Rarities needs one colour for each rarity")
	for _, rarity in config.Rarities do
		check(rarity.Price > 0, `Rarities.{rarity.Id}.Price must be above 0`)
		-- Otherwise, buying the same again and again would give sparks.
		check(
			rarity.Refund >= 0 and rarity.Refund < rarity.Price,
			`Rarities.{rarity.Id}.Refund must be below its Price`
		)
	end
	checkNumber(check, "Economy.SparksPerExperience", economy.SparksPerExperience, 0, 100)
	checkNumber(check, "Economy.MaxSparks", economy.MaxSparks, 1, 1e9, true)
	checkNumber(check, "Economy.BigLevelUp.Every", economy.BigLevelUp.Every, 1, 1000, true)
	checkNumber(check, "Economy.Bonus.PerFriend", economy.Bonus.PerFriend, 0, 1)
	checkNumber(check, "Economy.Bonus.MaxFriends", economy.Bonus.MaxFriends, 0, 100, true)
	checkNumber(check, "Economy.Bonus.Weekend", economy.Bonus.Weekend, 0, 5)
	check(
		economy.LevelUp.Kind == "Sparks",
		"Economy.LevelUp must be sparks: they are added up when several levels are reached"
	)
	checkGoods(config, items, "Economy.BigLevelUp", { economy.BigLevelUp.Good }, check)
	check(#economy.Gifts > 0, "Economy.Gifts must not be empty")
	checkGoods(config, items, "Economy.Gifts", economy.Gifts, check)
	checkShop(config, items, check)
	checkPass(config, items, check)
	checkSources(config, items, check)
	checkMissions(config, check)
end
