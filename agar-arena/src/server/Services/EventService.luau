--!strict
--[[
	EventService
	Tells the clients what happens in the arena. They receive all the food and crystals
	once, and from then on only the changes.

	WorldEvent messages:
	  "Arena", buffer    when the client becomes ready (see ArenaCodec)
	  "Events", buffer   after a snapshot, if something has happened (see EventCodec)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local ArenaCodec = require(Shared.Net.ArenaCodec)
local EventCodec = require(Shared.Net.EventCodec)

local PlayerService = require(script.Parent.PlayerService)
local SimulationService = require(script.Parent.SimulationService)

local world = SimulationService.World

local EventService = {
	Priority = 40,
}

local function sendEvents()
	local events = world:TakeEvents()
	if #events > 0 then
		PlayerService:Announce("Events", EventCodec.encode(world.Tick, events))
	end
end

function EventService.Init(_self: any)
	PlayerService.SessionReady:Connect(function(session: PlayerService.Session)
		sendEvents() -- what the others still have to know is already included in the arena
		PlayerService:Tell(session, "Arena", ArenaCodec.encode(world.Food, world.Crystals))
		PlayerService:Tell(session, "Events", EventCodec.encode(world.Tick, world:Flights()))
	end)
	SimulationService.SnapshotSent:Connect(sendEvents)
end

return EventService
