--!strict
--[[
	CameraController
	The top-down camera. While the player has cells it follows them and shows more as they
	grow or divide; otherwise it watches whoever the server chooses, or drifts slowly over
	an empty arena.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Sight = require(Shared.Simulation.Sight)

local CameraMath = require(script.Parent.Parent.View.CameraMath)
local WorldController = require(script.Parent.WorldController)

local CAMERA = Config.Camera
local MENU = CAMERA.Menu
local SHAKE_FADE = 7 -- 1 / seconds

local CameraController = {
	Priority = 30,
	X = MENU.OrbitRadius,
	Z = 0,
	Altitude = 1, -- over the playing surface
	-- Studs from the centre to the edges of the screen, on the playing surface.
	HalfWidth = 1,
	HalfHeight = 1,
	PixelsPerStud = 1, -- on the playing surface
	_x = MENU.OrbitRadius, -- without the shaking
	_z = 0,
	_viewHeight = MENU.ViewHeight,
	_life = 0, -- the one that is being followed
	_orbitTime = 0,
	_shake = 0, -- studs
	_shakeTime = 0,
}

local watched: { any } = {} -- reused on every frame

-- Fraction of the remaining distance to cover in this frame, whatever the frame rate.
local function blend(rate: number, dt: number): number
	return 1 - math.exp(-rate * dt)
end

function CameraController._approach(self: any, x: number, z: number, viewHeight: number, move: number, zoom: number)
	self._x += (x - self._x) * move
	self._z += (z - self._z) * move
	self._viewHeight += (viewHeight - self._viewHeight) * zoom
end

function CameraController._follow(self: any, dt: number)
	local x, z, viewHeight = Sight.of(WorldController.OwnCells :: any)
	if self._life ~= WorldController.Life then
		-- A new life: cut to it, zoomed out, and come closer from there.
		self._life = WorldController.Life
		self._x, self._z = x, z
		self._viewHeight = viewHeight * CAMERA.SpawnZoomOut
	end
	self:_approach(x, z, viewHeight, blend(CAMERA.FollowRate, dt), blend(CAMERA.ZoomRate, dt))
end

function CameraController._watch(self: any, dt: number)
	table.clear(watched)
	for _, cell in WorldController.Cells do
		if cell.Owner == WorldController.Followed then
			table.insert(watched, cell)
		end
	end
	local x, z, viewHeight = Sight.of(watched)
	viewHeight = Sight.watching(viewHeight)
	if #watched == 0 then
		self._orbitTime += dt
		local angle = 2 * math.pi * self._orbitTime / MENU.OrbitSeconds
		x, z = MENU.OrbitRadius * math.cos(angle), MENU.OrbitRadius * math.sin(angle)
	end
	local move = blend(MENU.FollowRate, dt)
	self:_approach(x, z, viewHeight, move, move)
end

-- Moves the camera for a moment, as if something had hit it. `strength` is in studs.
function CameraController.Shake(self: any, strength: number)
	self._shake = math.max(self._shake, strength)
end

function CameraController.Update(self: any, dt: number)
	if WorldController.Playing and next(WorldController.OwnCells) then
		self:_follow(dt)
	else
		self:_watch(dt)
	end

	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local screen = camera.ViewportSize
	local aspect = if screen.Y > 1 then screen.X / screen.Y else CAMERA.ReferenceAspect
	self.Altitude = CameraMath.altitude(self._viewHeight, aspect)
	self.HalfHeight = CameraMath.visibleHeight(self.Altitude) / 2
	self.HalfWidth = self.HalfHeight * aspect
	self.PixelsPerStud = screen.Y / (2 * self.HalfHeight)

	self._shake *= math.exp(-SHAKE_FADE * dt)
	self._shakeTime += dt
	self.X = self._x + self._shake * math.sin(self._shakeTime * 43)
	self.Z = self._z + self._shake * math.sin(self._shakeTime * 51 + 1)
	-- The default camera scripts may change these when they load.
	if camera.CameraType ~= Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Scriptable
	end
	camera.FieldOfView = CAMERA.FieldOfView
	camera.CFrame = CameraMath.cframe(self.X, self.Z, self.Altitude)
	camera.Focus = CFrame.new(self.X, Config.Arena.FloorY, self.Z)
end

return CameraController
