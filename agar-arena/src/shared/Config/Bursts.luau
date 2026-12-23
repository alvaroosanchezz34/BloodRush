--!strict
--[[
	Config.Bursts
	What happens on the screen when a player absorbs somebody: marks (Config.Glyphs) that fly
	out of the place, and rings. Without one, drops of the colour of the absorbed cell.
]]

local Unlock = require(script.Parent.Unlock)

export type Burst = {
	Id: string, -- saved with the progress of the player: never change it
	Rarity: number, -- in Config.Rarities
	Unlock: Unlock.Unlock,
	Glyph: string,
	Colors: { Color3 }, -- one after another; without any, the colour of the absorbed cell
	Count: number, -- marks of a big one; small cells leave fewer
	Size: number, -- of a mark, as a fraction of the radius of the absorbed cell
	Reach: number, -- how far they get, as a fraction of the same radius
	Seconds: number,
	Rings: { Color3 }, -- one after another
}

local rgb = Color3.fromRGB
local level, gacha, pass, cup, CHEST = Unlock.level, Unlock.gacha, Unlock.pass, Unlock.cup, Unlock.CHEST

local function burst(
	id: string,
	rarity: number,
	unlock: Unlock.Unlock,
	glyph: string,
	colors: { Color3 },
	count: number,
	size: number,
	reach: number,
	seconds: number,
	rings: { Color3 }
): Burst
	return {
		Id = id,
		Rarity = rarity,
		Unlock = unlock,
		Glyph = glyph,
		Colors = colors,
		Count = count,
		Size = size,
		Reach = reach,
		Seconds = seconds,
		Rings = rings,
	}
end

local WHITE = rgb(255, 255, 255)

local LIST: { Burst } = {
	-- Earned with the level ------------------------------------------------------
	burst("Pop", 1, level(9), "Drop", {}, 18, 0.48, 2.2, 0.6, { WHITE }),

	-- Chests, and the offers of the shop -----------------------------------------
	burst("Confetti", 1, CHEST, "Pixel", {
		rgb(255, 92, 122),
		rgb(255, 205, 76),
		rgb(84, 226, 148),
		rgb(74, 170, 255),
		rgb(190, 120, 255),
	}, 20, 0.34, 2.6, 0.9, {}),
	burst("Sparkle", 1, CHEST, "Spark", { rgb(255, 232, 130), WHITE }, 16, 0.42, 2.3, 0.6, {}),
	burst("Crush", 2, CHEST, "Heart", { rgb(255, 92, 136), rgb(255, 168, 194) }, 14, 0.59, 2.2, 0.9, {}),
	burst(
		"Splash",
		2,
		CHEST,
		"Bubble",
		{ rgb(110, 214, 255), rgb(184, 238, 255) },
		16,
		0.5,
		2.2,
		0.8,
		{ rgb(110, 214, 255) }
	),
	burst(
		"Blizzard",
		3,
		CHEST,
		"Snow",
		{ WHITE, rgb(176, 224, 255) },
		18,
		0.59,
		2.7,
		1.1,
		{ rgb(176, 224, 255), WHITE }
	),
	burst("Fireworks", 3, CHEST, "Twinkle", {
		rgb(255, 214, 96),
		rgb(255, 104, 150),
		rgb(104, 220, 255),
		rgb(160, 255, 150),
	}, 24, 0.62, 3, 1, { rgb(255, 214, 96), rgb(255, 104, 150) }),
	burst(
		"Eruption",
		4,
		CHEST,
		"Spark",
		{ rgb(255, 236, 140), rgb(255, 160, 48), rgb(240, 72, 40) },
		26,
		0.7,
		3,
		0.9,
		{ rgb(255, 160, 48), rgb(240, 72, 40) }
	),
	burst("BigBang", 5, CHEST, "Star", {
		WHITE,
		rgb(38, 214, 226),
		rgb(120, 104, 255),
		rgb(236, 78, 176),
	}, 30, 0.64, 3.6, 1.2, { WHITE, rgb(38, 214, 226), rgb(236, 78, 176) }),

	-- Gachapon -------------------------------------------------------------------
	burst("Stampede", 2, gacha(1), "Paw", { rgb(255, 208, 150), rgb(214, 150, 96) }, 14, 0.62, 2.4, 1, {}),
	burst(
		"PopcornParty",
		3,
		gacha(2),
		"Popcorn",
		{ rgb(255, 246, 214), rgb(255, 226, 136) },
		18,
		0.64,
		2.7,
		1,
		{ rgb(236, 62, 82) }
	),
	burst("Fright", 2, gacha(3), "Ghost", { WHITE, rgb(196, 184, 255) }, 12, 0.7, 2.5, 1.1, { rgb(130, 104, 230) }),
	burst(
		"Overload",
		3,
		gacha(4),
		"Gear",
		{ rgb(190, 202, 226), rgb(255, 196, 76), rgb(110, 246, 255) },
		14,
		0.67,
		2.5,
		0.9,
		{ rgb(110, 246, 255) }
	),

	-- Pass -----------------------------------------------------------------------
	burst("Geyser", 2, pass(1), "Bubble", { rgb(44, 226, 216), WHITE }, 18, 0.56, 2.6, 0.9, { rgb(44, 226, 216) }),
	burst(
		"FeedingFrenzy",
		3,
		pass(1),
		"Fish",
		{ rgb(255, 150, 70), rgb(96, 214, 255), rgb(255, 222, 90) },
		16,
		0.73,
		2.8,
		1,
		{ rgb(96, 214, 255) }
	),
	burst("Meteors", 2, pass(2), "Drop", { rgb(255, 196, 96), rgb(255, 120, 60) }, 16, 0.5, 3, 0.7, { WHITE }),
	burst("Hyperspace", 3, pass(2), "Twinkle", { WHITE, rgb(150, 176, 255) }, 24, 0.64, 3.4, 0.8, {
		rgb(122, 142, 255),
		WHITE,
	}),
	burst("Pinata", 2, pass(3), "Candy", {
		rgb(236, 60, 92),
		rgb(96, 196, 255),
		rgb(255, 196, 66),
		rgb(178, 112, 255),
	}, 16, 0.62, 2.6, 1, {}),
	burst("SugarRush", 3, pass(3), "Star", {
		rgb(255, 146, 196),
		rgb(255, 240, 150),
		rgb(150, 236, 255),
	}, 22, 0.59, 2.9, 0.9, { rgb(255, 146, 196), rgb(150, 236, 255) }),

	-- The weekly cup -------------------------------------------------------------
	burst("Ovation", 3, cup(25), "Star", {
		rgb(255, 205, 76),
		WHITE,
		rgb(255, 232, 150),
	}, 26, 0.58, 3, 1.1, { rgb(255, 205, 76), WHITE }),
}

return LIST
