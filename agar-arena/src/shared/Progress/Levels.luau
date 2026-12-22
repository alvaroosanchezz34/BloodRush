--!strict
--[[
	Levels
	What a life is worth and which level corresponds to the experience of a player.
]]

local Config = require(script.Parent.Parent.Config)

local LEVELS = Config.Contest.Levels
local WORTH = Config.Contest.Experience

-- Everything that is remembered about one life, from appearing to being absorbed.
export type Life = {
	BestMass: number,
	Pellets: number,
	Players: number, -- absorbed completely
	Wild: number, -- the same, wild cells
	Seconds: number,
	KingSeconds: number,
	Dethroned: number, -- times that it absorbed the king
	BestPlace: number, -- 0 when it was never in the ranking
}

local Levels = {}

-- Experience needed to go from this level to the next one.
function Levels.step(level: number): number
	return LEVELS.First + (level - 1) * LEVELS.Step
end

-- The level, the experience earned since it was reached and the experience that it needs.
-- On the last level both numbers are equal.
function Levels.of(experience: number): (number, number, number)
	local level, rest = 1, experience
	while level < LEVELS.Max and rest >= Levels.step(level) do
		rest -= Levels.step(level)
		level += 1
	end
	local needed = Levels.step(level)
	return level, math.min(rest, needed), needed
end

function Levels.worth(life: Life): number
	return math.floor(
		life.BestMass * WORTH.PerMass
			+ life.Players * WORTH.PerPlayer
			+ life.Wild * WORTH.PerWild
			+ life.Seconds * WORTH.PerSecond
			+ life.KingSeconds * WORTH.PerKingSecond
			+ life.Dethroned * WORTH.Dethroned
	)
end

return Levels
