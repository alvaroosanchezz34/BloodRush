--!strict
--[[
	Whirlpools
	Where the whirlpools of an arena are and what they do to a cell. It only depends on the
	tick, so nothing about them is ever sent and the client can predict their pull exactly.
]]

local Config = require(script.Parent.Parent.Config)
local Ground = require(script.Parent.Ground)

local WHIRLPOOLS = Config.Hazards.Whirlpools
local ORBITS = WHIRLPOOLS.Orbits
local RADIUS = WHIRLPOOLS.Radius
local TICK_RATE = Config.Net.TickRate
local CALM = 10 -- studs around the centre where the water turns more and more slowly
local TURN = 2 * math.pi

local Whirlpools = {
	MAX = #ORBITS, -- in any arena
}

-- Places on the last tick that was asked for: all the cells of an arena ask for the same.
local knownGround: Ground.Ground? = nil
local knownTick = -1
local placesX: { number } = table.create(#ORBITS, 0)
local placesZ: { number } = table.create(#ORBITS, 0)

function Whirlpools.count(ground: Ground.Ground): number
	return math.min(ground.Rules.Whirlpools, #ORBITS)
end

function Whirlpools.place(ground: Ground.Ground, index: number, tick: number): (number, number)
	local orbit = ORBITS[index]
	local seconds = tick / TICK_RATE
	local angle = TURN * (orbit.Phase + seconds / orbit.Seconds)
	local distance = orbit.Distance + orbit.Sway * math.sin(TURN * seconds / orbit.SwaySeconds)
	distance *= ground.Rules.Radius / Config.Arena.Radius -- a smaller arena has smaller orbits
	return distance * math.cos(angle), distance * math.sin(angle)
end

-- What the water does at (x, z): the speed at which it drags a cell, the fraction of mass
-- per second that it takes from it and which whirlpool takes it (0 when none does).
function Whirlpools.flow(ground: Ground.Ground, tick: number, x: number, z: number): (number, number, number, number)
	local count = Whirlpools.count(ground)
	if tick ~= knownTick or ground ~= knownGround then
		knownTick, knownGround = tick, ground
		for index = 1, count do
			placesX[index], placesZ[index] = Whirlpools.place(ground, index, tick)
		end
	end

	local flowX, flowZ, drain, drainedBy = 0, 0, 0, 0
	for index = 1, count do
		local dx, dz = placesX[index] - x, placesZ[index] - z
		local squared = dx * dx + dz * dz
		if squared < RADIUS * RADIUS then
			local distance = math.max(math.sqrt(squared), 1e-3)
			local strength = 1 - distance / RADIUS
			-- Never past the centre in one tick: the cell would shake around it.
			local pull = math.min(WHIRLPOOLS.Pull * strength, distance * TICK_RATE)
			local swirl = WHIRLPOOLS.Swirl * strength * math.min(distance / CALM, 1)
			flowX += (dx * pull - dz * swirl) / distance
			flowZ += (dz * pull + dx * swirl) / distance
			local taken = WHIRLPOOLS.Drain * strength * strength
			if taken > drain then
				drain, drainedBy = taken, index
			end
		end
	end
	return flowX, flowZ, drain, drainedBy
end

return Whirlpools
