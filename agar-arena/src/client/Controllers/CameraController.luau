--!strict
--[[
	CameraController
	The top-down camera. While the player has a cell it follows it and zooms out as the
	cell grows; otherwise it drifts slowly over the arena behind the menu.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local CameraMath = require(script.Parent.Parent.View.CameraMath)
local WorldController = require(script.Parent.WorldController)

local CAMERA = Config.Camera
local MENU = CAMERA.Menu
local GLIDE_RATE = 1.5 -- how quickly the camera returns to the menu orbit (1 / seconds)

local CameraController = {
	Priority = 30,
	X = MENU.OrbitRadius,
	Z = 0,
	Altitude = 1, -- over the floor
	_viewHeight = MENU.ViewHeight,
	_target = nil :: WorldController.Cell?,
	_orbitTime = 0,
}

-- Fraction of the remaining distance to cover in this frame, whatever the frame rate.
local function blend(rate: number, dt: number): number
	return 1 - math.exp(-rate * dt)
end

function CameraController._follow(self: any, cell: WorldController.Cell, dt: number)
	local viewHeight = CameraMath.viewHeight(cell.Radius)
	if self._target ~= cell then
		-- A new cell: cut to it, zoomed out, and come closer from there.
		self._target = cell
		self.X, self.Z = cell.X, cell.Z
		self._viewHeight = viewHeight * CAMERA.SpawnZoomOut
	end
	local move = blend(CAMERA.FollowRate, dt)
	self.X += (cell.X - self.X) * move
	self.Z += (cell.Z - self.Z) * move
	self._viewHeight += (viewHeight - self._viewHeight) * blend(CAMERA.ZoomRate, dt)
end

function CameraController._orbit(self: any, dt: number)
	self._target = nil
	self._orbitTime += dt
	local angle = 2 * math.pi * self._orbitTime / MENU.OrbitSeconds
	local move = blend(GLIDE_RATE, dt)
	self.X += (MENU.OrbitRadius * math.cos(angle) - self.X) * move
	self.Z += (MENU.OrbitRadius * math.sin(angle) - self.Z) * move
	self._viewHeight += (MENU.ViewHeight - self._viewHeight) * move
end

function CameraController.Update(self: any, dt: number)
	local own = WorldController.Own
	if own then
		self:_follow(own, dt)
	else
		self:_orbit(dt)
	end

	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local screen = camera.ViewportSize
	local aspect = if screen.Y > 1 then screen.X / screen.Y else CAMERA.ReferenceAspect
	self.Altitude = CameraMath.altitude(self._viewHeight, aspect)

	-- The default camera scripts may change these when they load.
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	camera.FieldOfView = CAMERA.FieldOfView
	camera.CFrame = CameraMath.cframe(self.X, self.Z, self.Altitude)
	camera.Focus = CFrame.new(self.X, Config.Arena.FloorY, self.Z)
end

return CameraController
