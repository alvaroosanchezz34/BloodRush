--!strict
--[[
	Codes
	The codes that can be typed in the shop. They are only in the server: what is in the
	shared folders can be read by anybody. Always in capital letters; each player can use
	each one once.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Goods = require(ReplicatedStorage.Shared.Config.Goods)

export type Code = {
	Goods: { Goods.Good },
	Until: number?, -- when it stops working, in seconds since 1970; without it, never
}

local LIST: { [string]: Code } = {
	ARENA = { Goods = { Goods.sparks(150), Goods.chests("SilverChest", 1) } },
	GACHAPON = { Goods = { Goods.tickets(2) } },
}

return LIST
