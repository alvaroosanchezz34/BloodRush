--!strict
--[[
	Pellets
	What each pellet is. It depends only on its number, so it never has to be sent and the
	arena always keeps the same proportion of each kind.
]]

local Config = require(script.Parent.Parent.Config)

local FOOD = Config.Food

local Pellets = {}

local kindOf: { number } = table.create(FOOD.Count, 1)
do
	local first, share = 1, 0
	for kind, data in FOOD.Kinds do
		share += data.Share
		local last = math.round(share * FOOD.Count)
		for pellet = first, last do
			kindOf[pellet] = kind
		end
		first = last + 1
	end
end

-- Position in Config.Food.Kinds.
function Pellets.kind(pellet: number): number
	return kindOf[pellet]
end

function Pellets.mass(pellet: number): number
	return FOOD.Kinds[kindOf[pellet]].Mass
end

return Pellets
