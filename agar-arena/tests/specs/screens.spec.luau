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

return function(test)
	-- What is on sale changes with the day, and what comes out of a chest is luck: here,
	-- everything is shown once.
	test("every name fits wherever it can be shown, in every language", function()
		for _, locale in screens.LOCALES do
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
					engine:Run(1 / 30)
				end
				for _, item in Items.All do
					check.that(item.Kind ~= kind or looked[item.Id], `{item.Id} is not in the collection`)
				end
			end
			collection.Window.Frame.Visible = false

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
				screens.visit(screen, locale, function(client: any, name: string, root: any)
					for _, problem in layout.problems(client, root) do
						table.insert(problems, `{name}, {locale}: {problem}`)
					end
				end)
			end
			check.equal(table.concat(problems, "\n"), "")
		end)
	end
end
