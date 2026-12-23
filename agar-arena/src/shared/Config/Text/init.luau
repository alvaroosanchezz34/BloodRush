--!strict
--[[
	Config.Text
	Every string shown to players, by language: a file for each one. The client picks that
	of the player (see View/say) and falls back to English. Words between braces are
	replaced with a value when the text is shown. The names of the cosmetics are in
	Config.Names.

	Some keys end with a name from elsewhere in the configuration: ModeClassic,
	RarityEpic, UnlockLevel... ConfigValidator checks that none is missing.

	A new language needs a file here, with every text of `en`, and a column in
	Config.Names.
]]

local Names = require(script.Parent.Names)

local LIST: { [string]: { [string]: string } } = {
	en = require(script.en) :: any,
	es = require(script.es) :: any,
	pt = require(script.pt) :: any,
}

for id, names in Names.List do
	for index, language in Names.Languages do
		LIST[language]["Item" .. id] = names[index]
	end
end

return LIST
