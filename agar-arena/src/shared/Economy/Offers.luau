--!strict
--[[
	Offers
	What is on offer each day, each week and each month. It depends only on the date, so
	nobody has to send it: the client shows it and the server checks it with this module.
]]

local Config = require(script.Parent.Parent.Config)
local Goods = require(script.Parent.Parent.Config.Goods)
local Shop = require(script.Parent.Parent.Config.Shop)
local Items = require(script.Parent.Parent.Progress.Items)
local Calendar = require(script.Parent.Calendar)
local Dice = require(script.Parent.Dice)
local Loot = require(script.Parent.Loot)

export type Offer = {
	Period: Calendar.Period,
	Slot: number,
	Goods: { Goods.Good },
	Price: number, -- sparks
	Full: number, -- what the same costs without the offer
}

local SHOP = Config.Shop
local ROUND = 5 -- prices are multiples of this

-- The longest ones first: what they have on offer is left out of the shorter ones.
local ORDER: { Calendar.Period } = { "Month", "Week", "Day" }
local SEED: { [string]: number } = { Day = 1, Week = 2, Month = 3 }

local pool = Items.from("Chest")

local Offers = {}

-- What something costs on its own, in sparks.
function Offers.worth(good: Goods.Good): number
	if good.Kind == "Sparks" then
		return good.Count
	elseif good.Kind == "Ticket" then
		return good.Count * SHOP.Gacha.Price
	elseif good.Item then
		local item = Items.find(good.Item)
		return if item then Config.Rarities[item.Rarity].Price else 0
	end
	local chest = Loot.chest(good.Kind)
	return if chest then good.Count * chest.Price else 0
end

local function itemOffer(
	rarities: { number },
	discount: number,
	turn: number,
	seed: number,
	taken: { [string]: boolean }
)
	local options: { Items.Item } = {}
	for _, item in pool do
		if table.find(rarities, item.Rarity) then
			table.insert(options, item)
		end
	end
	local position = Dice.take(#options, turn, seed)
	while taken[options[position].Id] do
		position = position % #options + 1
	end
	local item = options[position]
	taken[item.Id] = true
	local full = Config.Rarities[item.Rarity].Price
	return { Goods.item(item.Id) }, math.round(full * (1 - discount) / ROUND) * ROUND
end

-- Every offer that is available at a moment, by period.
function Offers.at(now: number): { [Calendar.Period]: { Offer } }
	local offers: { [Calendar.Period]: { Offer } } = {}
	local taken: { [string]: boolean } = {}
	for _, period in ORDER do
		local list: { Offer } = {}
		local turn = Calendar.period(period, now)
		for index, slot in SHOP.Offers[period] :: { Shop.Slot } do
			local seed = SEED[period] * 100 + index
			local goods: { Goods.Good }, price
			if slot.Rarities then
				goods, price = itemOffer(slot.Rarities, slot.Discount or 0, turn, seed, taken)
			else
				local bundles = slot.Bundles :: { Shop.Bundle }
				local bundle = bundles[Dice.take(#bundles, turn, seed)]
				goods, price = bundle.Goods, bundle.Price
			end
			local full = 0
			for _, good in goods do
				full += Offers.worth(good)
			end
			list[index] = { Period = period, Slot = index, Goods = goods, Price = price, Full = full }
		end
		offers[period] = list
	end
	return offers
end

return Offers
