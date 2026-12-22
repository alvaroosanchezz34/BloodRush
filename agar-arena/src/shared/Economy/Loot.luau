--!strict
--[[
	Loot
	What comes out of the chests and of the gachapon, and with which chances: the same
	functions decide it in the server and show it to the players before they open anything.
]]

local Config = require(script.Parent.Parent.Config)
local Shop = require(script.Parent.Parent.Config.Shop)
local Items = require(script.Parent.Parent.Progress.Items)

local SHOP = Config.Shop
local GACHA = SHOP.Gacha

export type Prize = {
	Item: string,
	Rarity: number,
	Refund: number, -- sparks given instead, when the player already had it; 0 if it is new
}

-- Turns since the last time that each guarantee was fulfilled, by position.
export type Luck = { number }

type Owned = { [string]: boolean }

local Loot = {}

local chestItems, gachaItems = Items.from("Chest"), Items.from("Gacha")

local function chest(id: string): Shop.Chest?
	for _, data in SHOP.Chests do
		if data.Id == id then
			return data
		end
	end
	return nil
end

Loot.chest = chest

-- Chances of each rarity in the next turn of the gachapon. When a guarantee is about to be
-- fulfilled, the lower ones are left out.
function Loot.gachaOdds(luck: Luck): { number }
	local least = 1
	for index, guarantee in GACHA.Guarantees do
		if luck[index] + 1 >= guarantee.Turns then
			least = math.max(least, guarantee.Rarity)
		end
	end
	local total, odds = 0, {}
	for rarity, chance in GACHA.Odds do
		odds[rarity] = if rarity >= least then chance else 0
		total += odds[rarity]
	end
	for rarity in odds do
		odds[rarity] /= total
	end
	return odds
end

local function pickRarity(odds: { number }, random: () -> number): number
	local left, last = random(), 1
	for rarity, chance in odds do
		if chance > 0 then
			last = rarity
			left -= chance
			if left < 0 then
				return rarity
			end
		end
	end
	return last -- the odds add up to a little less than 1 because of rounding
end

local function keep(items: { Items.Item }, test: (item: Items.Item) -> boolean): { Items.Item }
	local kept: { Items.Item } = {}
	for _, item in items do
		if test(item) then
			table.insert(kept, item)
		end
	end
	return kept
end

local function draw(items: { Items.Item }, rarity: number, owned: Owned, random: () -> number, featured: number?): Prize
	local options = keep(items, function(item)
		return item.Rarity == rarity
	end)
	if featured then
		local special = keep(options, function(item)
			return item.Unlock.Value == featured
		end)
		if #special > 0 and random() < GACHA.FeaturedShare then
			options = special
		end
	end
	-- Nothing is repeated while there is something new.
	local function isNew(item: Items.Item): boolean
		return not owned[item.Id]
	end
	local new = keep(options, isNew)
	if #new == 0 then
		-- Everything in the featured collection is already owned: something from another.
		new = keep(items, function(item)
			return item.Rarity == rarity and isNew(item)
		end)
	end
	options = if #new > 0 then new else options
	local item = options[math.floor(random() * #options) + 1]
	return {
		Item = item.Id,
		Rarity = rarity,
		Refund = if owned[item.Id] then Config.Rarities[rarity].Refund else 0,
	}
end

-- Opens one chest. `owned` are the cosmetics that the player already has.
function Loot.open(id: string, owned: Owned, random: () -> number): Prize
	local data = chest(id) :: Shop.Chest
	return draw(chestItems, pickRarity(data.Odds, random), owned, random)
end

-- One turn of the gachapon. Returns the prize and how the luck is left.
function Loot.pull(owned: Owned, luck: Luck, featured: number, random: () -> number): (Prize, Luck)
	local rarity = pickRarity(Loot.gachaOdds(luck), random)
	local after: Luck = {}
	for index, guarantee in GACHA.Guarantees do
		after[index] = if rarity >= guarantee.Rarity then 0 else luck[index] + 1
	end
	return draw(gachaItems, rarity, owned, random, featured), after
end

-- The collection of the gachapon that is featured in a week (see Calendar).
function Loot.featured(week: number): number
	return week % #GACHA.Collections + 1
end

return Loot
