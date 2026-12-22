--!strict
--[[
	RoundController
	The round of the arena in which the player is, as the server tells it (see RoundService).
	In the modes that never end there is none.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Signal = require(Shared.Util.Signal)

local onWorldEvent = require(script.Parent.Parent.Netcode.onWorldEvent)
local WorldController = require(script.Parent.WorldController)

-- Moments are ticks; 0 is "not known yet".
export type Round = {
	State: string, -- "Gathering", "Playing" or "Over"
	StartTick: number,
	EndTick: number, -- of this state
	CloseTick: number, -- when the border starts to move
	Winner: number, -- when it is over: an owner or a team; 0 is nobody
	Masses: { number }?, -- of the teams, when it is over
}

local TICK_RATE = Config.Net.TickRate

local RoundController = {
	Priority = 21,
	Round = nil :: Round?,
	Changed = Signal.new(),
}

local function secondsTo(tick: number): number
	return math.max((tick - WorldController.DrawTick) / TICK_RATE, 0)
end

-- Seconds until the current state finishes, or nil when nobody knows.
function RoundController.SecondsLeft(self: any): number?
	local round: Round? = self.Round
	return if round and round.EndTick > 0 then secondsTo(round.EndTick) else nil
end

-- Seconds until the border starts to move: 0 while it does, and nil when it will not.
function RoundController.SecondsToClose(self: any): number?
	local round: Round? = self.Round
	return if round and round.CloseTick > 0 then secondsTo(round.CloseTick) else nil
end

function RoundController.Init(_self: any)
	WorldController.Entered:Connect(function()
		RoundController.Round = nil
		RoundController.Changed:Fire()
	end)
	onWorldEvent("Round", function(round: Round)
		RoundController.Round = round
		WorldController.Ground.CloseTick = if round.CloseTick > 0 then round.CloseTick else math.huge
		RoundController.Changed:Fire()
	end)
end

return RoundController
