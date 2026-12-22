--!strict
--[[
	Config.Goods
	What can be given to a player: sparks, chests, tickets for the gachapon and cosmetics.
	The rest of the configuration is written with these functions.
]]

export type Good = {
	-- "Sparks", "Ticket", "Item" or the Id of a chest (Config.Shop.Chests)
	Kind: string,
	Count: number,
	Item: string?, -- Id of the cosmetic
}

local Goods = {}

function Goods.sparks(count: number): Good
	return { Kind = "Sparks", Count = count }
end

function Goods.tickets(count: number): Good
	return { Kind = "Ticket", Count = count }
end

function Goods.chests(id: string, count: number): Good
	return { Kind = id, Count = count }
end

function Goods.item(id: string): Good
	return { Kind = "Item", Count = 1, Item = id }
end

return Goods
