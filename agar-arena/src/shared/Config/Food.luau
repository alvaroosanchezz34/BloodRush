--!strict
--[[
	Config.Food
	The pellets that cells eat to grow. There is always the same number of them: one that
	is eaten appears again somewhere else. On top of those there is the thrown mass, which
	only exists until somebody eats it.
]]

return {
	Count = 1250,

	-- `Share` is the fraction of all the pellets that are of each kind. Radius in studs.
	Kinds = {
		{ Share = 0.72, Mass = 1, Radius = 0.9 },
		{ Share = 0.22, Mass = 2, Radius = 1.25 },
		{ Share = 0.06, Mass = 5, Radius = 1.8 },
	},

	-- Mass thrown by players, crystals and whirlpools.
	Thrown = {
		Max = 240, -- in the arena at once; one more takes the place of the oldest
		Mass = 10,
		Radius = 2.2,
	},

	-- Where they appear. Distances from the centre of the pellet, in studs.
	MinGap = 4.5, -- wanted distance to the closest pellet
	BorderMargin = 5, -- distance to the border
	Attempts = 8, -- random places tried before accepting a smaller gap
}
