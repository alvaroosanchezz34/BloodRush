--!strict
--[[
	FoodService
	Tells the clients about the food. They receive the whole list once, and from then on
	only the bites: which pellet, who ate it and where it appeared again.

	WorldEvent messages (see FoodCodec):
	  "Food", buffer    when the client becomes ready
	  "Bites", buffer   after a snapshot, if somebody has eaten
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local FoodCodec = require(Shared.Net.FoodCodec)
local Remotes = Shared.Remotes

local PlayerService = require(script.Parent.PlayerService)
local SimulationService = require(script.Parent.SimulationService)

local world = SimulationService.World

local FoodService = {
	Priority = 40,
}

function FoodService.Init(_self: any)
	PlayerService.SessionReady:Connect(function(session: PlayerService.Session)
		Remotes.WorldEvent:FireClient(session.Player, "Food", FoodCodec.encodeFood(world.Food))
	end)
	SimulationService.SnapshotSent:Connect(function()
		local bites = world:TakeBites()
		if #bites > 0 then
			PlayerService:Announce("Bites", FoodCodec.encodeBites(world.Tick, bites))
		end
	end)
end

return FoodService
