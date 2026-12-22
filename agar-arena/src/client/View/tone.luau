--!strict
--[[
	tone
	Lighter and darker versions of a colour.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local DARK = require(ReplicatedStorage.Shared.Config).Theme.Arena.Void
local LIGHT = Color3.new(1, 1, 1)

-- `tone` goes from -1 (almost black) to 1 (white); 0 is the same colour.
return function(color: Color3, tone: number): Color3
	return if tone < 0 then color:Lerp(DARK, -tone) else color:Lerp(LIGHT, tone)
end
