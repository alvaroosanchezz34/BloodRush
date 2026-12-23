--!strict
--[[
	Config.Cup
	The weekly cup. The lives of a player give points, the best ones of the week add up, and
	everybody sees the list of the best players of all the servers. Weeks begin on Monday
	(UTC). What happens in a private server does not count.

	Economy/Cup has the rules.
]]

local Goods = require(script.Parent.Goods)

-- For those who are in the list when the week ends. The cosmetics of the cup are given
-- too: each one says in its Unlock which is the last place that gets it.
export type Prize = {
	Place: number, -- the last one that wins this
	Goods: { Goods.Good },
}

-- For anybody who gets to those points, in that moment.
export type Goal = { Points: number, Good: Goods.Good }

local sparks, chests = Goods.sparks, Goods.chests

local PRIZES: { Prize } = {
	{ Place = 1, Goods = { sparks(3000), chests("GoldChest", 3) } },
	{ Place = 3, Goods = { sparks(2000), chests("GoldChest", 2) } },
	{ Place = 10, Goods = { sparks(1200), chests("GoldChest", 1) } },
	{ Place = 25, Goods = { sparks(800), chests("SilverChest", 2) } },
	{ Place = 50, Goods = { sparks(500), chests("SilverChest", 1) } },
	{ Place = 100, Goods = { sparks(300), chests("BronzeChest", 1) } },
}

local GOALS: { Goal } = {
	{ Points = 1000, Good = chests("BronzeChest", 1) },
	{ Points = 2500, Good = chests("SilverChest", 1) },
	{ Points = 5000, Good = chests("GoldChest", 1) },
}

return {
	-- Lives that count each week. With all of them, the cup would be for whoever has more
	-- time; with one, for whoever is lucky once.
	Lives = 10,
	-- Up to here a life gives a point for each one of experience. Over it, less and less: a
	-- life of an hour must not be worth more than everything else.
	Full = 800,

	Places = 100, -- of the list
	MinPoints = 100, -- to be in it
	Prizes = PRIZES,
	Goals = GOALS,

	StoreName = "Cup1", -- of the lists, with the number of each one after it
	-- The list of a week is used again after this many. Until then, whoever comes back can
	-- still collect a prize.
	Lists = 5,
	RefreshSeconds = 120, -- between two looks at the list
	SubmitSeconds = 60, -- between two marks of the same player
	SettleSeconds = 600, -- after the end of the week, for the last marks to arrive
}
