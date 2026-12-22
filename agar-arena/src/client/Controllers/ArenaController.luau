--!strict
--[[
	ArenaController
	Shows the arena of the mode in which the player is. It is created here and not on the
	server because it is pure decoration: the simulation only knows a radius. Each one is
	built the first time that it is needed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local ArenaView = require(script.Parent.Parent.View.ArenaView)
local WorldController = require(script.Parent.WorldController)

local views: { [number]: ArenaView.ArenaView } = {} -- by mode
local current: ArenaView.ArenaView

local ArenaController = {
	Priority = 24,
}

local function show(mode: number)
	local view: ArenaView.ArenaView = views[mode] or ArenaView.new(Config.Modes[mode])
	views[mode] = view
	if view ~= current then
		if current then
			current:SetParent(nil)
		end
		current = view
		view:SetParent(Workspace)
	end
end

function ArenaController.Init(_self: any)
	show(WorldController.Ground.Mode)
	WorldController.Entered:Connect(function()
		show(WorldController.Arena)
	end)
end

function ArenaController.Update(_self: any, _dt: number)
	current:Fit(WorldController.Ground:RadiusAt(WorldController.DrawTick))
end

return ArenaController
