--!strict
--[[
	ScoreService
	Server-owned Style Rank and score (StyleMeter per player).

	Inputs: CombatService.StyleEvent (player, eventName) and CombatService.PlayerDamaged
	(player, healthLost). Outputs: StyleEvent (label, points) on every award and a
	throttled StyleUpdate (meter, rankIndex, score). The client sends nothing here.

	  ScoreService:GetMeter(player) -> StyleMeter.Meter?
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local StyleConfig = require(Shared.Config.StyleConfig)
local StyleMeter = require(Shared.Combat.StyleMeter)
local Remotes = require(Shared.Remotes.Remotes)

local CombatService = require(script.Parent.CombatService)
local PlayerService = require(script.Parent.PlayerService)

local UPDATE_INTERVAL = 0.1

local ScoreService = {
	Priority = 50,
}

local meters: { [Player]: StyleMeter.Meter } = {}
local sinceUpdate = 0

local function meterFor(player: Player): StyleMeter.Meter
	local meter = meters[player]
	if meter == nil then
		meter = StyleMeter.new(StyleConfig)
		meters[player] = meter
	end
	return meter
end

local function push(player: Player, meter: StyleMeter.Meter)
	Remotes.unreliableEvent("StyleUpdate"):FireClient(player, meter.Value, meter.RankIndex, math.floor(meter.Score))
end

function ScoreService.GetMeter(_self, player: Player): StyleMeter.Meter?
	return meters[player]
end

function ScoreService.Init(_self)
	CombatService.StyleEvent:Connect(function(player: Player, eventName: string)
		local meter = meterFor(player)
		local points = StyleMeter.award(meter, eventName, os.clock())
		local event = StyleConfig.Events[eventName]
		if event and points > 0 then
			Remotes.event("StyleEvent"):FireClient(player, event.Label, math.floor(points + 0.5))
			push(player, meter)
		end
	end)
	CombatService.PlayerDamaged:Connect(function(player: Player, healthLost: number)
		local meter = meterFor(player)
		StyleMeter.damage(meter, healthLost)
		push(player, meter)
	end)
	PlayerService.Respawned:Connect(function(player: Player, reason: string)
		if reason == "Death" or reason == "Restart" then
			local meter = meterFor(player)
			StyleMeter.reset(meter)
			meter.Score = 0
			push(player, meter)
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		meters[player] = nil
	end)
end

function ScoreService.Start(_self)
	RunService.Heartbeat:Connect(function(dt: number)
		local now = os.clock()
		sinceUpdate += dt
		local send = sinceUpdate >= UPDATE_INTERVAL
		if send then
			sinceUpdate = 0
		end
		for player, meter in meters do
			StyleMeter.step(meter, dt, now)
			if send then
				push(player, meter)
			end
		end
	end)
end

return ScoreService
