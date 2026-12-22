--!strict
--[[
	howToGet
	Where a cosmetic comes from, as the player reads it: "Reach level 10", "Gachapon: Zoo".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Items = require(Shared.Progress.Items)

local Ui = require(script.Parent.Ui)
local say = require(script.Parent.say)

return function(item: Items.Item): string
	local kind, value = item.Unlock.Kind, item.Unlock.Value
	local name = ""
	if kind == "Level" and value <= 1 then
		return say("UnlockNothing")
	elseif kind == "Gacha" then
		name = say("Collection" .. Config.Shop.Gacha.Collections[value])
	elseif kind == "Pass" then
		name = say("Season" .. Config.Pass.Seasons[value].Id)
	elseif kind == "Pack" then
		name = say(Config.Shop.Packs[value].Id)
	end
	local amount = if kind == "KingSeconds" then math.ceil(value / 60) else value
	return say("Unlock" .. kind, { value = Ui.number(amount), name = name })
end
