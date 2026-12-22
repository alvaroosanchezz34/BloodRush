--[[
	screens
	The devices on which the interface is checked.
]]

local roblox = require("@lune/roblox")

local Vector2 = roblox.Vector2
local BOTH = { "en-us", "es-es" }

local screens = {}

screens.LIST = {
	{ Name = "small phone", Size = Vector2.new(568, 320), Touch = true, Locales = { "es-es" } },
	{ Name = "phone", Size = Vector2.new(667, 375), Touch = true, Locales = { "en-us" } },
	{
		Name = "phone with a notch",
		Size = Vector2.new(844, 390),
		Touch = true,
		Notch = Vector2.new(94, 21),
		Locales = BOTH,
	},
	{ Name = "tablet", Size = Vector2.new(1024, 768), Touch = true, Locales = { "es-es" } },
	{ Name = "small window", Size = Vector2.new(800, 600), Touch = false, Locales = { "en-us" } },
	{ Name = "laptop", Size = Vector2.new(1366, 768), Touch = false, Locales = { "es-es" } },
	{ Name = "desktop", Size = Vector2.new(1920, 1080), Touch = false, Locales = BOTH },
	{ Name = "ultrawide", Size = Vector2.new(3440, 1440), Touch = false, Locales = { "es-es" } },
}

-- What to join a server with.
function screens.client(screen: any, locale: string): any
	return {
		Screen = screen.Size,
		Touch = screen.Touch,
		Notch = screen.Notch,
		Locale = locale,
		Name = "WWWWWWWWWWWWWWWWWWWW", -- the longest name that Roblox allows
	}
end

return screens
