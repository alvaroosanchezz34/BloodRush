--!strict
--[[
	PurchaseService
	What is paid with Robux: the packs and the premium track of the pass, as developer
	products. Roblox takes the money and tells about it here, as many times as needed until
	the answer is that it has been granted; that is only said once it is saved. Never grant
	anything from PromptProductPurchaseFinished: a client can fake it.

	In Roblox Studio, the products can be tried without an Id and without paying (see Test).

	WorldEvent "Reward", { Source = "Purchase", Won, Product }   to whoever has paid
]]

local MarketplaceService = game:GetService("MarketplaceService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Log = require(Shared.Util.Log)

local Economy = require(script.Parent.Parent.Progress.Economy)
local Profile = require(script.Parent.Parent.Progress.Profile)
local Stores = require(script.Parent.Parent.Progress.Stores)
local PlayerService = require(script.Parent.PlayerService)
local ProgressService = require(script.Parent.ProgressService)

type Session = PlayerService.Session

local WAIT_SECONDS = 0.2 -- between two looks at whether the progress has been read

local log = Log.new("PurchaseService")

local PurchaseService = {
	Priority = 46,
}

local function tell(session: Session, won: { Economy.Won }, product: number)
	ProgressService:Refresh(session)
	PlayerService:Tell(session, "Reward", { Source = "Purchase", Won = won, Product = product })
end

-- The session and the progress of a player, or nil when they are not here. What was left
-- pending in another visit is told as soon as they arrive, before their progress has been
-- read, and it would not be told again until the next visit: it has to wait for it.
local function waitFor(userId: number): (Session?, Profile.Profile?)
	local player = Players:GetPlayerByUserId(userId)
	while player and player.Parent == Players do
		local session = PlayerService.Sessions[player]
		local profile = if session then ProgressService:Of(session) else nil
		if profile then
			return session, profile
		end
		task.wait(WAIT_SECONDS)
	end
	return nil, nil
end

local function process(receipt: any): Enum.ProductPurchaseDecision
	local later = Enum.ProductPurchaseDecision.NotProcessedYet
	local session, profile = waitFor(receipt.PlayerId)
	if session == nil or profile == nil then
		return later -- Roblox tries again when they come back
	end
	local id = tostring(receipt.PurchaseId)
	local isNew = not profile:Has("Receipts", id)
	local won = Economy.deliver(profile, receipt.ProductId, id, os.time())
	if won == nil then
		log:warn(`nobody knows the product {receipt.ProductId}: is its Id in Config.Shop or Config.Pass?`)
		return later
	elseif isNew then
		tell(session, won, receipt.ProductId)
	end
	-- In a test without data stores nothing can be saved, and nobody has paid for real.
	if ProgressService:Save(session) or (RunService:IsStudio() and not Stores.Available) then
		log:info(`{session.Player.Name} has bought the product {receipt.ProductId}`)
		return Enum.ProductPurchaseDecision.PurchaseGranted
	end
	return later
end

-- Gives a product as if it had been paid. Only DevService calls it, in Roblox Studio.
function PurchaseService.Test(_self: any, session: Session, name: string)
	local profile = ProgressService:Of(session)
	if profile == nil then
		return
	end
	if name == "Pass" then
		tell(session, Economy.openPremium(profile, os.time()), Config.Pass.Product)
	end
	for _, pack in Config.Shop.Packs do
		if pack.Id == name then
			tell(session, Economy.givePack(profile, pack), pack.Product)
		end
	end
end

function PurchaseService.Init(_self: any)
	MarketplaceService.ProcessReceipt = process
end

return PurchaseService
