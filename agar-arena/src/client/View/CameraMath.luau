--!strict
--[[
	CameraMath
	Geometry of the top-down camera. It looks straight down with world X pointing to the
	right of the screen and world Z pointing to the bottom.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local CellMath = require(Shared.Simulation.CellMath)

local CAMERA = Config.Camera
local FLOOR_Y = Config.Arena.FloorY
local START_RADIUS = CellMath.radius(Config.Cell.StartMass)
local HALF_FOV_TANGENT = math.tan(math.rad(CAMERA.FieldOfView) / 2)
local LOOK_DOWN = CFrame.Angles(-math.pi / 2, 0, 0)

local CameraMath = {}

-- Studs visible from top to bottom of the screen for a cell of this radius.
function CameraMath.viewHeight(radius: number): number
	return math.min(CAMERA.BaseViewHeight * (radius / START_RADIUS) ^ CAMERA.ZoomExponent, CAMERA.MaxViewHeight)
end

-- Height above the floor needed to see `viewHeight` studs. On screens wider than the
-- reference the height is reduced, so nobody sees farther to the sides than others.
function CameraMath.altitude(viewHeight: number, aspect: number): number
	return viewHeight * math.min(1, CAMERA.ReferenceAspect / aspect) / (2 * HALF_FOV_TANGENT)
end

-- The opposite: studs visible from top to bottom of the screen from this height.
function CameraMath.visibleHeight(altitude: number): number
	return altitude * 2 * HALF_FOV_TANGENT
end

function CameraMath.cframe(x: number, z: number, altitude: number): CFrame
	return CFrame.new(x, FLOOR_Y + altitude, z) * LOOK_DOWN
end

-- Where a ray coming from the camera meets the floor.
function CameraMath.floorPoint(ray: Ray): (number, number)
	local origin, direction = ray.Origin, ray.Direction
	local distance = (FLOOR_Y - origin.Y) / direction.Y
	return origin.X + direction.X * distance, origin.Z + direction.Z * distance
end

return CameraMath
