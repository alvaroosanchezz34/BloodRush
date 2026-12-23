--!strict
--[[
	language
	The texts of the game in the language of the player, or in English when there is no file
	for it.

	Roblox can also translate by itself what is on screen, for the players who want it, and it
	takes for granted that everything is in English. So it has to leave alone the texts of the
	other languages (ScreenController) and the names of the players, which are never
	translated: their labels have AutoLocalize = false.
]]

local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

type Texts = { [string]: string }

local texts: { [string]: Texts } = require(ReplicatedStorage.Shared.Config).Text :: any

-- `locale` is a language and a region, such as "es-mx".
local function textsFor(locale: string): Texts?
	return texts[string.sub(locale, 1, 2)]
end

-- The language that the player has chosen for the games goes first. That of the menus of
-- Roblox can be another one.
local chosen: Texts = textsFor((Players.LocalPlayer :: Player).LocaleId)
	or textsFor(LocalizationService.RobloxLocaleId)
	or texts.en

return {
	Texts = chosen,
	IsEnglish = chosen == texts.en,
}
