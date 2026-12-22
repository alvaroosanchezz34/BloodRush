--!strict
--[[
	TrailController
	What players leave behind while they move (Config.Trails). Only the biggest cell of each
	one does, and only when it is on the screen. The marks fall at its rear edge, under every
	cell and slightly transparent: they never hide anything.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local Canvas = require(script.Parent.Parent.View.Canvas)
local Marks = require(script.Parent.Parent.View.Marks)
local Wear = require(script.Parent.Parent.View.Wear)
local CameraController = require(script.Parent.CameraController)
local CellViewController = require(script.Parent.CellViewController)
local QualityController = require(script.Parent.QualityController)
local WorldController = require(script.Parent.WorldController)

local MAX_SHAPES = 420
local TRANSPARENCY = 0.25
local MAX_SIZE = 9 -- studs, of a mark
local REACH = 0.94 -- of the radius: where they fall, so that they come out from under the cell
local MIN_SPEED = 4 -- studs per second; somebody who is almost still leaves nothing
-- Behind something slow and big, marks would be gone before they are seen: they last longer.
local USUAL_RADIUS = 12
local MOST_PATIENCE = 2.2
local FULL_TURN = 2 * math.pi

type Walk = { Left: number, Count: number } -- studs until the next mark, and how many there were

local folder = Instance.new("Folder")
folder.Name = "Trails"

local canvas = Canvas.new()
local marks = Marks.new(folder, MAX_SHAPES, CellViewController.TRAIL_LEVELS, TRANSPARENCY)
local walks: { [number]: Walk } = {} -- by owner

local TrailController = {
	Priority = 41,
}

local function drop(cell: WorldController.Cell, trail: any, size: number, speed: number, count: number)
	local forwardX, forwardZ = cell.VX / speed, cell.VZ / speed
	local side = trail.Spread * (2 * math.random() - 1)
	local back = REACH * math.sqrt(1 - side * side)
	local colors: { Color3 } = trail.Colors
	marks:Add({
		Glyph = trail.Glyph,
		Color = if #colors > 0 then colors[count % #colors + 1] else Wear.tint(cell.Contender),
		X = cell.X + (-forwardX * back - forwardZ * side) * cell.Radius,
		Z = cell.Z + (-forwardZ * back + forwardX * side) * cell.Radius,
		VX = 0,
		VZ = 0,
		Size = size,
		Angle = if trail.Spin == 0 then 0 else math.random() * FULL_TURN,
		Spin = math.rad(trail.Spin) * (if math.random() < 0.5 then -1 else 1),
		Seconds = trail.Seconds * math.clamp(cell.Radius / USUAL_RADIUS, 1, MOST_PATIENCE),
	})
end

local function walk(cell: WorldController.Cell, dt: number)
	local trail = Config.Trails[cell.Contender.Outfit.Trail]
	local quality = QualityController.Current
	if
		trail == nil
		or cell.Radius * canvas.PixelsPerStud < quality.Pattern
		or not canvas:Shows(cell.X, cell.Z, cell.Radius * 2)
	then
		return
	end
	local speed = math.sqrt(cell.VX * cell.VX + cell.VZ * cell.VZ)
	if speed < MIN_SPEED then
		return
	end
	local owner = cell.Owner
	local state: Walk = walks[owner] or { Left = 0, Count = 0 }
	walks[owner] = state
	state.Left -= speed * dt
	if state.Left <= 0 then
		local size = math.min(cell.Radius * trail.Size, MAX_SIZE)
		state.Left = math.max(state.Left + size * trail.Gap / quality.Particles, 0)
		state.Count += 1
		drop(cell, trail, size, speed, state.Count)
	end
end

function TrailController.Init(_self: any)
	folder.Parent = Workspace
	WorldController.Entered:Connect(function()
		table.clear(walks)
		marks:Clear(canvas)
	end)
end

function TrailController.Update(_self: any, dt: number)
	canvas:Begin(CameraController)
	for _, cell in CellViewController.Leaders do
		walk(cell, dt)
	end
	marks:Draw(canvas, dt, CellViewController.HALO_HEIGHT + canvas.Step)
	canvas:Flush()
end

return TrailController
