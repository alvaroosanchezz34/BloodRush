--!strict
--[[
	Config.Pass
	The pass: one season each month (UTC). Playing gives points, and every few of them a tier
	is completed. The free track gives sparks, chests and tickets; the premium one, only
	cosmetics that are known from the start.

	A season comes back when all the others have had their month. A new one goes at the end
	of the list and, once the game has players, with the month in which it starts, which has
	to be one that has not begun: the season of a month must never change in the middle.
]]

local Goods = require(script.Parent.Goods)

export type Season = {
	Id: string, -- of its texts and its colours (Theme.Seasons)
	Since: string?, -- the first month in which it can be, like "2027-09"
	Free: { [number]: string }, -- cosmetics of the free track, by tier
	Premium: { [number]: string },
}

local sparks, tickets, chests = Goods.sparks, Goods.tickets, Goods.chests

local SEASONS: { Season } = {
	{
		Id = "Abyss",
		Free = { [5] = "Lagoon", [15] = "Anchor" },
		Premium = {
			[1] = "Shoal",
			[2] = "Snorkel",
			[4] = "Geyser",
			[6] = "Jellyfish",
			[8] = "Trench",
			[10] = "Coralline",
			[12] = "Foam",
			[14] = "FeedingFrenzy",
			[15] = "Pearl",
			[17] = "Shark",
			[19] = "Submarine",
			[20] = "Angler",
		},
	},
	{
		Id = "Cosmos",
		Free = { [5] = "Nebula", [15] = "Constellation" },
		Premium = {
			[1] = "Stardust",
			[2] = "Antennae",
			[4] = "Meteors",
			[6] = "Astronaut",
			[8] = "Stellar",
			[10] = "Saturn",
			[12] = "Hyperspace",
			[14] = "Void",
			[15] = "Comet",
			[17] = "Eclipse",
			[19] = "Rocket",
			[20] = "BlackHole",
		},
	},
	{
		Id = "Candy",
		Free = { [5] = "Bubblegum", [15] = "Mint" },
		Premium = {
			[1] = "Sprinkles",
			[2] = "Cherries",
			[4] = "Pinata",
			[6] = "Lollipop",
			[8] = "Caramel",
			[10] = "Cupcake",
			[12] = "Candies",
			[14] = "SugarRush",
			[15] = "Cotton",
			[17] = "Gingerbread",
			[19] = "IceCream",
			[20] = "Cake",
		},
	},
}

return {
	Tiers = 20,
	Points = 1800, -- for each tier; every point of experience gives one
	FinalDays = 7, -- at the end of the season
	FinalBoost = 2, -- points during those days, compared with the others

	Product = 0, -- Id of the developer product; while it is 0 it only costs sparks
	Sparks = 6000, -- that the premium track costs without Robux

	-- The free track is the same in every season, except for the tiers with a cosmetic.
	Free = {
		sparks(100),
		chests("BronzeChest", 1),
		tickets(1),
		sparks(120),
		sparks(0), -- cosmetic
		chests("BronzeChest", 1),
		sparks(150),
		tickets(1),
		chests("SilverChest", 1),
		sparks(200),
		chests("BronzeChest", 2),
		tickets(1),
		sparks(200),
		chests("SilverChest", 1),
		sparks(0), -- cosmetic
		tickets(2),
		sparks(250),
		chests("SilverChest", 1),
		tickets(2),
		chests("GoldChest", 1),
	},
	Seasons = SEASONS,
}
