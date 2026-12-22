--!strict
--[[
	Config.Theme
	The visual identity: a deep-ink dish, an aurora ring around it and vivid gel cells
	with a nucleus that leans where they are heading. Colours only; no external assets.
]]

local rgb = Color3.fromRGB

-- How an arena looks. `Aurora` are the colour stops around the ring: the last one blends
-- back into the first. The first two are also the colours of the mode in the menu.
type Palette = {
	Void: Color3,
	Glow: Color3, -- brightest tone of the glow outside the ring
	FloorEdge: Color3,
	FloorCenter: Color3,
	GridLine: Color3,
	MajorGridLine: Color3,
	Aurora: { Color3 },
}

-- Colours of the teams, by position.
local CORAL, AZURE, AMBER = rgb(255, 86, 104), rgb(74, 138, 255), rgb(255, 196, 57)

-- By the Id of the mode (Config.Modes).
local ARENAS: { [string]: Palette } = {
	Classic = {
		Void = rgb(6, 8, 18),
		Glow = rgb(27, 32, 78),
		FloorEdge = rgb(15, 19, 42),
		FloorCenter = rgb(25, 32, 68),
		GridLine = rgb(34, 42, 84),
		MajorGridLine = rgb(47, 58, 114),
		Aurora = {
			rgb(38, 214, 226),
			rgb(66, 118, 255),
			rgb(148, 84, 240),
			rgb(236, 78, 176),
			rgb(148, 84, 240),
			rgb(66, 118, 255),
		},
	},
	Teams = {
		Void = rgb(8, 8, 14),
		Glow = rgb(44, 40, 70),
		FloorEdge = rgb(20, 20, 34),
		FloorCenter = rgb(36, 36, 58),
		GridLine = rgb(46, 46, 72),
		MajorGridLine = rgb(62, 62, 94),
		Aurora = { CORAL, AMBER, AZURE },
	},
	LastCell = {
		Void = rgb(14, 5, 10),
		Glow = rgb(82, 24, 40),
		FloorEdge = rgb(34, 13, 26),
		FloorCenter = rgb(58, 22, 40),
		GridLine = rgb(76, 30, 50),
		MajorGridLine = rgb(104, 42, 62),
		Aurora = {
			rgb(255, 84, 84),
			rgb(255, 150, 64),
			rgb(255, 84, 84),
			rgb(222, 52, 128),
		},
	},
	Frenzy = {
		Void = rgb(3, 12, 14),
		Glow = rgb(14, 66, 62),
		FloorEdge = rgb(8, 30, 34),
		FloorCenter = rgb(14, 50, 52),
		GridLine = rgb(22, 68, 68),
		MajorGridLine = rgb(32, 92, 88),
		Aurora = {
			rgb(190, 240, 70),
			rgb(44, 222, 160),
			rgb(40, 200, 240),
			rgb(44, 222, 160),
		},
	},
}

return {
	Arenas = ARENAS,
	Teams = { CORAL, AZURE, AMBER },

	-- By position in Config.Rarities.
	Rarities = {
		rgb(158, 174, 208),
		rgb(80, 170, 255),
		rgb(180, 110, 255),
		rgb(255, 180, 50),
		rgb(255, 80, 140),
	},
	-- Two colours for each season of the pass, by its Id.
	Seasons = {
		Abyss = { rgb(40, 226, 200), rgb(38, 104, 232) },
		Cosmos = { rgb(132, 116, 255), rgb(236, 84, 190) },
		Candy = { rgb(255, 120, 170), rgb(255, 188, 110) },
	} :: { [string]: { Color3 } },
	-- The wood and the metal of each chest, by its Id.
	Chests = {
		BronzeChest = { rgb(164, 98, 62), rgb(240, 176, 120) },
		SilverChest = { rgb(86, 104, 152), rgb(214, 226, 248) },
		GoldChest = { rgb(150, 74, 190), rgb(255, 208, 84) },
	} :: { [string]: { Color3 } },
	Sparks = rgb(120, 236, 255),
	Tickets = rgb(255, 122, 196),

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
		Shade = rgb(6, 8, 18), -- behind the menus, around the letters and in the dark tones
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
