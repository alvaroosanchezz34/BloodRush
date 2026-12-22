--!strict
--[[
	FoodViewController
	Draws the food that is on screen and nothing else. When a piece of the arena comes into
	view its pellets take parts from a pool, and give them back when it goes out of view.
	Food that is only lying there costs nothing on each frame.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local FoodField = require(Shared.Simulation.FoodField)
local Pellets = require(Shared.Simulation.Pellets)

local CameraMath = require(script.Parent.Parent.View.CameraMath)
local Parts = require(script.Parent.Parent.View.Parts)
local popIn = require(script.Parent.Parent.View.popIn)
local CameraController = require(script.Parent.CameraController)
local CellViewController = require(script.Parent.CellViewController)
local FoodController = require(script.Parent.FoodController)
local WorldController = require(script.Parent.WorldController)

local KINDS = Config.Food.Kinds
local COLORS = Config.Theme.Food
local FLOOR_Y = Config.Arena.FloorY
local THICKNESS = 0.05
local FACE_UP = Parts.DISC_TURNS[1]

-- Where the parts of the pool wait: outside every view, which is cheaper than taking them
-- out of the Workspace.
local PARKED = CFrame.new(5000, FLOOR_Y, 0)

local APPEAR_SECONDS = 0.35
local BITE_SECONDS = 0.22
local BITE_TRAVEL = 7 -- studs that a pellet goes into the cell while it dissolves

-- A pellet on its way into a cell.
type Bite = {
	Part: Part,
	Radius: number, -- when it was eaten
	Cell: WorldController.Cell?,
	X: number, -- from the centre of the cell, or in the arena when there is no cell
	Z: number,
	Age: number,
}

local folder = Instance.new("Folder")
folder.Name = "Food"

local field = FoodController.Field
local shown: { [number]: Part } = {} -- by pellet
local appearing: { [number]: number } = {} -- by pellet: seconds since it appeared
local bites: { Bite } = {}
local pool: { Part } = {}

-- Columns and rows of buckets on screen, both ends included. Empty at the start.
local left, right, top, bottom = 0, -1, 0, -1

-- Parts to move in this frame. One that is given back and taken again keeps only its last
-- destination.
local destinations: { [BasePart]: CFrame } = {}
local movedParts: { BasePart } = {} -- the same, as BulkMoveTo needs it
local movedPlaces: { CFrame } = {}

local FoodViewController = {
	Priority = 45,
	Folder = folder,
	Shown = 0, -- pellets being drawn
}

local function takePart(): Part
	local pooled = table.remove(pool)
	if pooled then
		return pooled
	end
	local part = Parts.disc("Pellet", Color3.new(1, 1, 1), true)
	part.Parent = folder
	return part
end

local function release(part: Part)
	destinations[part] = PARKED
	table.insert(pool, part)
end

-- Radius with which a pellet has to be drawn now.
local function radiusOf(pellet: number): number
	local radius = KINDS[Pellets.kind(pellet)].Radius
	local age = appearing[pellet]
	return if age then radius * math.max(popIn(age / APPEAR_SECONDS), 0.05) else radius
end

local function show(pellet: number)
	local colors = COLORS[Pellets.kind(pellet)]
	local part = takePart()
	part.Color = colors[pellet % #colors + 1]
	part.Size = Parts.discSize(radiusOf(pellet), THICKNESS)
	destinations[part] = CFrame.new(field.X[pellet], FLOOR_Y - THICKNESS / 2, field.Z[pellet]) * FACE_UP
	shown[pellet] = part
	FoodViewController.Shown += 1
end

-- Stops drawing a pellet and returns its part, if it had one.
local function forget(pellet: number): Part?
	local part = shown[pellet]
	if part then
		shown[pellet] = nil
		appearing[pellet] = nil
		FoodViewController.Shown -= 1
	end
	return part
end

local function onPelletPlaced(pellet: number)
	local column, row = FoodField.line(field.X[pellet]), FoodField.line(field.Z[pellet])
	if column >= left and column <= right and row >= top and row <= bottom then
		appearing[pellet] = 0
		show(pellet)
	end
end

local function onPelletEaten(pellet: number, cell: WorldController.Cell?)
	local radius = radiusOf(pellet)
	local part = forget(pellet)
	if part then
		table.insert(bites, {
			Part = part,
			Radius = radius,
			Cell = cell,
			X = field.X[pellet] - (if cell then cell.X else 0),
			Z = field.Z[pellet] - (if cell then cell.Z else 0),
			Age = 0,
		})
	end
end

local function updateRange()
	local camera = Workspace.CurrentCamera :: Camera
	local screen = camera.ViewportSize
	local halfHeight = CameraMath.visibleHeight(CameraController.Altitude) / 2
	local halfWidth = halfHeight * screen.X / screen.Y
	local x, z = CameraController.X, CameraController.Z
	local newLeft, newRight = FoodField.line(x - halfWidth), FoodField.line(x + halfWidth)
	local newTop, newBottom = FoodField.line(z - halfHeight), FoodField.line(z + halfHeight)
	if newLeft == left and newRight == right and newTop == top and newBottom == bottom then
		return
	end

	for row = top, bottom do
		for column = left, right do
			if column < newLeft or column > newRight or row < newTop or row > newBottom then
				for _, pellet in field:Bucket(column, row) do
					local part = forget(pellet)
					if part then
						release(part)
					end
				end
			end
		end
	end
	for row = newTop, newBottom do
		for column = newLeft, newRight do
			if column < left or column > right or row < top or row > bottom then
				for _, pellet in field:Bucket(column, row) do
					show(pellet)
				end
			end
		end
	end
	left, right, top, bottom = newLeft, newRight, newTop, newBottom
end

local function animateAppearing(dt: number)
	for pellet, age in appearing do
		if age + dt < APPEAR_SECONDS then
			appearing[pellet] = age + dt
		else
			appearing[pellet] = nil
		end
		shown[pellet].Size = Parts.discSize(radiusOf(pellet), THICKNESS)
	end
end

-- Eaten pellets are drawn over every cell, so that they are seen going into it.
local function animateBites(dt: number)
	local height = CellViewController.Top
	local perspective = 1 - height / CameraController.Altitude
	local cameraX, cameraZ = CameraController.X, CameraController.Z
	for index = #bites, 1, -1 do
		local bite = bites[index]
		bite.Age += dt
		local progress = bite.Age / BITE_SECONDS
		if progress >= 1 then
			bites[index] = bites[#bites]
			bites[#bites] = nil
			release(bite.Part)
		else
			local x, z = bite.X, bite.Z
			if bite.Cell then
				local distance = math.max(math.sqrt(x * x + z * z), 0.01)
				local rest = 1 - math.min(BITE_TRAVEL / distance, 1) * progress
				x, z = bite.Cell.X + x * rest, bite.Cell.Z + z * rest
			end
			local radius = bite.Radius * (1 - progress * progress) * perspective
			bite.Part.Size = Parts.discSize(math.max(radius, 0.05), THICKNESS)
			destinations[bite.Part] = CFrame.new(
				cameraX + (x - cameraX) * perspective,
				FLOOR_Y + height - THICKNESS / 2,
				cameraZ + (z - cameraZ) * perspective
			) * FACE_UP
		end
	end
end

local function moveParts()
	if next(destinations) == nil then
		return
	end
	for part, place in destinations do
		table.insert(movedParts, part)
		table.insert(movedPlaces, place)
	end
	Workspace:BulkMoveTo(movedParts, movedPlaces, Enum.BulkMoveMode.FireCFrameChanged)
	table.clear(destinations)
	table.clear(movedParts)
	table.clear(movedPlaces)
end

function FoodViewController.Init(_self: any)
	folder.Parent = Workspace
	FoodController.PelletPlaced:Connect(onPelletPlaced)
	FoodController.PelletEaten:Connect(onPelletEaten)
end

function FoodViewController.Update(_self: any, dt: number)
	if FoodController.Arrived then
		updateRange()
		animateAppearing(dt)
		animateBites(dt)
		moveParts()
	end
end

return FoodViewController
