--!strict
--[[
	Canvas
	Everything that has to move on one frame, moved with a single engine call.

	The camera has perspective: something higher than the playing surface looks bigger and
	farther from the centre of the screen. A canvas knows where the camera is and gives the
	place and the scale that make a shape appear exactly where the simulation says it is,
	whatever its height.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local Parts = require(script.Parent.Parts)

local FLOOR_Y = Config.Arena.FloorY
local DEPTH = Parts.THICKNESS / 2

-- Two layers this close can still be told apart by the depth buffer. It grows with the
-- square of the distance to the camera.
local MIN_STEP = 0.02
local STEP_PER_SQUARE_STUD = 2.4e-7

local Canvas = {}
Canvas.__index = Canvas

export type Canvas = typeof(setmetatable(
	{} :: {
		CameraX: number,
		CameraZ: number,
		Altitude: number,
		HalfWidth: number,
		HalfHeight: number,
		PixelsPerStud: number,
		Step: number, -- distance between layers
		_parts: { BasePart },
		_places: { CFrame },
	},
	Canvas
))

function Canvas.new(): Canvas
	return setmetatable({
		CameraX = 0,
		CameraZ = 0,
		Altitude = 1,
		HalfWidth = 1,
		HalfHeight = 1,
		PixelsPerStud = 1,
		Step = MIN_STEP,
		_parts = {},
		_places = {},
	}, Canvas)
end

-- Call it at the start of every frame. `view` is CameraController.
function Canvas.Begin(self: Canvas, view: any)
	self.CameraX, self.CameraZ, self.Altitude = view.X, view.Z, view.Altitude
	self.HalfWidth, self.HalfHeight = view.HalfWidth, view.HalfHeight
	self.PixelsPerStud = view.PixelsPerStud
	self.Step = math.max(MIN_STEP, view.Altitude * view.Altitude * STEP_PER_SQUARE_STUD)
end

-- True when a circle is on the screen.
function Canvas.Shows(self: Canvas, x: number, z: number, radius: number): boolean
	return math.abs(x - self.CameraX) < self.HalfWidth + radius
		and math.abs(z - self.CameraZ) < self.HalfHeight + radius
end

-- Place for something that has to be seen at (x, z) with its upper face `height` studs over
-- the playing surface, and the factor by which its size has to be multiplied.
function Canvas.Locate(self: Canvas, x: number, z: number, height: number): (CFrame, number)
	local scale = 1 - height / self.Altitude
	return CFrame.new(
		self.CameraX + (x - self.CameraX) * scale,
		FLOOR_Y + height - DEPTH,
		self.CameraZ + (z - self.CameraZ) * scale
	),
		scale
end

function Canvas.Move(self: Canvas, part: BasePart, place: CFrame)
	table.insert(self._parts, part)
	table.insert(self._places, place)
end

-- Moves everything. Call it at the end of every frame.
function Canvas.Flush(self: Canvas)
	if #self._parts > 0 then
		Workspace:BulkMoveTo(self._parts, self._places, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(self._parts)
		table.clear(self._places)
	end
end

return Canvas
