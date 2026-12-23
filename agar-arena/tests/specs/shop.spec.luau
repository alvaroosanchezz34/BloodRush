--[[
	What players get outside the arena, with the whole game running: chests, gachapon, offers,
	pass, gifts, codes and purchases. The rules of each one are in economy.spec.
]]

local Engine = require("../harness/Engine")
local check = require("../harness/check")
local play = require("../harness/play")

local canvas, checkQuiet, start = play.canvas, play.quiet, play.start

local DAY = 86400
-- Somebody who has been here before, and gets nothing when they arrive.
local KNOWN = { Version = 2, Lives = 1, LevelPaid = 1 }

return function(test)
	-- The prices are read from the configuration, so that changing them breaks nothing here.
	local Config = Engine.new():Sandbox():Require("Shared/Config")
	local PRICES = {}
	for _, chest in Config.Shop.Chests do
		PRICES[chest.Id] = chest.Price
	end

	local function known(progress: { [string]: any }): any
		local data = table.clone(KNOWN)
		for key, value in progress do
			data[key] = value
		end
		return play.savedData(1, data)
	end

	-- One player with that progress, in a real server. The other options go in `options`.
	local function visit(progress: { [string]: any }, options: any?): (any, any, any)
		local settings = table.clone(options or {})
		settings.Data = known(progress)
		settings.Studio = settings.Studio or false
		return start(settings, { { Name = "Ana", UserId = 1, Locale = "en-us" } })
	end

	local function profileOf(client: any): any
		return client:Require("Client/Controllers/ProfileController").Profile
	end

	-- What the server knows, which is what counts.
	local function savedOf(server: any, client: any): any
		local session = server:Require("Server/Services/PlayerService").Sessions[client.ServerPlayer]
		return server:Require("Server/Services/ProgressService"):Of(session):View()
	end

	-- What is being shown, or nil: its title and the names of the prizes.
	local function rewardOf(client: any): (string?, { string })
		local frame = canvas(client).Reward
		local prizes = {}
		if not frame.Visible then
			return nil, prizes
		end
		for _, child in frame.Stage:GetChildren() do
			if child:IsA("Frame") and child:FindFirstChild("Note") and child.Visible then
				table.insert(prizes, child.Name)
			end
		end
		table.sort(prizes)
		return frame.Stage.Title.Text, prizes
	end

	local function toastOf(client: any): string
		local toast = canvas(client).Toast
		return if toast.Visible then toast.Message.Text else ""
	end

	local function press(engine: any, client: any, button: any, seconds: number?)
		client:Click(button)
		engine:Run(seconds or 0.5)
	end

	-- Welcome -----------------------------------------------------------------------

	test("somebody new receives the welcome, and only once", function()
		local data = Engine.newData()
		local options = { Data = data, Studio = false }
		local engine, server, ana = start(options, { { Name = "Ana", UserId = 1, Locale = "en-us" } })
		local title, prizes = rewardOf(ana)
		check.equal(title, "THIS IS FOR YOU")
		check.equal(table.concat(prizes, " "), "BronzeChest Sparks")
		local welcome = Config.Shop.Welcome[1].Count
		check.equal(savedOf(server, ana).Sparks, welcome)
		check.equal(canvas(ana).Menu.Sparks.Amount.Text, tostring(welcome))
		play.dismiss(engine, ana)
		check.equal(rewardOf(ana), nil)
		check.that(canvas(ana).Menu.Visible)
		check.equal(savedOf(server, ana).Stock.BronzeChest, 1)
		engine:Leave(ana)
		engine:Run(3)
		check.equal(data.Stores.Progress1.player_1.Sparks, welcome, "saved")

		local again = engine:Join({ Name = "Ana", UserId = 1 })
		engine:Run(2)
		check.equal(rewardOf(again), nil, "a second welcome")
		check.equal(savedOf(server, again).Sparks, welcome)
		checkQuiet(engine)
	end)

	-- Chests ------------------------------------------------------------------------

	test("a chest opens with a touch, and its prize can be worn at once", function()
		local sparks = PRICES.GoldChest + 50
		local engine, server, ana = visit({ Sparks = sparks, Stock = { SilverChest = 1 } })
		local chests = play.open(engine, ana, "Chests")
		local page = chests.Content.ChestsPage
		-- The one that they have comes first, without paying.
		press(engine, ana, page.SilverChest.Open)
		local closed, hidden = rewardOf(ana)
		check.equal(closed, "SILVER CHEST")
		check.equal(#hidden, 0, "the prize is not told before the chest opens")
		check.equal(savedOf(server, ana).Sparks, sparks)
		check.equal(savedOf(server, ana).Stock.SilverChest or 0, 0)
		engine:Run(4)
		local title, prizes = rewardOf(ana)
		check.equal(title, "YOU GOT")
		check.equal(#prizes, 1)
		local Items = server:Require("Shared/Progress/Items")
		local item = Items.find(prizes[1])
		check.that(savedOf(server, ana).Owned[item.Id], `{item.Id} is not theirs`)
		check.equal(item.Unlock.Kind, "Chest")

		check.that(canvas(ana).Reward.Stage.Wear.Visible, "it cannot be worn")
		press(engine, ana, canvas(ana).Reward.Stage.Wear, 1)
		check.equal(rewardOf(ana), nil)
		check.equal(savedOf(server, ana).Look[item.Kind], item.Id)
		check.equal(play.contender(server, ana).Outfit[item.Kind], item.Index, "how the others see them")
		check.that(chests.Visible, "the window is still there")

		-- The next one is paid.
		check.equal(play.number(chests.Sparks.Amount.Text), sparks, "what they have, in the window")
		press(engine, ana, page.GoldChest.Open, 5)
		check.equal(savedOf(server, ana).Sparks, 50)
		check.equal(chests.Sparks.Amount.Text, "50")
		check.that(select(2, rewardOf(ana))[1] ~= item.Id, "it is repeated")
		play.dismiss(engine, ana)
		-- And there is not enough for another one: it says how much is missing.
		press(engine, ana, page.GoldChest.Open)
		check.equal(toastOf(ana), `You need {PRICES.GoldChest - 50} more sparks`)
		check.equal(rewardOf(ana), nil)
		check.equal(savedOf(server, ana).Sparks, 50)
		engine:Run(4)
		check.equal(toastOf(ana), "", "the message goes away")
		checkQuiet(engine)

		-- What has already been won opens without a single spark.
		local other, there, beto = visit({ Sparks = 0, Stock = { SilverChest = 1 } })
		press(other, beto, play.open(other, beto, "Chests").Content.ChestsPage.SilverChest.Open, 5)
		check.equal(#select(2, rewardOf(beto)), 1)
		check.equal(play.count(savedOf(there, beto).Owned), 1)
	end)

	test("what is repeated says how many sparks it gives back", function()
		local sandbox = Engine.new():Sandbox()
		local owned = {}
		for _, item in sandbox:Require("Shared/Progress/Items").All do
			if item.Unlock.Kind == "Chest" then
				owned[item.Id] = true
			end
		end
		local engine, server, ana = visit({ Sparks = PRICES.BronzeChest, Owned = owned })
		local chests = play.open(engine, ana, "Chests")
		press(engine, ana, chests.Content.ChestsPage.BronzeChest.Open, 5)
		local _, prizes = rewardOf(ana)
		local refund = savedOf(server, ana).Sparks
		check.that(refund > 0, "nothing is given back")
		local note = canvas(ana).Reward.Stage[prizes[1]].Note.Text
		check.equal(play.number(note), refund, note)
		check.that(not canvas(ana).Reward.Stage.Wear.Visible, "it was theirs already")
		checkQuiet(engine)
	end)

	test("the gachapon takes tickets first, and shows ten prizes together", function()
		local sparks = Config.Shop.Gacha.Ten + 5
		local engine, server, ana = visit({ Sparks = sparks, Stock = { Ticket = 1 } })
		local page = play.open(engine, ana, "Chests").Content
		press(engine, ana, page.GachaTab)
		check.equal(canvas(ana).Chests.Tickets.Amount.Text, "1")
		press(engine, ana, page.GachaPage.Turns.Pull1, 5)
		local _, one = rewardOf(ana)
		check.equal(#one, 1)
		check.equal(canvas(ana).Chests.Tickets.Amount.Text, "0")
		check.equal(savedOf(server, ana).Sparks, sparks, "a ticket was enough")
		check.equal(savedOf(server, ana).Stock.Ticket or 0, 0)
		play.dismiss(engine, ana)
		press(engine, ana, page.GachaPage.Turns.Pull10, 8)
		local _, ten = rewardOf(ana)
		check.equal(#ten, 10)
		check.equal(savedOf(server, ana).Sparks, 5)
		local owned = savedOf(server, ana).Owned
		for _, id in ten do
			check.that(owned[id], `{id} is not theirs`)
		end
		check.that(not canvas(ana).Reward.Stage.Wear.Visible, "which one of the ten?")
		-- In ten turns there is always something good.
		local best = 0
		for _, id in ten do
			best = math.max(best, server:Require("Shared/Progress/Items").find(id).Rarity)
		end
		check.that(best >= 3, "the guarantee")
		checkQuiet(engine)

		-- With tickets nobody needs sparks.
		local other, there, beto = visit({ Sparks = 0, Stock = { Ticket = 11 } })
		page = play.open(other, beto, "Chests").Content
		press(other, beto, page.GachaTab)
		press(other, beto, page.GachaPage.Turns.Pull10, 8)
		check.equal(#select(2, rewardOf(beto)), 10)
		play.dismiss(other, beto)
		press(other, beto, page.GachaPage.Turns.Pull1, 5)
		check.equal(#select(2, rewardOf(beto)), 1)
		check.equal(savedOf(there, beto).Stock.Ticket or 0, 0)
	end)

	test("what somebody already had is not news when they come back", function()
		local engine, _, ana = visit({ Experience = 9000, Owned = { Neon = true, Mohawk = true }, KingSeconds = 5000 })
		engine:Run(2)
		check.equal(next(ana:Require("Client/Controllers/ProfileController").Fresh), nil, "marked as new")
		check.equal(ana.Played.Level, nil, "levels that sound as if they were new")
		check.that(not canvas(ana).Menu.Collection.Dot.Visible, "a dot on the collection")
		checkQuiet(engine)
	end)

	-- Offers ------------------------------------------------------------------------

	test("an offer is bought once, and at midnight there are new ones without touching anything", function()
		local midnight = (math.floor(Engine.DATE / DAY) + 1) * DAY
		local engine, server, ana = visit({ Sparks = 5000 }, { Date = midnight - 20 })
		local Offers = ana:Require("Shared/Economy/Offers")
		local shop = play.open(engine, ana, "Shop")
		local card = shop.Content.Day1
		local today = Offers.at(midnight - 20).Day[1]
		check.equal(play.number(card.Buy.Label.Text), today.Price)
		press(engine, ana, card.Buy, 0.3)
		check.equal(card.Buy.Label.Text, "SURE?")
		engine:Run(3)
		check.equal(play.number(card.Buy.Label.Text), today.Price, "it does not wait for ever")
		press(engine, ana, card.Buy, 0.3)
		press(engine, ana, card.Buy, 1)
		local title, prizes = rewardOf(ana)
		check.equal(title, "IT'S YOURS!")
		check.equal(prizes[1], today.Goods[1].Item)
		check.equal(savedOf(server, ana).Sparks, 5000 - today.Price)
		play.dismiss(engine, ana)
		check.equal(card.Buy.Label.Text, "BOUGHT")
		local remote = ana:Find("Shared/Remotes/Trade")
		local day = math.floor((midnight - 20) / DAY)
		remote:FireServer("BuyOffer", "Day", ana:Require("Shared/Economy/Calendar").period("Day", midnight - 20), 1)
		engine:Run(0.5)
		check.equal(savedOf(server, ana).Sparks, 5000 - today.Price, "bought twice")

		engine:Run(20)
		check.that(engine:Time() > midnight, "it is still today")
		local tomorrow = Offers.at(midnight + 1).Day[1]
		check.that(tomorrow.Goods[1].Item ~= today.Goods[1].Item, "the same offer")
		check.equal(play.number(card.Buy.Label.Text), tomorrow.Price, "the price of the new one")
		-- The one of yesterday cannot be asked for any more.
		remote:FireServer("BuyOffer", "Day", day, 2)
		engine:Run(0.5)
		check.equal(savedOf(server, ana).Sparks, 5000 - today.Price)
		check.equal(rewardOf(ana), nil)
		checkQuiet(engine)
	end)

	test("each cosmetic of the chests can be bought in the collection and worn", function()
		local engine, server, ana = visit({ Sparks = 1000 })
		local collection = play.open(engine, ana, "Collection")
		local content = collection.Content
		local Items = server:Require("Shared/Progress/Items")
		local prices = server:Require("Shared/Config").Rarities
		local cheap: any = nil
		for _, item in Items.All do
			if item.Kind == "Hat" and item.Unlock.Kind == "Chest" and prices[item.Rarity].Price <= 1000 then
				cheap = item
				break
			end
		end
		press(engine, ana, content.Hat)
		press(engine, ana, content.Grid[cheap.Id])
		check.equal(play.number(content.Selected.Details.Act.Label.Text), prices[cheap.Rarity].Price)
		press(engine, ana, content.Selected.Details.Act, 0.3)
		check.equal(content.Selected.Details.Act.Label.Text, "SURE?", "it could have been an accident")
		check.equal(savedOf(server, ana).Sparks, 1000)
		press(engine, ana, content.Selected.Details.Act, 1)
		check.equal(rewardOf(ana), "IT'S YOURS!")
		check.equal(savedOf(server, ana).Sparks, 1000 - prices[cheap.Rarity].Price)
		play.dismiss(engine, ana)
		press(engine, ana, content.Selected.Details.Act, 1)
		check.equal(savedOf(server, ana).Look.Hat, cheap.Id)
		check.equal(play.contender(server, ana).Outfit.Hat, cheap.Index)

		-- What is earned in another way says how, and cannot be asked for.
		press(engine, ana, content.Skin)
		-- Only the ones that are in sight exist: it has to be scrolled until this one is.
		local grid, y = content.Grid, 0
		while not grid:FindFirstChild("Titan") do
			local before = y
			y = ana:Scroll(grid, y + 100)
			engine:Run(1 / 30)
			check.that(y > before, "Titan is not in the collection")
		end
		press(engine, ana, grid.Titan)
		check.equal(content.Selected.Details.Act.Label.Text, "LOCKED")
		check.that(
			string.find(content.Selected.Details.How.Text, "2,500", 1, true) ~= nil,
			content.Selected.Details.How.Text
		)
		local sparks = savedOf(server, ana).Sparks
		press(engine, ana, content.Selected.Details.Act)
		check.equal(savedOf(server, ana).Look.Skin, "Classic")
		ana:Find("Shared/Remotes/Trade"):FireServer("BuyItem", "Titan")
		engine:Run(0.5)
		check.that(not savedOf(server, ana).Owned.Titan)
		check.equal(savedOf(server, ana).Sparks, sparks)
		check.equal(toastOf(ana), "That does not exist")
		checkQuiet(engine)
	end)

	-- Pass, gifts and codes -----------------------------------------------------------

	test("the pass is claimed all at once, and the premium track gives what was completed", function()
		local month = Engine.new():Sandbox():Require("Shared/Economy/Calendar").period("Month", Engine.DATE)
		local points = Config.Pass.Points * 3 + 10
		local engine, server, ana = visit({
			Sparks = Config.Pass.Sparks + 500,
			Month = { Period = month, Points = points, Counts = {}, Done = {}, Bought = {}, Claimed = {} },
		})
		local Pass = ana:Require("Shared/Economy/Pass")
		check.that(canvas(ana).Menu.Pass.Dot.Visible, "there is something to claim")
		local content = play.open(engine, ana, "Pass").Content
		check.equal(content.Claim.Label.Text, "CLAIM (3)")
		press(engine, ana, content.Claim, 1)
		check.equal(rewardOf(ana), "PRIZES OF THE PASS")
		play.dismiss(engine, ana)
		local claimed = savedOf(server, ana).Month.Claimed
		for tier = 1, 20 do
			check.equal(claimed[Pass.key("Free", tier)] == true, tier <= 3, `tier {tier}`)
			check.that(not claimed[Pass.key("Premium", tier)], "a premium prize for free")
		end
		check.that(not canvas(ana).Menu.Pass.Dot.Visible)

		local before = savedOf(server, ana).Sparks
		press(engine, ana, content.Premium, 0.3)
		check.equal(content.Premium.Label.Text, "SURE?")
		press(engine, ana, content.Premium, 1)
		check.equal(rewardOf(ana), "PREMIUM PASS")
		check.equal(savedOf(server, ana).Sparks, before - Config.Pass.Sparks)
		check.that(savedOf(server, ana).Month.Premium)
		play.dismiss(engine, ana)
		press(engine, ana, content.Claim, 1)
		local _, prizes = rewardOf(ana)
		check.that(#prizes > 0)
		play.dismiss(engine, ana)
		claimed = savedOf(server, ana).Month.Claimed
		for tier = 1, 20 do
			local exists = Pass.reward(Pass.season(month), "Premium", tier) ~= nil
			check.equal(claimed[Pass.key("Premium", tier)] == true, exists and tier <= 3, `premium tier {tier}`)
		end
		checkQuiet(engine)
	end)

	test("what was left in the pass arrives when the month ends, even while they are here", function()
		local Calendar = Engine.new():Sandbox():Require("Shared/Economy/Calendar")
		local month, ends = Calendar.period("Month", Engine.DATE), Calendar.endOf("Month", Engine.DATE)
		local points = Config.Pass.Points
		local engine, server, ana = visit({
			Month = { Period = month, Points = points, Counts = {}, Done = {}, Bought = {}, Claimed = {} },
		}, { Date = ends - 5 })
		check.equal(rewardOf(ana), nil, "not yet")
		local before = savedOf(server, ana)
		engine:Run(8)
		check.equal(rewardOf(ana), "THIS IS FOR YOU")
		local after = savedOf(server, ana)
		check.that(
			after.Sparks > before.Sparks or next(after.Stock) ~= nil or next(after.Owned) ~= nil,
			"nothing was given"
		)
		check.equal(ana:Require("Client/Controllers/ProfileController"):Term("Month").Points, 0, "a new season")
		play.dismiss(engine, ana)
		engine:Run(3)
		check.equal(rewardOf(ana), nil, "given twice")
		checkQuiet(engine)
	end)

	test("the gift of each day is claimed once", function()
		local engine, server, ana = visit({}, {})
		check.that(canvas(ana).Menu.Missions.Dot.Visible, "a gift is waiting")
		local content = play.open(engine, ana, "Missions").Content
		press(engine, ana, content.ClaimGift, 1)
		check.equal(rewardOf(ana), "DAILY GIFT")
		play.dismiss(engine, ana)
		local after = savedOf(server, ana)
		check.equal(after.Gift.Step, 1)
		check.that(not canvas(ana).Menu.Missions.Dot.Visible)
		check.that(not content.ClaimGift.Visible or content.ClaimGift.Label.Text ~= "CLAIM", "claim it again?")
		ana:Find("Shared/Remotes/Trade"):FireServer("ClaimGift")
		engine:Run(0.5)
		check.equal(savedOf(server, ana).Sparks, after.Sparks)
		check.equal(savedOf(server, ana).Gift.Step, 1)
		check.equal(toastOf(ana), "It is not available any more")
		checkQuiet(engine)
	end)

	test("a code can be typed in any way, and works once", function()
		local engine, server, ana = visit({})
		local content = play.open(engine, ana, "Shop").Content
		local function redeem(text: string)
			ana:Type(content.CodeBox, text) -- and presses Enter
			engine:Run(0.6)
		end
		redeem("nothing")
		check.equal(toastOf(ana), "That code is not valid")
		content.CodeBox.Text = "  arena "
		press(engine, ana, content.Redeem, 0.6)
		check.equal(rewardOf(ana), "CODE ACCEPTED")
		check.equal(savedOf(server, ana).Sparks, 150)
		check.equal(savedOf(server, ana).Stock.SilverChest, 1)
		play.dismiss(engine, ana)
		redeem("ARENA")
		check.equal(toastOf(ana), "You have already used that code")
		check.equal(savedOf(server, ana).Sparks, 150)
		-- It is not possible to try thousands of them.
		local remote, answers = ana:Find("Shared/Remotes/Trade"), 0
		ana:Require("Client/Netcode/onWorldEvent")("Refused", function(answer: any)
			answers += if answer.Reason == "Unknown" then 1 else 0
		end)
		for index = 1, 100 do
			remote:FireServer("Redeem", `TRY{index}`)
			engine:Run(0.02)
		end
		engine:Run(0.5)
		check.between(answers, 1, 14, "codes tried in two seconds")
		-- Nothing in the shared folders tells which ones there are.
		for _, module in ana:Find("Shared"):GetDescendants() do
			if module:IsA("ModuleScript") then
				check.that(not string.find(module.Source, "GACHAPON = {", 1, true), module.Name)
			end
		end
		checkQuiet(engine)
	end)

	-- Requests that the interface would never make --------------------------------------

	test("a modified client gets nothing that it cannot pay", function()
		local engine, server, ana = visit({ Sparks = 99 })
		local remote = ana:Find("Shared/Remotes/Trade")
		local before = savedOf(server, ana)
		local requests: { { any } } = {
			{ "OpenChest", "GoldChest" },
			{ "OpenChest", "BronzeChest" },
			{ "OpenChest", "Nothing" },
			{ "OpenChest", 1 },
			{ "OpenChest" },
			{ "Pull", 1 },
			{ "Pull", 10 },
			{ "Pull", 0 },
			{ "Pull", -1 },
			{ "Pull", 0.5 },
			{ "Pull", 0 / 0 },
			{ "Pull", math.huge },
			{ "Pull", "10" },
			{ "BuyOffer", "Day", 20831, 1 },
			{ "BuyOffer", "Day", 20831, 99 },
			{ "BuyOffer", "Day", 20831, 0 / 0 },
			{ "BuyOffer", "Day", 0 / 0, 1 },
			{ "BuyOffer", "Year", 1, 1 },
			{ "BuyOffer", {}, {}, {} },
			{ "BuyOffer" },
			{ "BuyItem", "Neon" },
			{ "BuyItem", "Titan" },
			{ "BuyItem", {} },
			{ "BuyPass" },
			{ "ClaimPass" },
			{ "Redeem" },
			{ "Redeem", 5 },
			{ "Redeem", string.rep("A", 1e5) },
			{ "Redeem", "__index" },
			{ "give" },
			{ "Reward", { Sparks = 1e6 } },
			{ {} },
			{ 0 / 0 },
			{},
		}
		for _, request in requests do
			remote:FireServer(table.unpack(request))
			engine:Run(0.6)
		end
		local after = savedOf(server, ana)
		check.equal(after.Sparks, 99)
		check.equal(play.count(after.Owned), play.count(before.Owned))
		check.equal(play.count(after.Stock), 0)
		check.equal(rewardOf(ana), nil)

		-- Many at once, with enough to pay some of them: each one is paid.
		server
			:Require("Server/Services/ProgressService")
			:Of(server:Require("Server/Services/PlayerService").Sessions[ana.ServerPlayer])
			:Change({ Sparks = PRICES.BronzeChest * 3 })
		for _ = 1, 50 do
			remote:FireServer("OpenChest", "BronzeChest")
		end
		engine:Run(1)
		check.equal(savedOf(server, ana).Sparks, 99)
		check.equal(play.count(savedOf(server, ana).Owned), 3)
		checkQuiet(engine)
	end)

	test("nothing can be asked for before the server knows what the player has", function()
		local data = known({ Sparks = PRICES.BronzeChest + 7 })
		data.Failures = 3 -- it takes a while to read it
		local engine, server, ana = start({ Data = data, Studio = false }, { { Name = "Ana", UserId = 1 } })
		local remote, reasons = ana:Find("Shared/Remotes/Trade"), {}
		ana:Require("Client/Netcode/onWorldEvent")("Refused", function(answer: any)
			table.insert(reasons, answer.Reason)
		end)
		remote:FireServer("OpenChest", "BronzeChest")
		engine:Run(0.3)
		check.equal(reasons[1], "Busy")
		engine:Run(20)
		check.equal(savedOf(server, ana).Sparks, PRICES.BronzeChest + 7)
		remote:FireServer("OpenChest", "BronzeChest")
		engine:Run(1)
		check.equal(savedOf(server, ana).Sparks, 7, "now it works")
		checkQuiet(engine)
	end)

	test("what is won and bought is saved a few seconds later", function()
		local sparks = PRICES.BronzeChest * 2 + 7
		local engine, server, ana = visit({ Sparks = sparks })
		local page = play.open(engine, ana, "Chests").Content.ChestsPage
		press(engine, ana, page.BronzeChest.Open, 1)
		local store = engine.Data.Stores.Progress1
		check.equal(store.player_1.Sparks, sparks, "too soon")
		engine:Run(server:Require("Shared/Config").Progress.SoonSeconds + 3)
		local saved = store.player_1
		check.equal(saved.Sparks, PRICES.BronzeChest + 7)
		check.equal(play.count(saved.Owned), 1)
		-- And nothing is lost if the server stops right after another one.
		play.dismiss(engine, ana)
		press(engine, ana, page.BronzeChest.Open, 0.3)
		check.that(engine:Close(), "it did not finish in time")
		check.equal(play.count(store.player_1.Owned), 2, "the last chest is lost")
		checkQuiet(engine)
	end)

	-- Robux ---------------------------------------------------------------------------

	local PRODUCTS = {
		{ "Shop", 'Id = "NeonPack", Product = 0', 'Id = "NeonPack", Product = 1000149' },
		{ "Pass", "Product = 0", "Product = 1000399" },
	}

	test("a pack is asked to Roblox, and given when it has been paid", function()
		local engine, server, ana = visit({}, { Changes = PRODUCTS })
		engine:Run(2)
		local content = play.open(engine, ana, "Shop").Content
		check.equal(content.NeonPack.Buy.Label.Text, "149 Robux")
		check.that(
			not content:FindFirstChild("FortunePack") or not content.FortunePack.Visible,
			"a pack without a product is for sale"
		)
		press(engine, ana, content.NeonPack.Buy, 1)
		check.equal(ana.Prompts[1], 1000149)
		check.equal(play.count(savedOf(server, ana).Owned), 0, "given without paying")

		local purchase = engine:Pay(ana, 1000149)
		engine:Run(2)
		check.that(purchase.Granted, "Roblox does not know that it has been given")
		check.equal(purchase.Told, 1)
		check.equal(rewardOf(ana), "THANK YOU!")
		local owned = savedOf(server, ana).Owned
		check.that(owned.Neon and owned.Mohawk and owned.Laser and owned.Electric)
		check.that(engine.Data.Stores.Progress1.player_1.Owned.Neon, "it is not saved")
		play.dismiss(engine, ana)
		check.equal(content.NeonPack.Buy.Label.Text, "YOURS")

		-- The pass, in the same way.
		press(engine, ana, canvas(ana).Shop.Close)
		local pass = play.open(engine, ana, "Pass").Content
		check.equal(pass.Product.Label.Text, "399 Robux")
		press(engine, ana, pass.Product)
		check.equal(ana.Prompts[2], 1000399)
		check.that(engine:Pay(ana, 1000399))
		engine:Run(2)
		check.that(savedOf(server, ana).Month.Premium)
		check.equal(rewardOf(ana), "THANK YOU!")
		checkQuiet(engine)
	end)

	test("a prize never covers the game: it waits until the life ends", function()
		local engine, server, ana = visit({}, { Changes = PRODUCTS })
		play.join(engine, ana)
		engine:Run(1)
		-- Roblox can take a while to say that something has been paid.
		check.that(engine:Pay(ana, 1000149))
		engine:Run(3)
		check.that(savedOf(server, ana).Owned.Neon, "it is already theirs")
		check.equal(rewardOf(ana), nil, "in the middle of the game")
		play.world(ana):RequestArena(2)
		engine:Run(4)
		check.equal(rewardOf(ana), "THANK YOU!")
		checkQuiet(engine)
	end)

	test("a purchase is never lost nor given twice, whatever fails", function()
		local engine, server, ana = visit({}, { Changes = PRODUCTS })
		-- It cannot be saved at first: Roblox has to be told that it is not finished.
		engine.Data.Failures = 100
		local purchase = engine:Pay(ana, 1000149, "receipt-1")
		engine:Run(20)
		check.that(not purchase.Granted, "it is not saved yet")
		check.that(purchase.Told >= 1, "nobody has been told")
		check.that(savedOf(server, ana).Owned.Neon, "whoever has paid does not wait")
		-- They leave and come back before it was possible to save it.
		engine:Leave(ana)
		engine:Run(40)
		engine.Data.Failures = 0
		ana = engine:Join({ Name = "Ana", UserId = 1 })
		engine:Run(30)
		check.that(purchase.Granted, "it was never finished")
		check.that(engine.Data.Stores.Progress1.player_1.Owned.Neon, "it is lost")
		local told = purchase.Told
		engine:Run(60)
		check.equal(purchase.Told, told)

		-- The same receipt again, as Roblox does sometimes.
		play.dismiss(engine, ana)
		local again = engine:Pay(ana, 1000149, "receipt-1")
		engine:Run(2)
		check.that(again.Granted, "it would be told for ever")
		check.equal(rewardOf(ana), nil, "given twice")
		-- The same with the pass, when another season has already begun: nobody has paid it.
		engine:Pay(ana, 1000399, "receipt-2")
		engine:Run(2)
		check.that(savedOf(server, ana).Month.Premium, "the pass of this month")
		local session = server:Require("Server/Services/PlayerService").Sessions[ana.ServerPlayer]
		local profile = server:Require("Server/Services/ProgressService"):Of(session)
		local later = engine.DATE + 40 * 86400
		local given = server:Require("Server/Progress/Economy").deliver(profile, 1000399, "receipt-2", later)
		check.equal(#given, 0)
		local term = server:Require("Shared/Progress/Choices").term(profile:View(), "Month", later)
		check.equal(term.Premium, false, "a season that nobody has paid")
		play.warned(server, "saving 1")
		checkQuiet(engine)
	end)

	test("what was left pending arrives with the player, before their progress has been read", function()
		local data = known({ Sparks = 5 })
		local engine, server = start({ Data = data, Studio = false, Changes = PRODUCTS }, {})
		data.Failures = 2 -- it takes a few seconds to read it
		local ana = engine:Join({ Name = "Ana", UserId = 1 })
		local purchase = engine:Pay(ana, 1000149)
		engine:Run(0.5)
		check.that(not purchase.Granted, "too soon")
		-- Roblox does not tell again until the next visit: once has to be enough.
		engine:Run(12)
		check.equal(purchase.Told, 1)
		check.that(purchase.Granted, "it was told that it would have to wait for another visit")
		check.that(savedOf(server, ana).Owned.Neon)
		check.equal(savedOf(server, ana).Sparks, 5)
		-- And whoever leaves meanwhile gets it the next time.
		data.Failures = 3
		local beto = engine:Join({ Name = "Beto", UserId = 2 })
		local other = engine:Pay(beto, 1000149)
		engine:Run(0.5)
		engine:Leave(beto)
		engine:Run(2)
		check.that(not other.Granted, "to nobody")
		check.that(data.Stores.Progress1.player_2 == nil or not data.Stores.Progress1.player_2.Owned.Neon)
		checkQuiet(engine)
	end)

	test("a purchase of somebody who is not here, or of something unknown, waits", function()
		local engine, server, ana = visit({}, { Changes = PRODUCTS })
		local unknown = engine:Pay(ana, 5555)
		engine:Run(1)
		check.that(not unknown.Granted, "paid for nothing")
		play.warned(server, "nobody knows the product 5555")
		local away = { Player = { UserId = 77 } }
		local other = engine:Pay(away, 1000149)
		engine:Run(1)
		check.that(not other.Granted)
		local beto = engine:Join({ Name = "Beto", UserId = 77 })
		engine:Run(40)
		check.that(other.Granted, "it was waiting for them")
		check.that(savedOf(server, beto).Owned.Neon)
		check.that(not savedOf(server, ana).Owned.Neon, "for somebody else")
		play.warned(server, "nobody knows the product 5555")
		checkQuiet(engine)
	end)

	test("without products there is nothing for Robux, except to try it in Studio", function()
		local engine, _, ana = visit({})
		local content = play.open(engine, ana, "Shop").Content
		check.that(not content.PacksTitle.Visible, "a title over nothing")
		for _, name in { "NeonPack", "FortunePack", "NinjaPack" } do
			local card = content:FindFirstChild(name)
			check.that(card == nil or not card.Visible, `{name} is for sale`)
		end
		press(engine, ana, canvas(ana).Shop.Close)
		check.that(not play.open(engine, ana, "Pass").Content.Product.Visible, "the pass is for sale")
		checkQuiet(engine)

		local studio, server, beto = visit({}, { Studio = true })
		content = play.open(studio, beto, "Shop").Content
		check.equal(content.NinjaPack.Buy.Label.Text, "TRY IT")
		press(studio, beto, content.NinjaPack.Buy, 1)
		check.equal(#beto.Prompts, 0, "nothing to pay")
		check.that(savedOf(server, beto).Owned.Ninja)
		check.equal(rewardOf(beto), "THANK YOU!")
		checkQuiet(studio)
	end)

	test("in a real server nobody can use the tools for testing", function()
		local engine, server, ana = visit({})
		local remote = ana:Find("Shared/Remotes/DevCommand")
		for _, command in { "Rich", "Tier", "Skip", "Learn", "Grow" } do
			remote:FireServer(command)
		end
		remote:FireServer("Purchase", "NinjaPack")
		remote:FireServer("Purchase", "Pass")
		engine:Run(1)
		local after = savedOf(server, ana)
		check.equal(after.Sparks, 0)
		check.equal(play.count(after.Owned), 0)
		check.that(not after.Month.Premium)
		checkQuiet(engine)
	end)

	-- Friends ---------------------------------------------------------------------------

	test("playing with friends gives more, while they are here", function()
		local data = known({})
		local engine, server, ana, beto = start({ Data = data, Friends = { "1 2", "1 4" } }, {
			{ Name = "Ana", UserId = 1, Locale = "en-us" },
			{ Name = "Beto", UserId = 2 },
			{ Name = "Carla", UserId = 3 },
		})
		engine:Run(2)
		check.equal(profileOf(ana).Friends, 1)
		check.equal(profileOf(beto).Friends, 1)
		check.that(string.find(canvas(ana).Menu.Notice.Text, "10", 1, true) ~= nil, canvas(ana).Menu.Notice.Text)
		local dani = engine:Join({ Name = "Dani", UserId = 4 })
		engine:Run(3)
		check.equal(profileOf(ana).Friends, 2)
		check.equal(profileOf(dani).Friends, 1)
		check.equal(profileOf(beto).Friends, 1, "the friends of a friend do not count")

		-- The life of Ana is worth a fifth more.
		play.join(engine, ana)
		play.put(server, ana, { 0, 0, 1000 })
		engine:Run(2)
		local bonus = server:Require("Server/Progress/Economy").bonus
		local session = server:Require("Server/Services/PlayerService").Sessions[ana.ServerPlayer]
		local profile = server:Require("Server/Services/ProgressService"):Of(session)
		check.near(bonus(profile, engine:Time()), 0.2, 1e-9)

		engine:Leave(beto)
		engine:Leave(dani)
		engine:Run(1)
		check.equal(profileOf(ana).Friends, 0)
		checkQuiet(engine)
	end)

	test("the players of a local test in Studio have no friends to ask about", function()
		local engine, _, ana = start({ Studio = true }, { { UserId = -1 }, { UserId = -2 } })
		engine:Run(2)
		check.equal(profileOf(ana).Friends, 0)
		checkQuiet(engine)
	end)

	-- Missions ----------------------------------------------------------------------------

	test("a mission that is completed in a life is paid when it ends, once", function()
		local engine, server, ana, beto = start({ Data = known({}) }, {
			{ Name = "Ana", UserId = 1, Locale = "en-us" },
			{ Name = "Beto", UserId = 2 },
		})
		local Missions = ana:Require("Shared/Economy/Missions")
		local period = ana:Require("Shared/Economy/Calendar").period("Day", engine:Time())
		local index: number, mission: any = 0, nil
		for each, one in Missions.at("Day", period) do
			if one.Stat == "Pellets" then
				index, mission = each, one
			end
		end
		check.that(mission, "today there is no mission about lights")
		local function lose()
			play.put(server, beto, { 0, 0, 900 })
			play.put(server, ana, { 3, 0, 30 })
			engine:Run(1)
			check.that(canvas(ana).Summary.Visible, "the life goes on")
		end
		play.join(engine, ana, beto)
		play.colony(server, ana).Pellets = mission.Goal
		lose()
		check.equal(canvas(ana).Summary.Mission.Visible, true)
		local text = canvas(ana).Summary.Mission.Text
		check.that(string.find(text, `+{mission.Sparks} sparks`, 1, true) ~= nil, text)
		check.that(savedOf(server, ana).Day.Done[tostring(index)], "it is not done")
		local sparks = savedOf(server, ana).Sparks
		check.that(sparks >= mission.Sparks)
		press(engine, ana, canvas(ana).Summary.Menu)
		local row = play.open(engine, ana, "Missions").Content[`Day{index}`]
		check.that(row.Check.Visible, "it is not marked as done")
		press(engine, ana, canvas(ana).Missions.Close)

		play.join(engine, ana)
		play.colony(server, ana).Pellets = mission.Goal
		lose()
		check.that(savedOf(server, ana).Sparks < sparks + mission.Sparks, "paid twice")
		checkQuiet(engine)
	end)
end
