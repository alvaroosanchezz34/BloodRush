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
local Crystals = require(Shared.Simulation.Crystals)
local FoodField = require(Shared.Simulation.FoodField)
local Ground = require(Shared.Simulation.Ground)
local Sight = require(Shared.Simulation.Sight)
local Whirlpools = require(Shared.Simulation.Whirlpools)

local SPAWN = Config.Cell.Spawn
local FOOD = Config.Food
local CRYSTALS = Config.Hazards.Crystals
local WHIRLPOOL_RADIUS = Config.Hazards.Whirlpools.Radius

-- Crystals are harmless for a new cell, but it should not appear under one.
local CRYSTAL_DISTANCE = 10
-- A crystal does not grow on top of anybody.
local CRYSTAL_CLEAR_DISTANCE = 20

export type Surroundings = {
	Ground: Ground.Ground,
	Tick: number,
	Cells: { Sight.Circle },
	Crystals: Crystals.Crystals,
	[any]: any,
}

local SpawnPlanner = {}

local nearby: { number } = {} -- reused in every search

local function randomPoint(maxDistance: number, random: () -> number): (number, number)
	-- The square root spreads points evenly over the circle; without it they would pile up
	-- around the centre.
	local distance = maxDistance * math.sqrt(random())
	local angle = 2 * math.pi * random()
	return distance * math.cos(angle), distance * math.sin(angle)
end

local function gap(x: number, z: number, otherX: number, otherZ: number, radii: number): number
	return math.sqrt((otherX - x) ^ 2 + (otherZ - z) ^ 2) - radii
end

-- Tries random places and returns the first one with at least `wanted` of clearance. In a
-- crowded arena, the roomiest of those tried.
local function choose(
	maxDistance: number,
	wanted: number,
	random: () -> number,
	clearance: (x: number, z: number) -> number
): (number, number)
	local bestX, bestZ, best = 0, 0, -math.huge
	for _ = 1, SPAWN.Attempts do
		local x, z = randomPoint(maxDistance, random)
		local found = clearance(x, z)
		if found > best then
			bestX, bestZ, best = x, z, found
			if best >= wanted then
				break
			end
		end
	end
	return bestX, bestZ
end

-- Gap between a circle at (x, z) and the closest cell or whirlpool. Negative when they
-- overlap.
function SpawnPlanner.clearance(around: Surroundings, x: number, z: number, radius: number): number
	local clearance = math.huge
	for _, cell in around.Cells do
		clearance = math.min(clearance, gap(x, z, cell.X, cell.Z, cell.Radius + radius))
	end
	for index = 1, Whirlpools.count(around.Ground) do
		local whirlpoolX, whirlpoolZ = Whirlpools.place(around.Ground, index, around.Tick)
		clearance = math.min(clearance, gap(x, z, whirlpoolX, whirlpoolZ, WHIRLPOOL_RADIUS + radius))
	end
	return clearance
end

local function crystalGap(crystals: Crystals.Crystals, x: number, z: number, except: number?): number
	local closest = math.huge
	for index = 1, Crystals.COUNT do
		if index ~= except and crystals:IsStanding(index) then
			local crystalX, crystalZ = crystals:Destination(index)
			closest = math.min(closest, gap(x, z, crystalX, crystalZ, 0))
		end
	end
	return closest
end

-- How far from the centre something can be, `margin` studs away from the border.
local function limitOf(around: Surroundings, margin: number): number
	return math.max(around.Ground:RadiusAt(around.Tick) - margin, 0)
end

-- Place for a new cell of this radius.
function SpawnPlanner.forCell(around: Surroundings, radius: number, random: () -> number): (number, number)
	local wanted = SPAWN.ClearDistance
	local function clearance(x: number, z: number): number
		local toCrystal = crystalGap(around.Crystals, x, z) - CRYSTALS.Radius - radius - CRYSTAL_DISTANCE
		return math.min(SpawnPlanner.clearance(around, x, z, radius), wanted + toCrystal)
	end
	return choose(limitOf(around, SPAWN.BorderMargin + radius), wanted, random, clearance)
end

-- Place for a crystal, far from the others.
function SpawnPlanner.forCrystal(around: Surroundings, index: number, random: () -> number): (number, number)
	local wanted = CRYSTALS.Gap
	local function clearance(x: number, z: number): number
		local toOthers = SpawnPlanner.clearance(around, x, z, CRYSTALS.Radius) - CRYSTAL_CLEAR_DISTANCE
		return math.min(crystalGap(around.Crystals, x, z, index), wanted + toOthers)
	end
	return Position.quantize(choose(limitOf(around, CRYSTALS.BorderMargin), wanted, random, clearance))
end

-- Place for a pellet in an arena of this radius, not too close to the others: they would
-- look like one.
function SpawnPlanner.forPellet(food: FoodField.FoodField, radius: number, random: () -> number): (number, number)
	local x, z = 0, 0
	for _ = 1, FOOD.Attempts do
		x, z = Position.quantize(randomPoint(math.max(radius - FOOD.BorderMargin, 0), random))
		if food:Find(x, z, FOOD.MinGap, nearby) == 0 then
			break
		end
	end
	return x, z
end

return SpawnPlanner
