--!strict
--[[
	Config.Trails
	What the biggest cell of a player leaves behind while it moves: marks (Config.Glyphs)
	that shrink until they disappear. They are under every cell and hide nothing.
]]

local Unlock = require(script.Parent.Unlock)

export type Trail = {
	Id: string, -- saved with the progress of the player: never change it
	Rarity: number, -- in Config.Rarities
	Unlock: Unlock.Unlock,
	Glyph: string,
	Colors: { Color3 }, -- one after another; without any, the colour of the cell
	Size: number, -- of a new mark, as a fraction of the radius of the cell
	Gap: number, -- how far the cell goes between two marks, as a fraction of their size
	Seconds: number, -- until a mark disappears
	Spread: number, -- how far from the middle they fall, as a fraction of the radius
	Spin: number, -- degrees per second
}

type Shape = { Size: number, Gap: number, Seconds: number, Spread: number, Spin: number }

local rgb = Color3.fromRGB
local level, gacha, pass, pack, cup, CHEST =
	Unlock.level, Unlock.gacha, Unlock.pass, Unlock.pack, Unlock.cup, Unlock.CHEST

local function trail(
	id: string,
	rarity: number,
	unlock: Unlock.Unlock,
	glyph: string,
	colors: { Color3 },
	shape: Shape
): Trail
	return {
		Id = id,
		Rarity = rarity,
		Unlock = unlock,
		Glyph = glyph,
		Colors = colors,
		Size = shape.Size,
		Gap = shape.Gap,
		Seconds = shape.Seconds,
		Spread = shape.Spread,
		Spin = shape.Spin,
	}
end

-- Dense and in the middle, or a few marks here and there.
local STREAM: Shape = { Size = 0.5, Gap = 0.55, Seconds = 0.9, Spread = 0, Spin = 0 }
local SCATTER: Shape = { Size = 0.34, Gap = 1.1, Seconds = 1.1, Spread = 0.6, Spin = 60 }

