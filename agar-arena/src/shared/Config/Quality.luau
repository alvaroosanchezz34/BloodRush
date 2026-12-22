--!strict
--[[
	Config.Quality
	How much detail is drawn. With the automatic setting it goes down when the device
	cannot keep up and comes back later. It never changes what a player can see: only how
	it looks.
]]

return {
	-- From the simplest to the richest.
	Levels = {
		{ Discs = 1, Detail = 34, Pattern = 46, Particles = 0.3, Bloom = false },
		{ Discs = 2, Detail = 20, Pattern = 26, Particles = 0.7, Bloom = true },
		{ Discs = 3, Detail = 12, Pattern = 16, Particles = 1, Bloom = true },
	},
	-- Discs:     how many form each big circle (see Parts); more of them look rounder.
	-- Detail:    pixels of radius that a cell needs to be drawn with nucleus and shine.
	-- Pattern:   the same for the pattern of its skin.
	-- Particles: fraction of the particles of each effect.

	Automatic = {
		Start = 3, -- level
		SlowFps = 42, -- below this for SlowSeconds, one level down
		SlowSeconds = 3,
		FastFps = 57, -- above this for FastSeconds, one level up
		FastSeconds = 25, -- each time that it has to go down again, this wait doubles
	},

	-- Names are only drawn on cells with at least this radius, in pixels.
	NamePixels = 15,
}
