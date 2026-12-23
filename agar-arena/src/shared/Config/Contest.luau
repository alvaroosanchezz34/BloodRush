--!strict
--[[
	Config.Contest
	The ranking, the crown and what every life is worth.
]]

return {
	Ranking = {
		Seconds = 1, -- between two updates
		Places = 10, -- shown to everybody
	},

	-- The crown belongs to the biggest player. Everybody can see where the king is.
	King = {
		MinMass = 250, -- needed to wear it
		Margin = 1.05, -- how many times bigger than the king somebody has to be to take it
	},

	-- Experience earned in one life, given when it ends.
	Experience = {
		PerMass = 0.1, -- won, from the one at the start to the biggest one
		PerPlayer = 10, -- for each player absorbed completely
		PerWild = 5, -- the same, for each wild cell
		PerSecond = 0.1, -- alive
		PerKingSecond = 0.6, -- wearing the crown
		Dethroned = 30, -- for absorbing the king
	},
	-- Absorbing the same player counts this many times, and then once more every so many
	-- seconds, also in another life: a friend who lets themselves be absorbed again and again
	-- is not a merit. Those of the own group never count.
	SamePlayer = { Times = 3, Seconds = 120 },

	-- Experience needed to go from one level to the next: First, First + Step, ...
	Levels = {
		First = 60,
		Step = 35,
		Max = 99,
	},
}
