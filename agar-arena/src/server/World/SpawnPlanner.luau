--!strict
--[[
	SpawnPlanner
	Chooses where things appear. Every point of the arena is equally likely, as long as
	there is enough room around it. The functions take `random`, which returns a number
	from 0 to 1, so that tests can repeat the same result.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Position = require(Shared.Net.Position)
local CellMath = require(Shared.Simulation.CellMath)
local CellMotion = require(Shared.Simulation.CellMotion)
local FoodField = require(Shared.Simulation.FoodField)

local ARENA_RADIUS = Config.Arena.Radius
local SPAWN = Config.Cell.Spawn
local FOOD = Config.Food

local SpawnPlanner = {}

local nearby: { number } = {} -- reused in every search

local function randomPoint(maxDistance: number, random: () -> number): (number, number)
	-- The square root spreads points evenly over the circle; without it they would pile up
	-- around the centre.
	local distance = maxDistance * math.sqrt(random())
	local angle = 2 * math.pi * random()
	return distance * math.cos(angle), distance * math.sin(angle)
end

-- Gap between a circle at (x, z) and the closest cell. Negative when they overlap.
function SpawnPlanner.clearance(cells: { CellMotion.Motion }, x: number, z: number, radius: number): number
	local clearance = math.huge
	for _, cell in cells do
		local distance = math.sqrt((cell.X - x) ^ 2 + (cell.Z - z) ^ 2)
		clearance = math.min(clearance, distance - CellMath.radius(cell.Mass) - radius)
	end
	return clearance
end

-- Place for a new cell of this radius. In a crowded arena, the roomiest of those tried.
function SpawnPlanner.forCell(cells: { CellMotion.Motion }, radius: number, random: () -> number): (number, number)
	local maxDistance = ARENA_RADIUS - SPAWN.BorderMargin - radius
	local bestX, bestZ, bestClearance = 0, 0, -math.huge
	for _ = 1, SPAWN.Attempts do
		local x, z = randomPoint(maxDistance, random)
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

-- Place for a pellet, not too close to the others: they would look like one.
function SpawnPlanner.forPellet(food: FoodField.FoodField, random: () -> number): (number, number)
	local x, z = 0, 0
	for _ = 1, FOOD.Attempts do
		x, z = Position.quantize(randomPoint(ARENA_RADIUS - FOOD.BorderMargin, random))
		if food:Find(x, z, FOOD.MinGap, nearby) == 0 then
			break
		end
	end
	return x, z
end

return SpawnPlanner
