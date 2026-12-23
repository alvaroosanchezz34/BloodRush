--!strict
--[[
	SpawnService
	Puts players in the arena when they ask for it. Where they appear is decided by the
	server; how they leave is the business of LifeService.

	When it is not possible yet, because the round has already started or has not begun,
	they stay waiting and get in as soon as it is:
	  WorldEvent "Waiting"   to that player

	RequestSpawn (client -> server): wanted   false to stop waiting
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Log = require(Shared.Util.Log)
local RateLimiter = require(Shared.Util.RateLimiter)
local Signal = require(Shared.Util.Signal)
local Remotes = Shared.Remotes

local InputBuffer = require(script.Parent.Parent.World.InputBuffer)
local PlayerService = require(script.Parent.PlayerService)
local SimulationService = require(script.Parent.SimulationService)

type Session = PlayerService.Session
type Arena = SimulationService.Arena

local LIMIT = Config.Net.RateLimits.RequestSpawn

local log = Log.new("SpawnService")
local requestLimiter = RateLimiter.new(LIMIT.Rate, LIMIT.Burst)

local SpawnService = {
	Priority = 30,
	Spawned = Signal.new(), -- (session) they have a cell in the arena
}

local function spawn(arena: Arena, session: Session)
	local world, contender = arena.World, session.Contender
	local colony = world:AddColony(contender.Owner, arena.Ground.Rules.StartMass, contender.Team)
	local place = colony.Intent
	local inputs = InputBuffer.new(world.Tick, place.X, place.Z)
	session.Inputs, session.Waiting = inputs, false
	arena.Pilots[contender.Owner] = inputs :: any
	log:info(string.format("%s spawned at (%.0f, %.0f)", session.Player.Name, place.X, place.Z))
	SpawnService.Spawned:Fire(session)
end

-- Gives the player a new cell in a safe place, now or when it is possible. Does nothing if
-- they already have one.
function SpawnService.Ask(_self: any, session: Session)
	local arena, owner = SimulationService:Of(session), session.Contender.Owner
	if arena.World.Colonies[owner] or session.Waiting or not session.Ready then
		return
	end
	PlayerService:Involve(session)
	if arena.Open and not arena.Out[owner] then
		spawn(arena, session)
	else
		session.Waiting = true
		PlayerService:Tell(session, "Waiting", nil)
	end
end

-- Lets everybody who was waiting in.
function SpawnService.Release(_self: any, arena: Arena)
	for _, session in PlayerService.Sessions do
		if session.Waiting and session.Contender.Arena == arena.Index then
			spawn(arena, session)
		end
	end
end

function SpawnService.Init(self: any)
	PlayerService.SessionClosing:Connect(function(session: Session)
		requestLimiter:Forget(session.Player)
	end)
	Remotes.RequestSpawn.OnServerEvent:Connect(function(player: Player, wanted: unknown)
		local session = PlayerService.Sessions[player]
		if session == nil then
			return
		elseif wanted == false then
			session.Waiting = false
		elseif requestLimiter:Allow(player) then
			self:Ask(session)
		end
	end)
end

return SpawnService
