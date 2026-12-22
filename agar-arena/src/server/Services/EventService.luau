--!strict
--[[
	EventService
	Tells the clients what happens in their arena. They receive all the food and crystals
	once, and from then on only the changes.

	WorldEvent messages:
	  "Arena", buffer    on arriving in an arena and when a round starts (see ArenaCodec)
	  "Events", buffer   after a snapshot, if something has happened (see EventCodec)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local ArenaCodec = require(Shared.Net.ArenaCodec)
local EventCodec = require(Shared.Net.EventCodec)

local PlayerService = require(script.Parent.PlayerService)
local RoundService = require(script.Parent.RoundService)
local SimulationService = require(script.Parent.SimulationService)

type Arena = SimulationService.Arena

local EventService = {
	Priority = 40,
}

local function sendEvents(arena: Arena)
	local events = arena.World:TakeEvents()
	if #events > 0 then
		PlayerService:Announce(arena.Index, "Events", EventCodec.encode(arena.World.Tick, events))
	end
end

function EventService.Init(_self: any)
	PlayerService.SessionEntered:Connect(function(session: PlayerService.Session)
		local arena = SimulationService:Of(session)
		local world = arena.World
		sendEvents(arena) -- what the others still have to know is already included in the arena
		PlayerService:Tell(session, "Arena", ArenaCodec.encode(world.Food, world.Crystals))
		PlayerService:Tell(session, "Events", EventCodec.encode(world.Tick, world:Flights()))
	end)
	RoundService.Started:Connect(function(arena: Arena)
		local world = arena.World
		PlayerService:Announce(arena.Index, "Arena", ArenaCodec.encode(world.Food, world.Crystals))
	end)
	SimulationService.SnapshotSent:Connect(sendEvents)
end

return EventService
