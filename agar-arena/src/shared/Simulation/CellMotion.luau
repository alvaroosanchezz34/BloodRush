--!strict
--[[
	CellMotion
	What happens to a cell by itself in one tick: it loses a little mass and moves. This is
	the only place where cells move: the server runs it to decide where everybody is and
	the client runs the same code to predict its own cell, so both reach the same result
	from the same input.

	The arena is a flat circle, therefore only X and Z exist here. States are updated in
	place to avoid creating garbage on every tick.
]]

local Config = require(script.Parent.Parent.Config)
local CellMath = require(script.Parent.CellMath)

local ARENA_RADIUS = Config.Arena.Radius
local RESPONSE = Config.Cell.Response
local START_MASS = Config.Cell.StartMass
local DECAY_RATE = Config.Cell.DecayRate

export type Motion = {
	X: number,
	Z: number,
	VX: number,
	VZ: number,
	Mass: number,
}

local CellMotion = {}

-- Keeps the whole cell inside the arena. Speed along the border is preserved, so a cell
-- that hits it at an angle slides instead of stopping.
function CellMotion.confine(motion: Motion)
	local limit = math.max(ARENA_RADIUS - CellMath.radius(motion.Mass), 0)
	local distance = math.sqrt(motion.X * motion.X + motion.Z * motion.Z)
	if distance <= limit then
		return
	end
	local normalX, normalZ = motion.X / distance, motion.Z / distance
	motion.X = normalX * limit
	motion.Z = normalZ * limit
	local outward = motion.VX * normalX + motion.VZ * normalZ
	if outward > 0 then
		motion.VX -= outward * normalX
		motion.VZ -= outward * normalZ
	end
end

-- `inputX, inputZ` is the wanted direction; its length (0 to 1) is the throttle.
function CellMotion.step(motion: Motion, inputX: number, inputZ: number, dt: number)
	motion.Mass -= math.max(motion.Mass - START_MASS, 0) * DECAY_RATE * dt

	local maxSpeed = CellMath.maxSpeed(motion.Mass)
	local blend = 1 - math.exp(-RESPONSE * dt)
	motion.VX += (inputX * maxSpeed - motion.VX) * blend
	motion.VZ += (inputZ * maxSpeed - motion.VZ) * blend
	motion.X += motion.VX * dt
	motion.Z += motion.VZ * dt
	CellMotion.confine(motion)
end

return CellMotion
