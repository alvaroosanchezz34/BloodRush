--!strict
--[[
	Config.Arena
	Geometry of the circular arena, centred on the world origin. Distances in studs.
]]

return {
	-- Playable radius. Cells always stay completely inside this circle.
	Radius = 600,

	-- World height of the playing surface, where the food lies. It sits above Y = 0 so that
	-- the baseplate of a default Studio template stays hidden under the arena.
	FloorY = 50,

	Grid = {
		Spacing = 25,
		MajorEvery = 4, -- every Nth line is a major line
		LineWidth = 0.32,
		MajorLineWidth = 0.6,
	},

	Border = {
		Width = 6,
		Segments = 240, -- must be even: neighbours alternate height to avoid flicker
	},

	-- Tone steps from the edge to the centre: a hint of depth and of position. With enough
	-- of them each step is too faint to be noticed as an edge.
	Bands = 10,
}
