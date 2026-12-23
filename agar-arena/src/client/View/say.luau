--!strict
--[[
	say
	Every text of the interface, in the language of the player:

		say("NewKing", { name = "Ada" }) -- "Ada wears the crown"
]]

local language = require(script.Parent.language)

return function(key: string, values: { [string]: any }?): string
	local text = language.Texts[key] or key
	return if values then (string.gsub(text, "{(%w+)}", values)) else text
end
