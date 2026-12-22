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
	Mode: number, -- position in Config.Modes
	BestMass: number,
	Pellets: number,
	Players: number, -- absorbed completely
	Wild: number, -- the same, wild cells
	Seconds: number,
	KingSeconds: number,
	Dethroned: number, -- times that it absorbed the king
	BestPlace: number, -- 0 when it was never in the ranking
	-- Only in the modes with rounds, and in the life with which one ends for the player.
	Round: Round?,
}

export type Round = {
	Place: number, -- of the player, or of their team; 1 is the winner
	Prize: number, -- experience
}

local Levels = {}

-- Somebody who has not done anything, or who had no cells when the round ended.
function Levels.emptyLife(mode: number): Life
	return {
		Mode = mode,
		BestMass = 0,
		Pellets = 0,
		Players = 0,
		Wild = 0,
		Seconds = 0,
		KingSeconds = 0,
		Dethroned = 0,
		BestPlace = 0,
	}
end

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

-- Experience of a life. `bonus` is how much more it gives: 0.5 is half again.
function Levels.worth(life: Life, bonus: number): number
	local worth = life.BestMass * WORTH.PerMass
		+ life.Players * WORTH.PerPlayer
		+ life.Wild * WORTH.PerWild
		+ life.Seconds * WORTH.PerSecond
		+ life.KingSeconds * WORTH.PerKingSecond
		+ life.Dethroned * WORTH.Dethroned
	local prize = if life.Round then life.Round.Prize else 0
	return math.floor((worth * Config.Modes[life.Mode].Experience + prize) * (1 + bonus))
end

return Levels
