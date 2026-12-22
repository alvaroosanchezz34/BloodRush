--!strict
--[[
	CellMath
	Formulas that turn mass into size, speed and strength. Used by the server (rules), by
	the client (prediction, drawing) and by the wild cells, so they can never disagree.
]]

local Config = require(script.Parent.Parent.Config)

local CELL = Config.Cell

local CellMath = {}

function CellMath.radius(mass: number): number
	return CELL.RadiusScale * math.sqrt(mass)
end

-- The opposite: the mass of a cell with this radius.
function CellMath.mass(radius: number): number
	return (radius / CELL.RadiusScale) ^ 2
end

function CellMath.maxSpeed(mass: number): number
	return math.max(CELL.MinSpeed, CELL.BaseSpeed * (mass / CELL.StartMass) ^ -CELL.SpeedExponent)
end

-- True when `mass` is enough to absorb a cell of `other` mass.
function CellMath.outweighs(mass: number, other: number): boolean
	return mass >= other * CELL.Absorb.MassRatio
end

-- How close the centre of a circle has to be to a bigger one to be covered by it.
function CellMath.reach(radius: number, otherRadius: number): number
	return radius - CELL.Absorb.Cover * otherRadius
end

-- Ticks that have to pass after dividing before a cell of this radius can join another.
-- `factor` is the one of the mode (Config.Modes).
function CellMath.mergeTicks(radius: number, factor: number): number
	return math.round((CELL.Merge.Seconds + CELL.Merge.SecondsPerRadius * radius) * factor * Config.Net.TickRate)
end

-- Studs that a half of this radius is launched when a cell divides.
function CellMath.launchDistance(radius: number): number
	return CELL.Split.LaunchDistance + CELL.Split.LaunchPerRadius * radius
end

return CellMath
