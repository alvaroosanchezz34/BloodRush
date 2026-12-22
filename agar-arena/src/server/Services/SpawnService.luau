--!strict
--[[
	SpawnService
	Puts players in the arena when they ask for it. Where they appear is decided by the
	server; how they leave is the business of LifeService.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Log = require(Shared.Util.Log)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = Shared.Remotes

local InputBuffer = require(script.Parent.Parent.World.InputBuffer)
local PlayerService = require(script.Parent.PlayerService)
local SimulationService = require(script.Parent.SimulationService)

type Session = PlayerService.Session

local LIMIT = Config.Net.RateLimits.RequestSpawn

local log = Log.new("SpawnService")
local world = SimulationService.World
local requestLimiter = RateLimiter.new(LIMIT.Rate, LIMIT.Burst)

local SpawnService = {
	Priority = 30,
}

-- Gives the player a new cell in a safe place. Does nothing if they already have one.
function SpawnService.Spawn(_self: any, session: Session)
	local owner = session.Contender.Owner
	if world.Colonies[owner] or not session.Ready then
		return
	end
	local colony = world:AddColony(owner, Config.Cell.StartMass)
	local place = colony.Intent
	local inputs = InputBuffer.new(world.Tick, place.X, place.Z)
	session.Inputs = inputs
	SimulationService.Pilots[owner] = inputs :: any
	log:info(string.format("%s spawned at (%.0f, %.0f)", session.Player.Name, place.X, place.Z))
end

function SpawnService.Init(self: any)
	PlayerService.SessionClosing:Connect(function(session: Session)
		requestLimiter:Forget(session.Player)
	end)
	Remotes.RequestSpawn.OnServerEvent:Connect(function(player: Player)
		local session = PlayerService.Sessions[player]
		if session and requestLimiter:Allow(player) then
			self:Spawn(session)
		end
	end)
end

return SpawnService
