--!strict
--[[
	CellMath
	Formulas that turn mass into size and speed. Used by the server (rules), by the client
	(prediction, drawing) and by the camera (zoom), so they can never disagree.
]]

local Config = require(script.Parent.Parent.Config)

local CELL = Config.Cell

local CellMath = {}

function CellMath.radius(mass: number): number
	return CELL.RadiusScale * math.sqrt(mass)
end

function CellMath.maxSpeed(mass: number): number
	return math.max(CELL.MinSpeed, CELL.BaseSpeed * (mass / CELL.StartMass) ^ -CELL.SpeedExponent)
end

return CellMath
