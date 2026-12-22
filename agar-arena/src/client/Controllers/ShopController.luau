--!strict
--[[
	ShopController
	The windows where there is something to get: the shop, the chests, the pass, the missions
	and the collection. It asks the server for what the player wants (see EconomyService);
	RewardController shows the answer.

	What is paid with Robux is asked to Roblox, and arrives when PurchaseService has been
	told about it. While a product has no Id nobody can see it, except in Roblox Studio,
	where it can be tried without paying.
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Calendar = require(Shared.Economy.Calendar)
local Offers = require(Shared.Economy.Offers)
local Pass = require(Shared.Economy.Pass)
local Items = require(Shared.Progress.Items)

local ChestsWindow = require(script.Parent.Parent.View.ChestsWindow)
local CollectionWindow = require(script.Parent.Parent.View.CollectionWindow)
local MissionsWindow = require(script.Parent.Parent.View.MissionsWindow)
local PassWindow = require(script.Parent.Parent.View.PassWindow)
local ShopWindow = require(script.Parent.Parent.View.ShopWindow)
local Ui = require(script.Parent.Parent.View.Ui)
local describeBonus = require(script.Parent.Parent.View.describeBonus)
local say = require(script.Parent.Parent.View.say)
local MenuController = require(script.Parent.MenuController)
local ProfileController = require(script.Parent.ProfileController)
local RewardController = require(script.Parent.RewardController)
local ScreenController = require(script.Parent.ScreenController)

type Page = MenuController.Page

local SHOP, PASS = Config.Shop, Config.Pass
local PRICE_ATTEMPTS, PRICE_SECONDS = 5, 4

local localPlayer = Players.LocalPlayer :: Player
local isStudio = RunService:IsStudio()
local robux: { [number]: number } = {} -- price of each product, once it is known

local ShopController = {
	Priority = 55,
	_minute = 0,
}

-- What the button of a product says. "" when it is not for sale.
local function priceOf(product: number): string
	if product == 0 then
		return if isStudio then say("Try") else ""
	end
	local price = robux[product]
	return if price then say("Robux", { price = Ui.number(price) }) else say("Buy")
end

local function buyProduct(product: number, name: string)
	if product ~= 0 then
		MarketplaceService:PromptProductPurchase(localPlayer, product)
	elseif isStudio then
		Shared.Remotes.DevCommand:FireServer("Purchase", name)
	end
end

-- Asks for something that costs sparks, or says how many are missing.
local function pay(price: number, action: string, ...: any)
	local missing = price - ProfileController.Profile.Sparks
	if missing > 0 then
		RewardController:Say(say("NotEnough", { count = Ui.number(missing) }))
	else
		ProfileController:Request(action, ...)
	end
end

local function stockOf(kind: string): number
	return ProfileController.Profile.Stock[kind] or 0
end

local function buildShop(): Page
	local shop = ShopWindow.new(ScreenController.Canvas, {
		BuyOffer = function(period: Calendar.Period, number: number, slot: number)
			pay(Offers.at(ProfileController:Now())[period][slot].Price, "BuyOffer", period, number, slot)
		end,
		BuyPack = function(index: number)
			local pack = SHOP.Packs[index]
			buyProduct(pack.Product, pack.Id)
		end,
		Redeem = function(code: string)
			ProfileController:Request("Redeem", code)
		end,
	})
	return {
		Window = shop.Window,
		Show = function()
			local packs: { string } = {}
			for index, pack in SHOP.Packs do
				packs[index] = priceOf(pack.Product)
			end
			shop.Show({
				Profile = ProfileController.Profile,
				Now = ProfileController:Now(),
				Paint = MenuController:Paint(),
				Packs = packs,
			})
		end,
	}
end

local function buildChests(): Page
	local chests = ChestsWindow.new(ScreenController.Canvas, {
		OpenChest = function(id: string)
			local price = 0
			for _, chest in SHOP.Chests do
				if chest.Id == id and stockOf(id) == 0 then
					price = chest.Price
				end
			end
			pay(price, "OpenChest", id)
		end,
		Pull = function(turns: number)
			local price = if turns == 1 then SHOP.Gacha.Price else SHOP.Gacha.Ten
			pay(if stockOf("Ticket") >= turns then 0 else price, "Pull", turns)
		end,
	})
	return {
		Window = chests.Window,
		Show = function()
			chests.Show({
				Profile = ProfileController.Profile,
				Now = ProfileController:Now(),
				Paint = MenuController:Paint(),
			})
		end,
	}
end

local function buildPass(): Page
	local pass = PassWindow.new(ScreenController.Canvas, {
		BuyPass = function()
			pay(PASS.Sparks, "BuyPass")
		end,
		BuyProduct = function()
			buyProduct(PASS.Product, "Pass")
		end,
		ClaimPass = function()
			ProfileController:Request("ClaimPass")
		end,
	})
	return {
		Window = pass.Window,
		Show = function()
			pass.Show({
				Profile = ProfileController.Profile,
				Now = ProfileController:Now(),
				Paint = MenuController:Paint(),
				Price = priceOf(PASS.Product),
			})
		end,
	}
end

local function buildMissions(): Page
	local missions = MissionsWindow.new(ScreenController.Canvas, function()
		ProfileController:Request("ClaimGift")
	end)
	return {
		Window = missions.Window,
		Show = function()
			local profile, now = ProfileController.Profile, ProfileController:Now()
			missions.Show({ Profile = profile, Now = now, Bonus = describeBonus(profile, now) })
		end,
	}
end

local function buildCollection(): Page
	local collection = CollectionWindow.new(ScreenController.Canvas, {
		Wear = function(kind: string, id: string)
			ProfileController:Choose(kind, id)
		end,
		Buy = function(id: string)
			local item = Items.find(id)
			if item then
				pay(Config.Rarities[item.Rarity].Price, "BuyItem", id)
			end
		end,
		LookAt = function(ids: { string })
			ProfileController:LookAt(ids)
		end,
	})
	return {
		Window = collection.Window,
		Fit = collection.Fit,
		Show = function()
			collection.Show({
				Profile = ProfileController.Profile,
				Fresh = ProfileController.Fresh,
				Paint = MenuController:Paint(),
			})
		end,
	}
end

-- Marks the windows where something is waiting for the player.
local function showDots()
	local profile, now = ProfileController.Profile, ProfileController:Now()
	local waiting = stockOf("Ticket")
	for _, chest in SHOP.Chests do
		waiting += stockOf(chest.Id)
	end
	local _, hasGift = MissionsWindow.gift(profile, now)
	MenuController:SetDot("Chests", waiting > 0)
	MenuController:SetDot("Pass", #Pass.pending(ProfileController:Term("Month")) > 0)
	MenuController:SetDot("Missions", ProfileController.Arrived and hasGift)
	MenuController:SetDot("Collection", next(ProfileController.Fresh) ~= nil)
end

function ShopController.Init(_self: any)
	MenuController:Add("Shop", buildShop)
	MenuController:Add("Chests", buildChests)
	MenuController:Add("Pass", buildPass)
	MenuController:Add("Missions", buildMissions)
	MenuController:Add("Collection", buildCollection)
	ProfileController.Changed:Connect(showDots)
	showDots()
end

-- Finds out what the products cost.
function ShopController.Start(_self: any)
	local products = { PASS.Product }
	for _, pack in SHOP.Packs do
		table.insert(products, pack.Product)
	end
	for _, product in products do
		for _ = 1, if product == 0 then 0 else PRICE_ATTEMPTS do
			local ok, info: any = pcall(function()
				return MarketplaceService:GetProductInfoAsync(product, Enum.InfoType.Product)
			end)
			if ok and type(info) == "table" and type(info.PriceInRobux) == "number" then
				robux[product] = info.PriceInRobux
				break
			end
			task.wait(PRICE_SECONDS)
		end
	end
end

function ShopController.Update(self: any, dt: number)
	-- The day can change while nobody touches anything.
	self._minute -= dt
	if self._minute <= 0 then
		self._minute = 60
		showDots()
	end
end

return ShopController
