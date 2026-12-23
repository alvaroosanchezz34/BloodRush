--!strict
--[[
	EconomyService
	What players ask for in the shop, the gachapon, the pass and the missions. A request only
	says what they want: the server knows the prices, throws the dice and decides (Economy).

	Trade (client -> server): action, ...   see ACTIONS
	WorldEvent messages, to its player:
	  "Reward", { Source, Won }        what they have received; Source is the action
	  "Refused", { Source, Reason }    why not (see Economy)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Calendar = require(Shared.Economy.Calendar)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = Shared.Remotes

local Economy = require(script.Parent.Parent.Progress.Economy)
local Profile = require(script.Parent.Parent.Progress.Profile)
local PlayerService = require(script.Parent.PlayerService)
local ProgressService = require(script.Parent.ProgressService)

type Won = { Economy.Won }
type Action = (profile: Profile.Profile, now: number, ...unknown) -> (Won?, string?)

local LIMIT = Config.Net.RateLimits.Trade
local MAX_CODE = 30 -- characters

-- Luck does not come from Dice, which anybody could repeat, but from the engine.
local generator = Random.new()
local limiter = RateLimiter.new(LIMIT.Rate, LIMIT.Burst)

local EconomyService = {
	Priority = 45,
}

local function random(): number
	return generator:NextNumber()
end

local function isCount(value: unknown): boolean
	return type(value) == "number" and value % 1 == 0 and value >= 0
end

local ACTIONS: { [string]: Action } = {
	-- id of the chest
	OpenChest = function(profile, _now, id)
		if type(id) ~= "string" then
			return nil, "Unknown"
		end
		return Economy.openChest(profile, id, random)
	end,
	-- turns: 1 or 10
	Pull = function(profile, now, turns)
		if not isCount(turns) then
			return nil, "Unknown"
		end
		return Economy.pull(profile, turns :: number, now, random)
	end,
	-- period, its number and the position of the offer
	BuyOffer = function(profile, now, period, number, slot)
		if
			type(period) ~= "string"
			or not table.find(Calendar.PERIODS, period)
			or not isCount(number)
			or not isCount(slot)
		then
			return nil, "Unknown"
		end
		return Economy.buyOffer(profile, period, number :: number, slot :: number, now)
	end,
	-- id of the cosmetic
	BuyItem = function(profile, _now, id)
		if type(id) ~= "string" then
			return nil, "Unknown"
		end
		return Economy.buyItem(profile, id)
	end,
	BuyPass = function(profile, now)
		return Economy.buyPass(profile, now)
	end,
	ClaimPass = function(profile, now)
		return Economy.claimPass(profile, now)
	end,
	ClaimGift = function(profile, now)
		return Economy.claimGift(profile, now)
	end,
	-- text of the code
	Redeem = function(profile, now, text)
		if type(text) ~= "string" or #text > MAX_CODE then
			return nil, "Unknown"
		end
		return Economy.redeem(profile, text, now)
	end,
}

function EconomyService.Init(_self: any)
	PlayerService.SessionClosing:Connect(function(session: PlayerService.Session)
		limiter:Forget(session.Player)
	end)
	Remotes.Trade.OnServerEvent:Connect(function(player: Player, name: unknown, ...: unknown)
		local session = PlayerService.Sessions[player]
		local action = if type(name) == "string" then ACTIONS[name] else nil
		if session == nil or action == nil or not session.Ready then
			return
		end
		local profile = ProgressService:Of(session)
		if profile == nil or not limiter:Allow(player) then
			-- The client is waiting for an answer.
			PlayerService:Tell(session, "Refused", { Source = name, Reason = "Busy" })
			return
		end
		local won, reason = action(profile, os.time(), ...)
		if won then
			ProgressService:SaveSoon(session)
			-- First what there is now, so that the client shows the prize over it.
			ProgressService:Refresh(session)
			PlayerService:Tell(session, "Reward", { Source = name, Won = won })
			ProgressService.Traded:Fire(session, name, (...))
		else
			PlayerService:Tell(session, "Refused", { Source = name, Reason = reason })
		end
	end)
end

return EconomyService
