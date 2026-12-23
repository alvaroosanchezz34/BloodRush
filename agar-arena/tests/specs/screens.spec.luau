--[[
	The layout of the interface: everything has to fit on any device and in every language.
	What there is while playing is in hud.spec.
]]

local roblox = require("@lune/roblox")

local Engine = require("../harness/Engine")
local check = require("../harness/check")
local layout = require("../harness/layout")
local play = require("../harness/play")
local screens = require("../harness/screens")

local Vector2 = roblox.Vector2
local canvas, checkQuiet, start = play.canvas, play.quiet, play.start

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

return function(test)
	-- Opens every screen of the menu on a device. Calls `look` with each one.
	local function visit(screen: any, locale: string, look: (client: any, name: string, root: any) -> ())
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
		checkQuiet(engine)
	end

	-- What is on sale changes with the day, and what comes out of a chest is luck: here,
	-- everything is shown once.
	test("every name fits wherever it can be shown, in every language", function()
		for _, locale in { "en-us", "es-es" } do
			local engine, _, ana = start({}, { screens.client(screens.LIST[1], locale) })
			play.dismiss(engine, ana)
			local root = canvas(ana)
			root.Menu.Visible = false
			local Items = ana:Require("Shared/Progress/Items")
			local profile = ana:Require("Client/Controllers/ProfileController").Profile
			local size = ana:Require("Client/Controllers/ScreenController").Size
			local problems = {}
			local function look(where: string, frame: any)
				for _, problem in layout.problems(ana, frame) do
					table.insert(problems, `{where}, {locale}: {problem}`)
				end
			end

			local nothing = function() end
			local shop = ana:Require("Client/View/ShopWindow")
				.new(root, { BuyOffer = nothing, BuyPack = nothing, Redeem = nothing })
			shop.Window.Fit(size)
			shop.Window.Frame.Visible = true
			for day = 0, 60 do
				shop.Show({
					Profile = profile,
					Now = Engine.DATE + day * 86400,
					Paint = 1,
					Packs = { "1", "1", "1" },
				})
				look(`offers after {day} days`, shop.Window.Frame)
			end
			shop.Window.Frame:Destroy()

			local collection = ana:Require("Client/View/CollectionWindow")
				.new(root, { Wear = nothing, Buy = nothing, LookAt = nothing })
			collection.Fit(size)
			collection.Window.Open()
			engine:Run(0.5)
			collection.Show({ Profile = profile, Fresh = {}, Paint = 1 })
			local content = collection.Window.Content
			for _, kind in Items.KINDS do
				ana:Click(content[kind])
				local grid = content.Grid
				local looked, before, y = {}, -1, 0
				while y > before do
					for _, tile in grid:GetChildren() do
						if tile:IsA("TextButton") and tile.Visible and not looked[tile.Name] then
							looked[tile.Name] = true
							ana:Click(tile) -- which shows it on the left too
							look(`{tile.Name} in the collection`, collection.Window.Frame)
						end
					end
					before, y = y, ana:Scroll(grid, y + 200)
				end
				for _, item in Items.All do
					check.that(item.Kind ~= kind or looked[item.Id], `{item.Id} is not in the collection`)
				end
			end
			collection.Window.Frame:Destroy()

			local reward = ana:Require("Client/View/RewardView").new(root, {
				Opened = function() end,
				Revealed = function() end,
			})
			reward.Fit(size)
			local function receive(ids: { string }, count: number)
				local prizes = {}
				for index, id in ids do
					local good = ana:Require("Shared/Config/Goods").item(id)
					prizes[index] = { Good = good, Refund = if index % 2 == 0 then 600 else 0 }
				end
				reward.Show({ Title = "", Text = "", Prizes = prizes, Paint = 1, CanWear = count == 1 })
				reward.Finish()
				engine:Run(0.4)
				look(`{table.concat(ids, " ")} received`, reward.Frame)
			end
			for _, count in { 1, 4, 10, 21 } do
				local ids = {}
				for _, item in Items.All do
					table.insert(ids, item.Id)
					if #ids == count then
						receive(ids, count)
						table.clear(ids)
					end
				end
			end
			check.equal(table.concat(problems, "\n"), "")
			checkQuiet(engine)
		end
	end)

	for _, screen in screens.LIST do
		test(`everything in the menu fits on a {screen.Name}`, function()
			local problems = {}
			for _, locale in screen.Locales do
				visit(screen, locale, function(client: any, name: string, root: any)
					for _, problem in layout.problems(client, root) do
						table.insert(problems, `{name}, {locale}: {problem}`)
					end
				end)
			end
			check.equal(table.concat(problems, "\n"), "")
		end)
	end
end
