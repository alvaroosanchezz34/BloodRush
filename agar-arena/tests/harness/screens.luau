--[[
	screens
	The devices on which the interface is checked, and a walk through everything that there is
	in the menu.
]]

local roblox = require("@lune/roblox")

local Engine = require("./Engine")
local check = require("./check")
local play = require("./play")

local Vector2 = roblox.Vector2
local canvas, start = play.canvas, play.start
local BOTH = { "en-us", "es-es" }

local TIER = Engine.new():Sandbox():Require("Shared/Config").Pass.Points

-- A Saturday, with a friend in the server and everything that can be waiting for a player.
local WEEKEND = Engine.DATE + 3 * 86400
local PLAYER = {
	Version = 2,
	Experience = 21000,
	BestMass = 11999,
	Absorbed = 12345,
	KingSeconds = 45678,
	Lives = 2345,
	Wins = 123,
	TeamWins = 234,
	LevelPaid = 100,
	Sparks = 1234567,
	Stock = { Ticket = 128, BronzeChest = 45, SilverChest = 23, GoldChest = 17 },
	Owned = { Fox = true, Viking = true, Rainbow = true, Fireworks = true, Dragon = true },
	Look = { Skin = "Fox", Paint = "Violet", Hat = "Viking", Trail = "Rainbow", Burst = "Fireworks" },
	Month = { Period = 2027 * 12, Points = 14.9 * TIER, Premium = true, Claimed = { F1 = true, P1 = true } },
	Week = {
		Period = play.WEEK,
		Counts = { Pellets = 2345, KingSeconds = 123, Absorbed = 45 },
		Best = { 1234, 1000, 900, 800, 700, 600, 500, 400, 300, 200 },
		Claimed = { ["1"] = true, ["2"] = true, ["3"] = true },
	},
	Day = { Period = 20834, Counts = { Pellets = 5, Seconds = 333 }, Done = { ["1"] = true } },
}
-- Everything that is paid with Robux has a price.
local PRODUCTS = {
	{ "Shop", 'Id = "NeonPack", Product = 0', 'Id = "NeonPack", Product = 1399' },
	{ "Shop", 'Id = "FortunePack", Product = 0', 'Id = "FortunePack", Product = 2799' },
	{ "Shop", 'Id = "NinjaPack", Product = 0', 'Id = "NinjaPack", Product = 3499' },
	{ "Pass", "Product = 0", "Product = 4449" },
}

local screens = {}

screens.LOCALES = { "en-us", "es-es", "pt-br" }

screens.LIST = {
	{ Name = "small phone", Size = Vector2.new(568, 320), Touch = true, Locales = { "es-es", "pt-br" } },
	{ Name = "phone", Size = Vector2.new(667, 375), Touch = true, Locales = { "en-us" } },
	{
		Name = "phone with a notch",
		Size = Vector2.new(844, 390),
		Touch = true,
		Notch = Vector2.new(94, 21),
		Locales = BOTH,
	},
	{ Name = "tablet", Size = Vector2.new(1024, 768), Touch = true, Locales = { "es-es" } },
	{ Name = "small window", Size = Vector2.new(800, 600), Touch = false, Locales = { "en-us", "pt-br" } },
	{ Name = "laptop", Size = Vector2.new(1366, 768), Touch = false, Locales = { "es-es" } },
	{ Name = "desktop", Size = Vector2.new(1920, 1080), Touch = false, Locales = BOTH },
	{ Name = "ultrawide", Size = Vector2.new(3440, 1440), Touch = false, Locales = { "es-es" } },
	{ Name = "television", Size = Vector2.new(1920, 1080), Television = true, Gamepad = true, Locales = BOTH },
	{ Name = "phone with a gamepad", Size = Vector2.new(740, 360), Gamepad = true, Locales = { "es-es" } },
}

-- What to join a server with.
function screens.client(screen: any, locale: string): any
	return {
		Screen = screen.Size,
		Touch = screen.Touch,
		Gamepad = screen.Gamepad,
		Television = screen.Television,
		Notch = screen.Notch,
		Locale = locale,
		Name = "WWWWWWWWWWWWWWWWWWWW", -- the longest name that Roblox allows
	}
end

-- Opens every screen of the menu on a device. Calls `look` with each one.
function screens.visit(screen: any, locale: string, look: (client: any, name: string, root: any) -> ())
	local data = play.savedData(1, PLAYER)
	local records, thisWeek, lastWeek = {}, {}, {}
	for user = 11, 20 do
		records[tostring(user)] = 12000 - user
	end
	for user = 11, 110 do
		thisWeek[user] = 12345 - 100 * (user - 10)
		lastWeek[user] = 23456 - user
	end
	play.fill(data, "BestMass1", records)
	play.fillCup(data, 0, thisWeek)
	play.fillCup(data, -1, lastWeek)
	local engine, _, ana, beto, carla = start(
		{ Wild = true, Data = data, Date = WEEKEND, Friends = { "1 2" }, Changes = PRODUCTS },
		{ screens.client(screen, locale), { Name = "MMMMMMMMMMMMMMMMMMMM" }, { Name = "WWWWWWWWWWWWWWWWWWWA" } }
	)
	engine:Run(6)
	local root = canvas(ana)
	local function open(name: string, tabs: { string })
		local window = play.open(engine, ana, name)
		look(ana, name, root)
		for _, tab in tabs do
			ana:Click(window.Content[tab])
			engine:Run(0.3)
			look(ana, `{name}, {tab}`, root)
		end
		ana:Click(window.Close)
		engine:Run(0.6)
	end
	look(ana, "menu", root)
	open("Shop", {})
	open("Chests", { "GachaTab", "ChestsTab" })
	open("Pass", {})
	open("Missions", {})
	open("Collection", { "Paint", "Hat", "Trail", "Burst" })
	open("Cup", { "PrizesTab", "RecordsTab", "WeekTab" })
	-- The two other things that the card of the player can say.
	local cup = ana:Require("Client/Controllers/CupController").State
	cup.Counts = false
	open("Cup", {})
	cup.Counts = true
	ana:Require("Client/Controllers/ProfileController").Profile.Week.Best = { 9 }
	open("Cup", {})
	open("Settings", {})
	open("Help", {})

	-- With company: a friend in the group and an invitation of somebody else.
	open("Party", {})
	local function partyOf(client: any): any
		return client:Require("Client/Controllers/PartyController")
	end
	partyOf(ana):Invite(2)
	engine:Run(0.3)
	partyOf(beto):Answer(true)
	partyOf(carla):Invite(1)
	engine:Run(4) -- which includes telling that they are together
	check.that(root.Invitation.Visible, "there is no invitation")
	look(ana, "menu, with a group and an invitation", root)
	open("Party", {})
	partyOf(ana):Answer(false)

	-- What is received.
	local profile = ana:Require("Client/Controllers/ProfileController")
	for _, request in
		{ { "OpenChest", "GoldChest" }, { "Pull", 10 }, { "ClaimPass" }, { "ClaimGift" }, { "Redeem", "arena" } }
	do
		profile:Request(table.unpack(request))
		engine:Run(0.6)
		if root.Reward.Stage.Box.Visible then
			look(ana, `{request[1]}, closed`, root.Reward)
		end
		engine:Run(4)
		look(ana, request[1], root.Reward)
		play.dismiss(engine, ana)
	end
	profile:Request("Redeem", "arena")
	engine:Run(0.5)
	look(ana, "a refusal", root.Toast)
	engine:Run(3)
	play.quiet(engine)
end

return screens
