--!strict
--[[
	Config.Shop
	Chests, the gachapon, the offers and the packs. All the prices are in sparks, except for
	the packs.

	Chests and the gachapon always give something, and their chances are shown to everybody
	before opening them. Nothing is repeated while there is something new of its rarity.
]]

local Goods = require(script.Parent.Goods)

export type Chest = {
	Id: string, -- saved with the progress of the players: never change it
	Price: number,
	Odds: { number }, -- chance of each rarity (Config.Rarities); they add up to 1
}

export type Bundle = { Goods: { Goods.Good }, Price: number }

-- Either a cosmetic of one of those rarities (of the ones that come in chests), different
-- each time, or one of the bundles.
export type Slot = {
	Rarities: { number }?,
	Discount: number?,
	Bundles: { Bundle }?,
}

export type Pack = {
	Id: string,
	Product: number, -- Id of the developer product; while it is 0, nobody can see the pack
	Items: { string },
}

local sparks, tickets, chests = Goods.sparks, Goods.tickets, Goods.chests

local CHESTS: { Chest } = {
	{ Id = "BronzeChest", Price = 200, Odds = { 0.7, 0.24, 0.05, 0.01, 0 } },
	{ Id = "SilverChest", Price = 450, Odds = { 0.35, 0.45, 0.16, 0.035, 0.005 } },
	{ Id = "GoldChest", Price = 1000, Odds = { 0, 0.5, 0.38, 0.1, 0.02 } },
}

local OFFERS: { [string]: { Slot } } = {
	Day = {
		{ Rarities = { 1, 2 }, Discount = 0.3 },
		{ Rarities = { 2, 3 }, Discount = 0.25 },
		{ Rarities = { 3, 4 }, Discount = 0.2 },
		{
			Bundles = {
				{ Goods = { chests("BronzeChest", 3) }, Price = 450 },
				{ Goods = { tickets(3) }, Price = 840 },
				{ Goods = { chests("SilverChest", 1) }, Price = 340 },
				{ Goods = { chests("BronzeChest", 1), tickets(1) }, Price = 420 },
			},
		},
	},
	Week = {
		{ Rarities = { 4 }, Discount = 0.3 },
		{ Rarities = { 3 }, Discount = 0.35 },
		{
			Bundles = {
				{ Goods = { tickets(10) }, Price = 2650 },
				{ Goods = { chests("SilverChest", 5) }, Price = 1650 },
				{ Goods = { chests("GoldChest", 2) }, Price = 1500 },
			},
		},
	},
	Month = {
		{ Rarities = { 5 }, Discount = 0.35 },
		{
			Bundles = {
				{ Goods = { chests("GoldChest", 5) }, Price = 3500 },
				{ Goods = { tickets(20) }, Price = 4900 },
				{ Goods = { chests("GoldChest", 2), chests("SilverChest", 4), tickets(5) }, Price = 3700 },
			},
		},
	},
}

local PACKS: { Pack } = {
	{ Id = "NeonPack", Product = 0, Items = { "Neon", "Mohawk", "Laser", "Electric" } },
	{ Id = "FortunePack", Product = 0, Items = { "Fortune", "Laurel", "Coins", "Gold" } },
	{ Id = "NinjaPack", Product = 0, Items = { "Ninja", "Katanas", "Smoke", "Shadow" } },
}

return {
	Chests = CHESTS,

	Gacha = {
		Price = 350, -- or a ticket
		Ten = 3150, -- ten turns at once
		Odds = { 0, 0.72, 0.23, 0.042, 0.008 },
		-- At the latest on this turn, one of that rarity or better.
		Guarantees = { { Rarity = 3, Turns = 10 }, { Rarity = 4, Turns = 50 } },
		-- What comes in the gachapon says from which one it is (see Unlock). Every week one of
		-- them is featured: half of what comes out belongs to it.
		Collections = { "Zoo", "Snacks", "Monsters", "Machines" },
		FeaturedShare = 0.5,
	},

	Offers = OFFERS,
	Packs = PACKS,

	-- For whoever arrives for the first time.
	Welcome = { sparks(200), chests("BronzeChest", 1) },
}
