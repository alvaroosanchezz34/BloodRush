--!strict
--[[
	SpawnPlanner
	Chooses where a new cell appears: a random point with enough room around it, or the
	roomiest of the points tried when the arena is crowded.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local CellMath = require(ReplicatedStorage.Shared.Simulation.CellMath)
local CellMotion = require(ReplicatedStorage.Shared.Simulation.CellMotion)

local SPAWN = Config.Cell.Spawn
local ARENA_RADIUS = Config.Arena.Radius

local SpawnPlanner = {}

-- Gap between a circle at (x, z) and the closest cell. Negative when they overlap.
function SpawnPlanner.clearance(cells: { CellMotion.Motion }, x: number, z: number, radius: number): number
	local clearance = math.huge
	for _, cell in cells do
		local distance = math.sqrt((cell.X - x) ^ 2 + (cell.Z - z) ^ 2)
		clearance = math.min(clearance, distance - CellMath.radius(cell.Mass) - radius)
	end
	return clearance
end

-- `random` returns a number from 0 to 1.
function SpawnPlanner.find(cells: { CellMotion.Motion }, radius: number, random: () -> number): (number, number)
	local maxDistance = ARENA_RADIUS - SPAWN.BorderMargin - radius
	local bestX, bestZ, bestClearance = 0, 0, -math.huge
	for _ = 1, SPAWN.Attempts do
		-- The square root spreads points evenly over the circle; without it they would
		-- pile up around the centre.
		local distance = maxDistance * math.sqrt(random())
		local angle = 2 * math.pi * random()
		local x, z = distance * math.cos(angle), distance * math.sin(angle)
		local clearance = SpawnPlanner.clearance(cells, x, z, radius)
		if clearance >= SPAWN.ClearDistance then
			return x, z
		end
		if clearance > bestClearance then
			bestX, bestZ, bestClearance = x, z, clearance
		end
	end
	return bestX, bestZ
end

return SpawnPlanner
