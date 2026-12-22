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
local CellId = require(Shared.Simulation.CellId)
local FoodField = require(Shared.Simulation.FoodField)
local Pellets = require(Shared.Simulation.Pellets)

local Canvas = require(script.Parent.Parent.View.Canvas)
local Parts = require(script.Parent.Parent.View.Parts)
local Wear = require(script.Parent.Parent.View.Wear)
local popIn = require(script.Parent.Parent.View.popIn)
local CameraController = require(script.Parent.CameraController)
local CellViewController = require(script.Parent.CellViewController)
local EventController = require(script.Parent.EventController)
local FoodController = require(script.Parent.FoodController)
local WorldController = require(script.Parent.WorldController)

local THEME = Config.Theme
local FLOOR_Y = Config.Arena.FloorY
local FACE_UP = Parts.DISC_TURNS[1]

local APPEAR_SECONDS = 0.35
local BITE_SECONDS = 0.22
local BITE_TRAVEL = 7 -- studs that a pellet goes into the cell while it dissolves
local FLIGHT_GROWTH = 0.7 -- how much bigger thrown mass looks at the top of its flight
local OWN_TINT = 0.5 -- how much of the colour of the thrower thrown mass has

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

local canvas = Canvas.new()
local field = FoodController.Field
local shown: { [number]: Part } = {} -- by pellet
local appearing: { [number]: number } = {} -- by pellet: seconds since it appeared
local tints: { [number]: Color3 } = {} -- by pellet, only for thrown mass
local bites: { Bite } = {}
local flying: { [FoodController.Flight]: Part } = {}
local pool: { Part } = {}

-- Columns and rows of buckets on screen, both ends included. Empty at the start.
local left, right, top, bottom = 0, -1, 0, -1

-- Parts to move in this frame. One that is given back and taken again keeps only its last
-- destination.
local destinations: { [BasePart]: CFrame } = {}

local FoodViewController = {
	Priority = 45,
	Folder = folder,
	Shown = 0, -- pellets being drawn
}

local function takePart(color: Color3, radius: number): Part
	local part = table.remove(pool)
	if part == nil then
		part = Parts.disc("Pellet", color, true);
		(part :: Part).Parent = folder
	end
	local taken = part :: Part
	taken.Color = color
	taken.Size = Parts.discSize(radius)
	return taken
end

local function release(part: Part)
	destinations[part] = Parts.PARKED
	table.insert(pool, part)
end

local function colorOf(pellet: number): Color3
	if Pellets.isThrown(pellet) then
		return tints[pellet] or THEME.Thrown
	end
	local colors = THEME.Food[Pellets.kind(pellet)]
	return colors[pellet % #colors + 1]
end

-- Radius with which a pellet has to be drawn now.
local function radiusOf(pellet: number): number
	local radius = Pellets.radius(pellet)
	local age = appearing[pellet]
	return if age then radius * math.max(popIn(age / APPEAR_SECONDS), 0.05) else radius
end

local function show(pellet: number)
	local part = takePart(colorOf(pellet), radiusOf(pellet))
	local place = CFrame.new(field.X[pellet], FLOOR_Y - Parts.THICKNESS / 2, field.Z[pellet])
	destinations[part] = place * FACE_UP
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

local function onPelletPlaced(pellet: number, landed: boolean)
	local column, row = FoodField.line(field.X[pellet]), FoodField.line(field.Z[pellet])
	if column >= left and column <= right and row >= top and row <= bottom then
		if not landed then
			appearing[pellet] = 0
		end
		show(pellet)
	end
end

local function onPelletEaten(pellet: number, x: number, z: number, cell: WorldController.Cell?)
	local radius = radiusOf(pellet)
	local part = forget(pellet)
	if part == nil then
		if not canvas:Shows(x, z, radius) then
			return
		end
		part = takePart(colorOf(pellet), radius) -- it was still flying
	end
	table.insert(bites, {
		Part = part :: Part,
		Radius = radius,
		Cell = cell,
		X = x - (if cell then cell.X else 0),
		Z = z - (if cell then cell.Z else 0),
		Age = 0,
	})
end

local function onFlightStarted(flight: FoodController.Flight)
	local thrower = WorldController.Contenders[CellId.owner(flight.CellId)]
	local color = if thrower then THEME.Thrown:Lerp(Wear.tint(thrower), OWN_TINT) else THEME.Thrown
	flying[flight] = takePart(color, Config.Food.Thrown.Radius)
end

local function onFlightEnded(flight: FoodController.Flight)
	local part = flying[flight]
	if part then
		flying[flight] = nil
		if flight.Pellet then
			tints[flight.Pellet] = part.Color
		end
		release(part)
	end
end

-- What was there is not there any more: everything is drawn again from the start.
local function clear()
	for pellet, part in shown do
		forget(pellet)
		release(part)
	end
	for _, bite in bites do
		release(bite.Part)
	end
	for _, part in flying do
		release(part)
	end
	for _, known in { bites, flying, tints } :: { any } do
		table.clear(known)
	end
	left, right, top, bottom = 0, -1, 0, -1
end

local function updateRange()
	local x, z = CameraController.X, CameraController.Z
	local halfWidth, halfHeight = CameraController.HalfWidth, CameraController.HalfHeight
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
		shown[pellet].Size = Parts.discSize(radiusOf(pellet))
	end
end

-- Draws a part over every cell, so that it is seen going into them or over them.
local function drawAbove(part: Part, x: number, z: number, radius: number)
	local place, scale = canvas:Locate(x, z, CellViewController.Top)
	part.Size = Parts.discSize(math.max(radius * scale, 0.05))
	destinations[part] = place * FACE_UP
end

local function animateBites(dt: number)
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
			drawAbove(bite.Part, x, z, bite.Radius * (1 - progress * progress))
		end
	end
end

local function animateFlights()
	for flight, part in flying do
		local progress = FoodController:Progress(flight)
		local x = flight.FromX + (flight.X - flight.FromX) * progress
		local z = flight.FromZ + (flight.Z - flight.FromZ) * progress
		local rise = math.sin(math.pi * math.min(flight.Age / FoodController.FLIGHT_SECONDS, 1))
		drawAbove(part, x, z, Config.Food.Thrown.Radius * (1 + FLIGHT_GROWTH * rise))
	end
end

function FoodViewController.Init(_self: any)
	folder.Parent = Workspace
	FoodController.Cleared:Connect(clear)
	FoodController.PelletPlaced:Connect(onPelletPlaced)
	FoodController.PelletEaten:Connect(onPelletEaten)
	FoodController.FlightStarted:Connect(onFlightStarted)
	FoodController.FlightEnded:Connect(onFlightEnded)
end

function FoodViewController.Update(_self: any, dt: number)
	canvas:Begin(CameraController)
	if EventController.Ready then
		updateRange()
		animateAppearing(dt)
		animateBites(dt)
		animateFlights()
	end
	for part, place in destinations do
		canvas:Move(part, place)
	end
	table.clear(destinations)
	canvas:Flush()
end

return FoodViewController
