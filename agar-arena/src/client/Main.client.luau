--!strict
--[[
	Client entry point. The only LocalScript: it starts the controllers, runs the single
	frame loop of the game and tells the server that this client is ready.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

if not game:IsLoaded() then
	game.Loaded:Wait()
end

local Loader = require(ReplicatedStorage.Shared.Util.Loader)
local Log = require(ReplicatedStorage.Shared.Util.Log)

local update = Loader.run(script.Parent.Controllers, Log.new("Main"))

-- Everything that happens on every frame runs here, in the order of each controller's
-- Priority: input, simulation, camera, cells, interface. Nothing is drawn a frame late.
RunService:BindToRenderStep("AgarArena", Enum.RenderPriority.Camera.Value + 1, update)

ReplicatedStorage.Shared.Remotes.ClientReady:FireServer()
