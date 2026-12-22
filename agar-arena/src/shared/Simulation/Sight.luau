--!strict
--[[
	Sight
	How much of the arena a player can see. The camera of the client uses it to know what
	to show and the server to know what to send, so nobody receives the cells that are
	outside their screen.
]]

local Config = require(script.Parent.Parent.Config)
local CellMath = require(script.Parent.CellMath)

local CAMERA = Config.Camera
local START_RADIUS = CellMath.radius(Config.Cell.StartMass)

export type Circle = { X: number, Z: number, Radius: number, [any]: any }

local Sight = {}

-- Centre of a group of cells and the studs that are visible from the top to the bottom of
-- the screen of their player. Bigger cells count more, and dividing shows a wider area.
function Sight.of(cells: { Circle }): (number, number, number)
	local x, z, area, radii = 0, 0, 0, 0
	for _, cell in cells do
		local weight = cell.Radius * cell.Radius
		x += cell.X * weight
		z += cell.Z * weight
		area += weight
		radii += cell.Radius
	end
	if area == 0 then
		return 0, 0, CAMERA.Menu.ViewHeight
	end
	local viewHeight = CAMERA.BaseViewHeight * (radii / START_RADIUS) ^ CAMERA.ZoomExponent
	return x / area, z / area, math.min(viewHeight, CAMERA.MaxViewHeight)
end

-- What is visible for somebody who watches a player that sees `viewHeight` studs.
function Sight.watching(viewHeight: number): number
	return math.min(math.max(viewHeight * CAMERA.Menu.Distance, CAMERA.Menu.ViewHeight), CAMERA.MaxViewHeight)
end

-- True when a circle can be on a screen centred on (x, z), or `margin` studs from it.
function Sight.covers(x: number, z: number, viewHeight: number, margin: number, circle: Circle): boolean
	local reach = circle.Radius + margin
	return math.abs(circle.Z - z) < viewHeight / 2 + reach
		and math.abs(circle.X - x) < viewHeight * CAMERA.ReferenceAspect / 2 + reach
end

return Sight
