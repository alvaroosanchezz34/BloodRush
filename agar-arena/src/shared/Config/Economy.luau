--!strict
--[[
	Config.Economy
	What playing gives. Sparks buy chests, turns of the gachapon and offers, and everything
	that they buy is cosmetic. They cannot be bought with Robux, neither directly nor inside
	of anything else: keep it that way, or the chests and the gachapon would become paid
	random items and would need to follow the rules that Roblox has for them.
]]

local Goods = require(script.Parent.Goods)

return {
	SparksPerExperience = 0.15,
	MaxSparks = 1e7,

	-- For each level reached, and another prize every few of them.
	LevelUp = Goods.sparks(40),
	BigLevelUp = { Every = 5, Good = Goods.chests("SilverChest", 1) },

	-- More experience, and therefore more sparks and more points for the pass.
	Bonus = {
		PerFriend = 0.1, -- for each friend in the same server
		MaxFriends = 3,
		Weekend = 0.5, -- Saturday and Sunday (UTC)
	},

	-- One each day (UTC). Missing a day loses nothing: it goes on where it was, and after
	-- the last one it starts again.
	Gifts = {
		Goods.sparks(50),
		Goods.chests("BronzeChest", 1),
		Goods.sparks(80),
		Goods.tickets(1),
		Goods.sparks(120),
		Goods.chests("SilverChest", 1),
		Goods.tickets(2),
	},
}
