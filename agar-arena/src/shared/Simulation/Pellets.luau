--!strict
--[[
	Pellets
	What each pellet is. It depends only on its number, so it never has to be sent and every
	arena keeps the same proportion of each kind, even those that use only a part of them.
	The numbers after the food belong to the thrown mass.
]]

local Config = require(script.Parent.Parent.Config)

local FOOD = Config.Food

local Pellets = {
	COUNT = FOOD.Count + FOOD.Thrown.Max,
	THROWN_KIND = #FOOD.Kinds + 1,
}

local kindOf: { number } = table.create(Pellets.COUNT, Pellets.THROWN_KIND)
local orderOf: { number } = table.create(Pellets.COUNT, 0) -- among those of its kind, up to 1
do
	local first, share = 1, 0
	for kind, data in FOOD.Kinds do
		share += data.Share
		local last = math.round(share * FOOD.Count)
		for pellet = first, last do
			kindOf[pellet] = kind
			orderOf[pellet] = (pellet - first + 1) / (last - first + 1)
		end
		first = last + 1
	end
end

-- Position in Config.Food.Kinds, or THROWN_KIND.
function Pellets.kind(pellet: number): number
	return kindOf[pellet]
end

function Pellets.isThrown(pellet: number): boolean
	return pellet > FOOD.Count
end

-- Whether an arena that only has this share of the food uses this pellet.
function Pellets.isUsed(pellet: number, share: number): boolean
	return orderOf[pellet] <= share + 1e-6
end

function Pellets.mass(pellet: number): number
	local kind = FOOD.Kinds[kindOf[pellet]]
	return if kind then kind.Mass else FOOD.Thrown.Mass
end

function Pellets.radius(pellet: number): number
	local kind = FOOD.Kinds[kindOf[pellet]]
	return if kind then kind.Radius else FOOD.Thrown.Radius
end

return Pellets
