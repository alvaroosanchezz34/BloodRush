--!strict
--[[
	Config.Rarities
	How special a cosmetic is, from the most common to the rarest. None of them gives any
	advantage. Prices are in sparks, which are only earned by playing.
]]

return {
	-- Price:  of an item of this rarity when it is sold on its own.
	-- Refund: sparks given back for one that the player already has.
	{ Id = "Common", Price = 200, Refund = 20 },
	{ Id = "Rare", Price = 500, Refund = 50 },
	{ Id = "Epic", Price = 1250, Refund = 125 },
	{ Id = "Legendary", Price = 3000, Refund = 300 },
	{ Id = "Mythic", Price = 6000, Refund = 600 },
}
