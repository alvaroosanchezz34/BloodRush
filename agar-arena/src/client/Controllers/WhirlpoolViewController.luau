--!strict
--[[
	WhirlpoolViewController
	Draws the whirlpools. Where they are only depends on the time, so there is nothing to
	receive from the server.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Whirlpools = require(ReplicatedStorage.Shared.Simulation.Whirlpools)

local Canvas = require(script.Parent.Parent.View.Canvas)
local WhirlpoolView = require(script.Parent.Parent.View.WhirlpoolView)
local CameraController = require(script.Parent.CameraController)
local QualityController = require(script.Parent.QualityController)
local WorldController = require(script.Parent.WorldController)

local canvas = Canvas.new()
local views: { WhirlpoolView.WhirlpoolView } = {}

local WhirlpoolViewController = {
	Priority = 35,
	_time = 0,
}

function WhirlpoolViewController.Init(_self: any)
	local folder = Instance.new("Folder")
	folder.Name = "Whirlpools"
	folder.Parent = Workspace
	for index = 1, Whirlpools.MAX do
		views[index] = WhirlpoolView.new(folder)
	end
end

function WhirlpoolViewController.Update(self: any, dt: number)
	self._time += dt
	canvas:Begin(CameraController)
	local ground = WorldController.Ground
	for index, view in views do
		if index <= Whirlpools.count(ground) then
			local x, z = Whirlpools.place(ground, index, WorldController.DrawTick)
			view:Draw(canvas, x, z, self._time, QualityController.Current.Discs)
		else
			view:Hide(canvas)
		end
	end
	canvas:Flush()
end

return WhirlpoolViewController
