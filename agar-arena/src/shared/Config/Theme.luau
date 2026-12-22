--!strict
--[[
	Config.Theme
	The visual identity: a deep-ink dish, an aurora ring around it and vivid gel cells
	with a nucleus that leans where they are heading. Colours only; no external assets.
]]

local rgb = Color3.fromRGB

return {
	Arena = {
		Void = rgb(6, 8, 18),
		Glow = rgb(27, 32, 78), -- brightest tone of the glow outside the ring
		FloorEdge = rgb(15, 19, 42),
		FloorCenter = rgb(25, 32, 68),
		GridLine = rgb(34, 42, 84),
		MajorGridLine = rgb(47, 58, 114),
		-- Colour stops around the ring; the last one blends back into the first.
		Aurora = {
			rgb(38, 214, 226),
			rgb(66, 118, 255),
			rgb(148, 84, 240),
			rgb(236, 78, 176),
			rgb(148, 84, 240),
			rgb(66, 118, 255),
		},
	},

	-- Player colours, assigned by the server so that servers stay balanced.
	Cells = {
		rgb(255, 86, 104), -- coral
		rgb(43, 200, 245), -- cyan
		rgb(255, 196, 57), -- amber
		rgb(157, 98, 255), -- violet
		rgb(61, 220, 132), -- emerald
		rgb(255, 133, 56), -- mandarin
		rgb(74, 138, 255), -- azure
		rgb(242, 88, 206), -- magenta
		rgb(182, 227, 59), -- lime
		rgb(31, 214, 184), -- teal
		rgb(255, 122, 168), -- rose
		rgb(122, 107, 255), -- indigo
	},

	-- Food, one list of colours for each of Config.Food.Kinds: the colour tells how much a
	-- pellet feeds.
	Food = {
		{ rgb(94, 220, 255), rgb(112, 152, 255), rgb(172, 128, 255) },
		{ rgb(255, 122, 196), rgb(88, 236, 168) },
		{ rgb(255, 206, 84) },
	},
	Thrown = rgb(255, 244, 214), -- thrown mass; towards the colour of whoever throws it

	Crystal = {
		Outer = rgb(120, 236, 255),
		Inner = rgb(226, 252, 255),
		Heart = rgb(70, 120, 214),
	},
	Whirlpool = {
		Eye = rgb(3, 4, 10),
		Edge = rgb(44, 32, 104),
		Arm = rgb(120, 92, 255),
		ArmTip = rgb(236, 78, 176),
	},
	Crown = rgb(255, 205, 76),
	Jewel = rgb(255, 92, 122),

	-- Proportions of a cell, as fractions of its radius.
	CellStyle = {
		Halo = 1.17,
		HaloTransparency = 0.83,
		OwnHaloTransparency = 0.66, -- the player's own cells stand out a little
		Body = 0.9, -- the ring left outside the body is the membrane
		MembraneShade = 0.38, -- how much the membrane is darkened
		Core = 0.36,
		CoreTint = 0.42, -- how much the nucleus is lightened
		CoreLean = 0.24, -- how far the nucleus leans at full speed
		Gloss = 0.15,
		GlossOffset = 0.5,
		GlossTransparency = 0.45,
		Shield = 1.16, -- the ring around a protected cell
		ShieldTransparency = 0.35,
		NameOffset = 1.15, -- where the name begins, under the cell
	},

	Ui = {
		Text = rgb(244, 246, 255),
		MutedText = rgb(154, 166, 214),
		Panel = rgb(14, 18, 40),
		PanelTransparency = 0.25,
		Outline = rgb(74, 88, 160),
		AccentStart = rgb(38, 214, 226),
		AccentEnd = rgb(148, 84, 240),
		AccentText = rgb(8, 11, 26),
		Gold = rgb(255, 205, 76),
		Danger = rgb(255, 96, 112),
		Positive = rgb(96, 232, 156),
	},

	Fonts = {
		Display = Enum.Font.GothamBlack,
		Strong = Enum.Font.GothamBold,
		Body = Enum.Font.GothamMedium,
		Mono = Enum.Font.Code,
	},
}
