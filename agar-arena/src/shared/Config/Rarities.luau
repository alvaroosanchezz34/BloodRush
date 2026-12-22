--!strict
--[[
	Config.Rarities
	How special a cosmetic is, from the most common to the rarest. None of them gives any
	advantage. Prices are in sparks, which are only earned by playing.
]]

return {
	-- Price:  of an item of this rarity when it is sold on its own.
	-- Refund: sparks given back for one that the player already has.
	{ Id = "Common", Price = 150, Refund = 15 },
	{ Id = "Rare", Price = 400, Refund = 35 },
	{ Id = "Epic", Price = 1000, Refund = 90 },
	{ Id = "Legendary", Price = 2500, Refund = 250 },
	{ Id = "Mythic", Price = 5000, Refund = 600 },
}
