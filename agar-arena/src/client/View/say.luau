--!strict
--[[
	say
	Every text of the interface, in the language of the player:

		say("NewKing", { name = "Ada" }) -- "Ada wears the crown"
]]

local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local texts: { [string]: { [string]: string } } = require(ReplicatedStorage.Shared.Config).Text :: any

-- `locale` is a language and a region, such as "es-mx".
local function textsFor(locale: string): { [string]: string }?
	return texts[string.sub(locale, 1, 2)]
end

-- The language that the player has chosen for the games goes first. That of the menus of
-- Roblox can be another one.
local strings = textsFor((Players.LocalPlayer :: Player).LocaleId)
	or textsFor(LocalizationService.RobloxLocaleId)
	or texts.en

return function(key: string, values: { [string]: any }?): string
	local text = strings[key] or key
	return if values then (string.gsub(text, "{(%w+)}", values)) else text
end