local LIST: { Trail } = {
	-- Earned with the level ------------------------------------------------------
	trail("Wake", 1, level(7), "Drop", {}, { Size = 0.3, Gap = 1, Seconds = 0.9, Spread = 0.5, Spin = 0 }),

	-- Chests, and the offers of the shop -----------------------------------------
	trail("Twinkles", 1, CHEST, "Twinkle", { rgb(255, 240, 170), rgb(255, 255, 255) }, SCATTER),
	trail("Fizz", 1, CHEST, "Bubble", { rgb(150, 226, 255), rgb(196, 240, 255) }, SCATTER),
	trail("Autumn", 2, CHEST, "Leaf", { rgb(255, 150, 60), rgb(230, 88, 50), rgb(255, 200, 80) }, SCATTER),
	trail("Sweethearts", 2, CHEST, "Heart", { rgb(255, 96, 140), rgb(255, 160, 190) }, SCATTER),
	trail(
		"Embers",
		2,
		CHEST,
		"Spark",
		{ rgb(255, 214, 96), rgb(255, 140, 48), rgb(240, 72, 44) },
		{ Size = 0.26, Gap = 0.9, Seconds = 1, Spread = 0.6, Spin = 90 }
	),
	trail("Blossom", 3, CHEST, "Petal", { rgb(255, 176, 208), rgb(255, 214, 230), rgb(255, 146, 188) }, SCATTER),
	trail("Snowfall", 3, CHEST, "Snow", { rgb(255, 255, 255), rgb(188, 228, 255) }, SCATTER),
	trail(
		"Inferno",
		4,
		CHEST,
		"Drop",
		{ rgb(255, 236, 140), rgb(255, 178, 56), rgb(255, 104, 40), rgb(210, 44, 50) },
		{ Size = 0.72, Gap = 0.36, Seconds = 0.9, Spread = 0.2, Spin = 0 }
	),
	trail("Rainbow", 4, CHEST, "Drop", {
		rgb(255, 92, 110),
		rgb(255, 160, 62),
		rgb(255, 226, 84),
		rgb(84, 226, 128),
		rgb(64, 180, 255),
		rgb(150, 110, 255),
	}, STREAM),
	trail("Aurora", 5, CHEST, "Drop", {
		rgb(38, 214, 226),
		rgb(66, 118, 255),
		rgb(148, 84, 240),
		rgb(236, 78, 176),
		rgb(148, 84, 240),
		rgb(66, 118, 255),
	}, { Size = 0.95, Gap = 0.26, Seconds = 1.1, Spread = 0.08, Spin = 0 }),

	-- Gachapon -------------------------------------------------------------------
	trail("Pawprints", 2, gacha(1), "Paw", {}, { Size = 0.36, Gap = 1.3, Seconds = 1.4, Spread = 0.5, Spin = 0 }),
	trail(
		"Popcorn",
		2,
		gacha(2),
		"Popcorn",
		{ rgb(255, 244, 206), rgb(255, 224, 130) },
		{ Size = 0.36, Gap = 1.1, Seconds = 1.2, Spread = 0.6, Spin = 80 }
	),
	trail(
		"Spirits",
		3,
		gacha(3),
		"Ghost",
		{ rgb(255, 255, 255), rgb(206, 196, 255) },
		{ Size = 0.4, Gap = 1.3, Seconds = 1.2, Spread = 0.55, Spin = 0 }
	),
	trail(
		"Pixels",
		2,
		gacha(4),
		"Pixel",
		{ rgb(64, 226, 164), rgb(110, 246, 255), rgb(255, 240, 96) },
		{ Size = 0.24, Gap = 0.9, Seconds = 0.9, Spread = 0.7, Spin = 0 }
	),

	-- Pass -----------------------------------------------------------------------
	trail(
		"Shoal",
		2,
		pass(1),
		"Fish",
		{ rgb(255, 150, 70), rgb(96, 214, 255), rgb(255, 222, 90) },
		{ Size = 0.4, Gap = 1.2, Seconds = 1.2, Spread = 0.6, Spin = 0 }
	),
	trail(
		"Foam",
		3,
		pass(1),
		"Bubble",
		{ rgb(240, 252, 255), rgb(150, 236, 246), rgb(96, 206, 236) },
		{ Size = 0.42, Gap = 0.5, Seconds = 1, Spread = 0.5, Spin = 0 }
	),
	trail(
		"Stardust",
		2,
		pass(2),
		"Star",
		{ rgb(255, 226, 120), rgb(196, 208, 255), rgb(255, 255, 255) },
		{ Size = 0.26, Gap = 0.9, Seconds = 1.1, Spread = 0.65, Spin = 100 }
	),
	trail(
		"Comet",
		4,
		pass(2),
		"Drop",
		{ rgb(255, 255, 255), rgb(150, 236, 255), rgb(84, 160, 255), rgb(98, 92, 240) },
		{ Size = 0.85, Gap = 0.28, Seconds = 1, Spread = 0.05, Spin = 0 }
	),
	trail(
		"Sprinkles",
		2,
		pass(3),
		"Pixel",
		{ rgb(255, 120, 180), rgb(110, 226, 255), rgb(255, 240, 120), rgb(150, 250, 170), rgb(255, 255, 255) },
		{ Size = 0.2, Gap = 0.8, Seconds = 1, Spread = 0.75, Spin = 140 }
	),
	trail(
		"Candies",
		3,
		pass(3),
		"Candy",
		{ rgb(236, 60, 92), rgb(96, 196, 255), rgb(255, 196, 66), rgb(178, 112, 255) },
		SCATTER
	),

	-- Packs ----------------------------------------------------------------------
	trail(
		"Laser",
		4,
		pack(1),
		"Pixel",
		{ rgb(60, 255, 226), rgb(255, 56, 196) },
		{ Size = 0.34, Gap = 0.55, Seconds = 0.8, Spread = 0, Spin = 180 }
	),
	trail(
		"Coins",
		4,
		pack(2),
		"Coin",
		{ rgb(255, 200, 60) },
		{ Size = 0.36, Gap = 1, Seconds = 1.2, Spread = 0.55, Spin = 120 }
	),
	trail(
		"Smoke",
		4,
		pack(3),
		"Drop",
		{ rgb(86, 90, 118), rgb(58, 60, 84), rgb(122, 126, 154) },
		{ Size = 0.7, Gap = 0.4, Seconds = 1.1, Spread = 0.35, Spin = 0 }
	),

	-- The weekly cup -------------------------------------------------------------
	trail(
		"Medals",
		4,
		cup(10),
		"Medal",
		{ rgb(255, 205, 76), rgb(214, 226, 248), rgb(240, 166, 104) },
		{ Size = 0.42, Gap = 1.1, Seconds = 1.3, Spread = 0.55, Spin = 0 }
	),
}

return LIST
