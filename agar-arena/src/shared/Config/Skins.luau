--!strict
--[[
	Config.Skins
	The looks that a player can choose. Each one is a pattern drawn over the body of the cell
	(see Figure), in tones of its colour or in colours of its own. The unit is the radius of
	the cell. The order is only the one in which they are shown; new ones can go anywhere.

	No cosmetic gives any advantage.
]]

local Figure = require(script.Parent.Figure)
local Unlock = require(script.Parent.Unlock)

export type Skin = {
	Id: string, -- saved with the progress of the player: never change it
	Rarity: number, -- in Config.Rarities
	Unlock: Unlock.Unlock,
	Spin: number, -- degrees per second
	Core: boolean, -- whether the nucleus is visible
	Body: Color3?, -- instead of the colour of the player
	Rim: Color3?, -- of the membrane; without it, a darker tone of the body
	Shapes: { Figure.Shape },
}

local rgb = Color3.fromRGB
local disc, box = Figure.disc, Figure.box
local around, join, turn, mirror = Figure.around, Figure.join, Figure.turn, Figure.mirror
local level, gacha, pass, pack, CHEST = Unlock.level, Unlock.gacha, Unlock.pass, Unlock.pack, Unlock.CHEST

type Colors = { Body: Color3?, Rim: Color3? }

local function skin(
	id: string,
	rarity: number,
	unlock: Unlock.Unlock,
	spin: number,
	core: boolean,
	shapes: { Figure.Shape },
	colors: Colors?
): Skin
	return {
		Id = id,
		Rarity = rarity,
		Unlock = unlock,
		Spin = spin,
		Core = core,
		Body = if colors then colors.Body else nil,
		Rim = if colors then colors.Rim else nil,
		Shapes = Figure.stack(shapes),
	}
end

-- Colours that several of them share.
local INK = rgb(26, 24, 40)
local WHITE = rgb(255, 255, 255)
local CREAM = rgb(255, 243, 220)

local LIST: { Skin } = {
	-- Earned with the level ------------------------------------------------------
	skin("Classic", 1, level(1), 0, true, {}),
	skin("Ring", 1, level(1), 0, true, { disc(0, 0, 0.7, 0.38), disc(0, 0, 0.56, -0.08, 2) }),
	skin("Dots", 1, level(2), 10, true, around(6, 0.6, disc(0, 0, 0.13, 0.5))),
	skin("Eyes", 1, level(3), 0, false, {
		disc(-0.34, -0.1, 0.29, 0.95, 1, 0.18),
		disc(0.34, -0.1, 0.29, 0.95, 1, 0.18),
		disc(-0.34, -0.1, 0.14, -0.92, 2, 0.36),
		disc(0.34, -0.1, 0.14, -0.92, 2, 0.36),
	}),
	skin("Target", 1, level(4), 0, true, { disc(0, 0, 0.72, -0.3), disc(0, 0, 0.5, 0.45, 2) }),
	skin("Clover", 2, level(6), 14, true, around(4, 0.42, disc(0, 0, 0.27, 0.36), 45)),
	skin("Star", 2, level(8), 18, true, {
		box(0, 0, 0.92, 0.92, 0, 0.42),
		box(0, 0, 0.92, 0.92, 45, 0.42, 2),
	}),
	skin("Flower", 2, level(10), -12, true, around(8, 0.54, disc(0, 0, 0.21, 0.55))),
	skin(
		"Atom",
		3,
		level(13),
		40,
		true,
		join(
			{ box(0, 0, 0.07, 1.4, 0, 0.3), box(0, 0, 0.07, 1.4, 60, 0.3), box(0, 0, 0.07, 1.4, 120, 0.3) },
			around(3, 0.68, disc(0, 0, 0.12, 0.85, 2))
		)
	),
	skin(
		"Gear",
		3,
		level(16),
		24,
		true,
		join(around(8, 0.68, box(0, 0, 0.2, 0.26, 0, -0.45)), { disc(0, 0, 0.6, -0.45) })
	),
	skin(
		"Planet",
		3,
		level(20),
		16,
		false,
		{ disc(0, 0, 0.5, 0.3), box(0, 0, 1.62, 0.14, -24, 0.78, 2), disc(0.56, -0.5, 0.11, 0.95, 2) }
	),
	skin(
		"Galaxy",
		4,
		level(25),
		32,
		true,
		join(
			around(3, 0.3, disc(0, 0, 0.11, 0.8), 0),
			around(3, 0.47, disc(0, 0, 0.13, 0.62), 32),
			around(3, 0.64, disc(0, 0, 0.12, 0.45), 62),
			around(3, 0.78, disc(0, 0, 0.08, 0.3), 88)
		)
	),
	skin(
		"Sun",
		4,
		level(30),
		22,
		true,
		join(around(12, 0.62, box(0, 0, 0.09, 0.3, 0, 0.72)), { disc(0, 0, 0.44, 0.5) })
	),

	-- Earned with a feat ---------------------------------------------------------
	skin(
		"Hunter",
		3,
		Unlock.absorbed(100),
		-20,
		true,
		join(around(4, 0.62, box(0, 0, 0.12, 0.42, 0, -0.75)), { disc(0, 0, 0.46, -0.75), disc(0, 0, 0.38, 0.1, 2) })
	),
	skin(
		"Titan",
		4,
		Unlock.bestMass(2500),
		8,
		true,
		join(around(6, 0.6, box(0, 0, 0.42, 0.42, 45, -0.62)), around(6, 0.6, box(0, 0, 0.22, 0.22, 45, 0.65, 2)))
	),
	skin(
		"Royal",
		4,
		Unlock.kingSeconds(300),
		0,
		false,
		join({ box(0, 0.3, 0.92, 0.2, 0, 0.8), disc(0, 0, 0.12, -0.7, 2) }, {
			box(-0.34, 0.02, 0.3, 0.3, 45, 0.8),
			box(0, -0.08, 0.36, 0.36, 45, 0.8),
			box(0.34, 0.02, 0.3, 0.3, 45, 0.8),
		})
	),
	skin(
		"Champion",
		4,
		Unlock.wins(5),
		0,
		false,
		join(
			{ box(0, -0.08, 0.36, 0.36, 0, rgb(255, 214, 92)), box(0, -0.08, 0.36, 0.36, 45, rgb(255, 214, 92)) },
			{ disc(0, -0.08, 0.1, rgb(255, 248, 214), 2) },
			around(12, 0.66, box(0, 0, 0.13, 0.26, 58, rgb(240, 180, 56)), 180 + 15),
			{ box(0, 0.66, 0.34, 0.09, 0, rgb(255, 244, 196), 2) }
		),
		{ Body = rgb(52, 46, 128), Rim = rgb(255, 205, 76) }
	),
	skin("Captain", 4, Unlock.teamWins(10), 0, false, {
		box(-0.21, 0.02, 0.15, 0.62, 45, 0.78),
		box(0.21, 0.02, 0.15, 0.62, -45, 0.78),
		box(-0.21, 0.32, 0.15, 0.62, 45, 0.78),
		box(0.21, 0.32, 0.15, 0.62, -45, 0.78),
		box(0, -0.48, 0.25, 0.25, 0, 0.95),
		box(0, -0.48, 0.25, 0.25, 45, 0.95),
	}),

	-- Chests, and the offers of the shop -----------------------------------------
	skin(
		"Stripes",
		1,
		CHEST,
		0,
		false,
		turn(24, {
			box(-0.45, 0, 0.2, 1.34, 0, 0.36),
			box(0, 0, 0.2, 1.66, 0, 0.36),
			box(0.45, 0, 0.2, 1.34, 0, 0.36),
		})
	),
	skin(
		"Checker",
		1,
		CHEST,
		0,
		false,
		turn(12, {
			box(0, 0, 0.4, 0.4, 0, -0.38),
			box(-0.4, -0.4, 0.4, 0.4, 0, -0.38),
			box(0.4, -0.4, 0.4, 0.4, 0, -0.38),
			box(-0.4, 0.4, 0.4, 0.4, 0, -0.38),
			box(0.4, 0.4, 0.4, 0.4, 0, -0.38),
		})
	),
	skin("Bubbles", 1, CHEST, -6, false, {
		disc(-0.36, -0.28, 0.24, 0.3),
		disc(0.3, -0.46, 0.17, 0.44),
		disc(0.44, 0.14, 0.25, 0.22),
		disc(-0.12, 0.5, 0.21, 0.38),
		disc(-0.58, 0.24, 0.11, 0.5),
		disc(0.04, 0, 0.13, 0.52),
	}),
	skin("Smile", 1, CHEST, 0, false, {
		disc(0, 0.12, 0.52, -0.82, 1, 0.08),
		disc(0, -0.04, 0.54, 0, 2, 0.08),
		disc(-0.29, -0.2, 0.13, -0.82, 3, 0.16),
		disc(0.29, -0.2, 0.13, -0.82, 3, 0.16),
	}),
	skin("Paw", 1, CHEST, 0, false, {
		disc(0, 0.16, 0.26, 0.62),
		disc(-0.18, 0.32, 0.2, 0.62),
		disc(0.18, 0.32, 0.2, 0.62),
		disc(-0.52, -0.04, 0.15, 0.62),
		disc(-0.2, -0.38, 0.17, 0.62),
		disc(0.2, -0.38, 0.17, 0.62),
		disc(0.52, -0.04, 0.15, 0.62),
	}),
	skin("Heart", 2, CHEST, 0, false, {
		box(0, 0.12, 0.64, 0.64, 45, 0.7),
		disc(-0.226, -0.106, 0.32, 0.7),
		disc(0.226, -0.106, 0.32, 0.7),
		box(0, 0.1, 0.36, 0.36, 45, 0.05, 2),
		disc(-0.127, -0.027, 0.18, 0.05, 2),
		disc(0.127, -0.027, 0.18, 0.05, 2),
	}),
	skin(
		"Melon",
		2,
		CHEST,
		8,
		false,
		join(
			{ disc(0, 0, 0.78, rgb(246, 76, 98)) },
			around(8, 0.56, box(0, 0, 0.08, 0.17, 0, INK, 2)),
			around(4, 0.24, box(0, 0, 0.08, 0.17, 0, INK, 2), 22)
		),
		{ Body = rgb(208, 244, 184), Rim = rgb(38, 150, 80) }
	),
	skin(
		"Citrus",
		2,
		CHEST,
		8,
		false,
		join({
			disc(0, 0, 0.8, rgb(255, 170, 44)),
			box(0, 0, 0.06, 1.6, 0, CREAM, 2),
			box(0, 0, 0.06, 1.6, 45, CREAM, 2),
			box(0, 0, 0.06, 1.6, 90, CREAM, 2),
			box(0, 0, 0.06, 1.6, 135, CREAM, 2),
			disc(0, 0, 0.13, CREAM, 3),
		}, around(8, 0.56, disc(0, 0, 0.05, rgb(255, 214, 130), 2), 22.5)),
		{ Body = CREAM, Rim = rgb(255, 136, 24) }
	),
	skin("Cookie", 2, CHEST, 0, false, {
		disc(-0.36, -0.36, 0.14, rgb(96, 54, 34)),
		disc(0.18, -0.54, 0.11, rgb(96, 54, 34)),
		disc(0.5, -0.16, 0.14, rgb(96, 54, 34)),
		disc(-0.02, -0.06, 0.13, rgb(96, 54, 34)),
		disc(-0.56, 0.14, 0.11, rgb(96, 54, 34)),
		disc(0.26, 0.34, 0.15, rgb(96, 54, 34)),
		disc(-0.22, 0.5, 0.13, rgb(96, 54, 34)),
		disc(0.6, 0.32, 0.07, rgb(96, 54, 34)),
		disc(-0.4, -0.4, 0.05, rgb(150, 98, 68), 2),
		disc(0.46, -0.2, 0.05, rgb(150, 98, 68), 2),
		disc(0.22, 0.3, 0.05, rgb(150, 98, 68), 2),
	}, { Body = rgb(228, 172, 108), Rim = rgb(178, 118, 62) }),
	skin(
		"Ladybug",
		2,
		CHEST,
		0,
		false,
		join(
			{ box(0, 0.14, 0.07, 1.42, 0, INK), disc(0, -0.58, 0.38, INK, 2) },
			mirror(disc(0.18, -0.64, 0.11, WHITE, 3)),
			mirror(disc(0.18, -0.66, 0.055, INK, 4)),
			mirror(disc(0.42, -0.02, 0.15, INK)),
			mirror(disc(0.4, 0.46, 0.14, INK))
		),
		{ Body = rgb(238, 58, 64), Rim = rgb(40, 26, 40) }
	),
	skin("Moon", 2, CHEST, 0, false, {
		disc(-0.34, -0.24, 0.26, rgb(186, 194, 222)),
		disc(0.4, -0.42, 0.15, rgb(186, 194, 222)),
		disc(0.32, 0.26, 0.3, rgb(186, 194, 222)),
		disc(-0.28, 0.5, 0.16, rgb(186, 194, 222)),
		disc(-0.64, 0.18, 0.1, rgb(186, 194, 222)),
		disc(-0.31, -0.2, 0.2, rgb(202, 209, 233), 2),
		disc(0.36, 0.3, 0.23, rgb(202, 209, 233), 2),
	}, { Body = rgb(226, 231, 246), Rim = rgb(150, 160, 200) }),
	skin(
		"Ball",
		2,
		CHEST,
		16,
		false,
		join(
			around(5, 0.44, box(0, 0, 0.05, 0.44, 0, rgb(86, 94, 122))),
			around(5, 0.71, disc(0, 0, 0.18, INK, 2)),
			{ disc(0, 0, 0.27, INK, 2) }
		),
		{ Body = rgb(246, 248, 253), Rim = rgb(86, 94, 122) }
	),
	skin(
		"Compass",
		3,
		CHEST,
		10,
		false,
		join(around(12, 0.76, box(0, 0, 0.05, 0.13, 0, rgb(150, 104, 52))), {
			disc(0, 0, 0.6, rgb(236, 220, 184)),
			box(0, -0.16, 0.2, 0.32, 0, rgb(234, 62, 72), 2),
			box(0, -0.4, 0.11, 0.24, 0, rgb(234, 62, 72), 2),
			box(0, 0.16, 0.2, 0.32, 0, rgb(66, 82, 134), 2),
			box(0, 0.4, 0.11, 0.24, 0, rgb(66, 82, 134), 2),
			disc(0, 0, 0.13, rgb(184, 134, 62), 3),
			disc(0, 0, 0.06, CREAM, 4),
		}),
		{ Body = rgb(252, 243, 220), Rim = rgb(184, 134, 62) }
	),
	skin(
		"Snowflake",
		3,
		CHEST,
		9,
		false,
		join(
			{ box(0, 0, 0.1, 1.6, 0, WHITE), box(0, 0, 0.1, 1.6, 60, WHITE), box(0, 0, 0.1, 1.6, 120, WHITE) },
			around(6, 0.56, box(0, 0, 0.08, 0.3, 46, WHITE), 11),
			around(6, 0.56, box(0, 0, 0.08, 0.3, -46, WHITE), -11),
			{ disc(0, 0, 0.17, rgb(176, 220, 255), 2) }
		),
		{ Body = rgb(66, 138, 240), Rim = rgb(188, 228, 255) }
	),
	skin("Thunder", 3, CHEST, 0, false, {
		disc(0, 0, 0.7, rgb(62, 64, 134)),
		box(-0.03, -0.32, 0.25, 0.68, 24, rgb(255, 214, 64), 2),
		box(0.03, 0.32, 0.25, 0.68, 24, rgb(255, 214, 64), 2),
		box(0, 0, 0.6, 0.17, -14, rgb(255, 214, 64), 2),
		disc(-0.46, -0.26, 0.05, rgb(255, 240, 170), 2),
		disc(0.46, 0.26, 0.05, rgb(255, 240, 170), 2),
		disc(0.5, -0.3, 0.035, rgb(255, 240, 170), 2),
		disc(-0.5, 0.32, 0.035, rgb(255, 240, 170), 2),
	}, { Body = rgb(44, 46, 100), Rim = rgb(255, 208, 60) }),
	skin(
		"Rose",
		3,
		CHEST,
		-8,
		false,
		join(around(6, 0.5, disc(0, 0, 0.34, rgb(244, 84, 122))), {
			disc(0.06, 0, 0.5, rgb(206, 38, 82), 2),
			disc(-0.05, 0.05, 0.4, rgb(244, 84, 122), 3),
			disc(0.05, -0.02, 0.25, rgb(182, 26, 68), 4),
		}),
		{ Body = rgb(214, 46, 90), Rim = rgb(46, 138, 84) }
	),
	skin(
		"Diamond",
		4,
		CHEST,
		12,
		false,
		join({
			box(0, 0, 1.06, 1.06, 0, rgb(138, 226, 255)),
			box(0, 0, 1.06, 1.06, 45, rgb(138, 226, 255)),
			box(0, 0, 0.74, 0.74, 22.5, rgb(206, 244, 255), 2),
			box(0, 0, 0.74, 0.74, 67.5, rgb(206, 244, 255), 2),
			box(0, 0, 0.44, 0.44, 0, WHITE, 3),
			box(0, 0, 0.44, 0.44, 45, WHITE, 3),
		}, around(8, 0.78, disc(0, 0, 0.045, WHITE, 2), 22.5)),
		{ Body = rgb(64, 184, 250), Rim = rgb(28, 92, 196) }
	),
	skin("Lava", 4, CHEST, 5, false, {
		box(0.08, -0.36, 0.12, 0.76, 14, rgb(255, 118, 34)),
		box(0.38, 0.08, 0.11, 0.8, 100, rgb(255, 118, 34)),
		box(0.16, 0.42, 0.12, 0.8, 158, rgb(255, 118, 34)),
		box(-0.3, 0.26, 0.12, 0.72, 226, rgb(255, 118, 34)),
		box(-0.36, -0.18, 0.11, 0.76, 296, rgb(255, 118, 34)),
		box(0.4, -0.42, 0.08, 0.5, 60, rgb(255, 118, 34)),
		box(-0.56, 0.12, 0.08, 0.42, 10, rgb(255, 118, 34)),
		disc(0, 0, 0.26, rgb(255, 118, 34), 2),
		disc(0, 0, 0.17, rgb(255, 212, 92), 3),
		disc(-0.5, -0.52, 0.06, rgb(255, 176, 60), 2),
		disc(0.56, 0.46, 0.07, rgb(255, 176, 60), 2),
		disc(-0.16, 0.7, 0.05, rgb(255, 176, 60), 2),
	}, { Body = rgb(72, 30, 38), Rim = rgb(255, 106, 32) }),
	skin(
		"Supernova",
		5,
		CHEST,
		34,
		false,
		join(
			around(8, 0.58, box(0, 0, 0.1, 0.56, 0, rgb(255, 176, 62))),
			around(8, 0.5, box(0, 0, 0.07, 0.42, 0, rgb(255, 84, 156)), 22.5),
			{
				disc(0, 0, 0.42, rgb(255, 116, 66), 2),
				disc(0, 0, 0.3, rgb(255, 214, 112), 3),
				disc(0, 0, 0.17, WHITE, 4),
			}
		),
		{ Body = rgb(48, 20, 86), Rim = rgb(255, 92, 180) }
	),

	-- Gachapon, first collection: animals ----------------------------------------
	skin(
		"Panda",
		2,
		gacha(1),
		0,
		false,
		join(
			mirror(disc(0.53, -0.53, 0.24, INK)),
			mirror(disc(0.31, -0.02, 0.21, INK, 1, 0.05)),
			mirror(disc(0.28, -0.06, 0.1, WHITE, 2, 0.1)),
			mirror(disc(0.28, -0.06, 0.05, INK, 3, 0.14)),
			{ disc(0, 0.28, 0.11, INK, 1, 0.08), disc(0, 0.42, 0.055, INK, 1, 0.08) }
		),
		{ Body = rgb(250, 251, 255), Rim = rgb(70, 74, 98) }
	),
	skin(
		"Fox",
		3,
		gacha(1),
		0,
		false,
		join(
			mirror(box(0.46, -0.54, 0.36, 0.36, 45, rgb(120, 48, 28))),
			mirror(box(0.45, -0.5, 0.2, 0.2, 45, rgb(255, 196, 150), 2)),
			mirror(disc(0.36, 0.36, 0.36, CREAM, 1, 0.04)),
			{ disc(0, 0.44, 0.3, CREAM, 1, 0.06), disc(0, 0.32, 0.11, INK, 3, 0.12) },
			mirror(disc(0.3, -0.06, 0.12, INK, 3, 0.1)),
			mirror(disc(0.27, -0.1, 0.04, WHITE, 4, 0.1))
		),
		{ Body = rgb(248, 124, 48), Rim = rgb(168, 70, 30) }
	),
	skin(
		"Tiger",
		4,
		gacha(1),
		0,
		false,
		join(
			{ box(0, -0.62, 0.1, 0.38, 0, INK), disc(0, 0.2, 0.12, rgb(255, 122, 138), 3, 0.08) },
			mirror(box(0.24, -0.6, 0.09, 0.32, 14, INK)),
			mirror(box(0.68, -0.02, 0.32, 0.09, 12, INK)),
			mirror(box(0.66, 0.22, 0.32, 0.09, -8, INK)),
			mirror(disc(0.2, 0.36, 0.25, WHITE, 2, 0.06)),
			{ disc(0, 0.5, 0.16, WHITE, 1, 0.06) },
			mirror(disc(0.33, -0.16, 0.17, WHITE, 2, 0.06)),
			mirror(disc(0.32, -0.16, 0.09, INK, 3, 0.14))
		),
		{ Body = rgb(255, 162, 48), Rim = rgb(70, 40, 36) }
	),

	-- Second collection: snacks --------------------------------------------------
	skin(
		"Sushi",
		2,
		gacha(2),
		0,
		false,
		join(around(10, 0.68, box(0, 0, 0.09, 0.19, 58, rgb(222, 226, 218))), {
			disc(0, 0, 0.44, rgb(222, 226, 218)),
			disc(-0.13, -0.1, 0.25, rgb(255, 128, 92), 2),
			disc(0.19, -0.05, 0.18, rgb(118, 204, 92), 2),
			disc(0.02, 0.2, 0.18, rgb(255, 214, 92), 2),
			box(-0.13, -0.1, 0.3, 0.04, -28, rgb(255, 186, 160), 3),
		}),
		{ Body = rgb(252, 253, 248), Rim = rgb(30, 50, 44) }
	),
	skin("Donut", 3, gacha(2), 12, false, {
		disc(0, 0, 0.8, rgb(255, 122, 184)),
		disc(0, 0, 0.32, rgb(226, 168, 106), 2),
		disc(0, 0, 0.23, rgb(70, 40, 44), 3),
		box(0.02, -0.58, 0.07, 0.2, 70, rgb(255, 240, 120), 2),
		box(0.44, -0.4, 0.07, 0.2, 10, rgb(110, 226, 255), 2),
		box(0.62, 0.02, 0.07, 0.2, 130, WHITE, 2),
		box(0.42, 0.42, 0.07, 0.2, 60, rgb(150, 255, 170), 2),
		box(0.02, 0.6, 0.07, 0.2, 20, rgb(255, 240, 120), 2),
		box(-0.42, 0.44, 0.07, 0.2, 150, rgb(110, 226, 255), 2),
		box(-0.6, 0.04, 0.07, 0.2, 90, rgb(150, 255, 170), 2),
		box(-0.4, -0.4, 0.07, 0.2, 40, WHITE, 2),
	}, { Body = rgb(232, 176, 114), Rim = rgb(196, 134, 76) }),
	skin("Ramen", 4, gacha(2), 0, false, {
		disc(0, 0, 0.8, rgb(240, 172, 86)),
		box(-0.12, 0.3, 0.07, 0.92, 62, rgb(255, 232, 164), 2),
		box(-0.04, 0.44, 0.07, 0.82, 58, rgb(255, 232, 164), 2),
		box(-0.2, 0.16, 0.07, 0.94, 66, rgb(255, 232, 164), 2),
		box(-0.1, 0.02, 0.07, 1, 60, rgb(255, 232, 164), 2),
		box(0.02, -0.6, 0.56, 0.24, 4, rgb(34, 62, 54), 2),
		disc(-0.36, -0.3, 0.26, WHITE, 3),
		disc(-0.36, -0.3, 0.14, rgb(255, 168, 40), 4),
		disc(0.36, -0.26, 0.22, WHITE, 3),
		disc(0.36, -0.26, 0.11, rgb(255, 112, 156), 4),
		disc(0.38, 0.3, 0.26, rgb(172, 92, 66), 3),
		disc(0.36, 0.28, 0.15, rgb(224, 150, 118), 4),
		disc(-0.38, 0.26, 0.07, rgb(96, 206, 92), 3),
		disc(-0.12, 0.46, 0.06, rgb(96, 206, 92), 3),
		disc(-0.02, 0.1, 0.06, rgb(96, 206, 92), 3),
	}, { Body = rgb(252, 248, 238), Rim = rgb(212, 52, 54) }),

	-- Third collection: monsters -------------------------------------------------
	skin(
		"Ghost",
		2,
		gacha(3),
		0,
		false,
		join({
			disc(0, -0.16, 0.44, WHITE, 1, 0.06),
			box(0, 0.12, 0.88, 0.56, 0, WHITE, 1, 0.06),
			disc(-0.293, 0.4, 0.147, WHITE, 1, 0.06),
			disc(0, 0.4, 0.147, WHITE, 1, 0.06),
			disc(0.293, 0.4, 0.147, WHITE, 1, 0.06),
			disc(0, 0.1, 0.09, INK, 2, 0.14),
		}, mirror(disc(0.18, -0.16, 0.1, INK, 2, 0.14)), mirror(disc(0.32, 0.03, 0.06, rgb(255, 168, 196), 2, 0.1))),
		{ Body = rgb(108, 88, 198), Rim = rgb(62, 50, 128) }
	),
	skin("Cyclops", 3, gacha(3), 0, false, {
		disc(0, -0.08, 0.56, -0.4, 1, 0.06),
		disc(0, -0.08, 0.48, WHITE, 2, 0.08),
		disc(0, -0.08, 0.27, rgb(54, 196, 255), 3, 0.22),
		disc(0, -0.08, 0.14, INK, 4, 0.28),
		disc(-0.12, -0.22, 0.065, WHITE, 4, 0.2),
		box(0, 0.65, 0.5, 0.12, 0, -0.75, 1),
		box(-0.13, 0.64, 0.09, 0.09, 45, WHITE, 2),
		box(0.13, 0.64, 0.09, 0.09, 45, WHITE, 2),
	}),
	skin(
		"Dragon",
		5,
		gacha(3),
		0,
		false,
		join(around(14, 0.6, box(0, 0, 0.06, 0.5, 0, rgb(214, 62, 22))), {
			disc(0, 0, 0.48, rgb(255, 200, 52), 2),
			disc(0, 0, 0.36, rgb(255, 232, 118), 3),
			box(0, 0, 0.17, 1, 0, INK, 4, 0.12),
			box(0, -0.5, 0.12, 0.12, 45, INK, 4, 0.12),
			box(0, 0.5, 0.12, 0.12, 45, INK, 4, 0.12),
			disc(-0.27, -0.3, 0.09, WHITE, 4, 0.06),
		}),
		{ Body = rgb(255, 138, 28), Rim = rgb(110, 20, 30) }
	),

	-- Fourth collection: machines ------------------------------------------------
	skin(
		"Circuit",
		2,
		gacha(4),
		0,
		false,
		join({
			box(0, -0.52, 0.05, 0.52, 0, rgb(64, 226, 164)),
			box(-0.2, -0.46, 0.05, 0.4, 0, rgb(64, 226, 164)),
			box(-0.36, -0.64, 0.32, 0.05, 0, rgb(64, 226, 164)),
			box(0.2, 0.48, 0.05, 0.44, 0, rgb(64, 226, 164)),
			box(0.35, 0.68, 0.3, 0.05, 0, rgb(64, 226, 164)),
			box(-0.1, 0.52, 0.05, 0.52, 0, rgb(64, 226, 164)),
			box(0.52, -0.12, 0.52, 0.05, 0, rgb(64, 226, 164)),
			box(-0.52, 0.12, 0.52, 0.05, 0, rgb(64, 226, 164)),
			box(0, 0, 0.56, 0.56, 0, rgb(20, 26, 40), 2),
			box(0, 0, 0.36, 0.36, 0, rgb(64, 226, 164), 3),
			box(0, 0, 0.26, 0.26, 0, rgb(20, 26, 40), 4),
		}, {
			disc(0, -0.76, 0.08, rgb(200, 255, 230), 2),
			disc(-0.5, -0.62, 0.08, rgb(200, 255, 230), 2),
			disc(0.48, 0.66, 0.08, rgb(200, 255, 230), 2),
			disc(-0.1, 0.76, 0.08, rgb(200, 255, 230), 2),
			disc(0.76, -0.12, 0.08, rgb(200, 255, 230), 2),
			disc(-0.76, 0.12, 0.08, rgb(200, 255, 230), 2),
		}),
		{ Body = rgb(18, 72, 62), Rim = rgb(64, 226, 164) }
	),
	skin("Vinyl", 3, gacha(4), 150, false, {
		disc(0, 0, 0.78, rgb(58, 58, 78)),
		disc(0, 0, 0.72, rgb(30, 30, 42), 2),
		box(0.4, -0.4, 0.09, 0.36, 45, rgb(120, 122, 156), 3),
		box(-0.4, 0.4, 0.09, 0.36, 45, rgb(120, 122, 156), 3),
		disc(0, 0, 0.36, rgb(255, 86, 104), 3),
		box(0, -0.2, 0.3, 0.05, 0, WHITE, 4),
		box(0, 0.2, 0.2, 0.05, 0, WHITE, 4),
		disc(0, 0, 0.07, INK, 4),
	}, { Body = rgb(30, 30, 42), Rim = rgb(14, 14, 22) }),
	skin(
		"Robot",
		5,
		gacha(4),
		0,
		false,
		join(
			{
				box(0, -0.1, 1, 0.52, 0, rgb(22, 28, 56), 1),
				disc(0, -0.62, 0.1, rgb(255, 84, 104), 1),
				disc(0, -0.62, 0.05, rgb(255, 196, 204), 2),
				box(0, 0.44, 0.62, 0.22, 0, rgb(96, 110, 146), 1),
				box(-0.18, 0.44, 0.06, 0.16, 0, rgb(22, 28, 56), 2),
				box(0, 0.44, 0.06, 0.16, 0, rgb(22, 28, 56), 2),
				box(0.18, 0.44, 0.06, 0.16, 0, rgb(22, 28, 56), 2),
			},
			mirror(disc(0.5, -0.1, 0.26, rgb(22, 28, 56), 1)),
			mirror(disc(0.29, -0.1, 0.17, rgb(38, 160, 220), 2, 0.05)),
			mirror(disc(0.29, -0.1, 0.12, rgb(110, 246, 255), 3, 0.08)),
			mirror(disc(0.25, -0.14, 0.04, WHITE, 4, 0.08)),
			mirror(disc(0.62, 0.4, 0.07, rgb(96, 110, 146), 1))
		),
		{ Body = rgb(190, 202, 226), Rim = rgb(84, 98, 134) }
	),

	-- Pass, first season: the abyss ----------------------------------------------
	skin("Anchor", 2, pass(1), 0, false, {
		disc(0, 0.12, 0.54, 0.8),
		disc(0, -0.06, 0.55, 0, 2),
		box(0, 0.08, 0.14, 1.04, 0, 0.8, 3),
		box(0, -0.2, 0.6, 0.12, 0, 0.8, 3),
		disc(0, -0.54, 0.19, 0.8, 3),
		disc(0, -0.54, 0.09, 0, 4),
	}),
	skin(
		"Jellyfish",
		3,
		pass(1),
		0,
		false,
		join({
			disc(0, -0.16, 0.5, rgb(255, 132, 214), 2),
			box(-0.33, 0.28, 0.08, 0.5, 6, rgb(214, 96, 214)),
			box(-0.12, 0.38, 0.08, 0.6, -3, rgb(255, 164, 228)),
			box(0.12, 0.38, 0.08, 0.6, 3, rgb(214, 96, 214)),
			box(0.33, 0.28, 0.08, 0.5, -6, rgb(255, 164, 228)),
			disc(-0.18, -0.4, 0.09, rgb(255, 214, 244), 3),
			disc(0.06, -0.5, 0.06, rgb(255, 214, 244), 3),
			disc(0.24, -0.38, 0.07, rgb(255, 214, 244), 3),
		}, mirror(disc(0.17, -0.1, 0.075, INK, 3, 0.08)), mirror(disc(0.34, 0.02, 0.06, rgb(255, 96, 160), 3, 0.05))),
		{ Body = rgb(56, 42, 146), Rim = rgb(116, 214, 255) }
	),
	skin(
		"Shark",
		4,
		pass(1),
		0,
		false,
		join({
			box(0, -0.6, 0.36, 0.36, 45, rgb(66, 94, 132)),
			disc(0, 0.38, 0.5, rgb(238, 246, 252)),
			disc(0, 0.34, 0.36, rgb(112, 26, 48), 2),
			disc(0, 0.48, 0.2, rgb(244, 108, 128), 3),
		}, {
			box(-0.24, 0.12, 0.13, 0.13, 45, WHITE, 3),
			box(-0.08, 0.05, 0.13, 0.13, 45, WHITE, 3),
			box(0.08, 0.05, 0.13, 0.13, 45, WHITE, 3),
			box(0.24, 0.12, 0.13, 0.13, 45, WHITE, 3),
			box(-0.16, 0.62, 0.11, 0.11, 45, WHITE, 4),
			box(0, 0.67, 0.11, 0.11, 45, WHITE, 4),
			box(0.16, 0.62, 0.11, 0.11, 45, WHITE, 4),
		}, mirror(disc(0.44, -0.24, 0.12, INK, 2, 0.06)), mirror(disc(0.41, -0.28, 0.04, WHITE, 3, 0.06))),
		{ Body = rgb(104, 140, 178), Rim = rgb(54, 78, 114) }
	),
	skin(
		"Angler",
		5,
		pass(1),
		0,
		false,
		join(
			{
				disc(0, 0.2, 0.6, rgb(4, 6, 16)),
				disc(0, -0.12, 0.62, rgb(24, 40, 88), 2),
				box(-0.4, 0.4, 0.07, 0.2, 24, rgb(216, 255, 246), 3),
				box(-0.2, 0.5, 0.07, 0.26, 10, rgb(216, 255, 246), 3),
				box(0, 0.54, 0.07, 0.24, 0, rgb(216, 255, 246), 3),
				box(0.2, 0.5, 0.07, 0.26, -10, rgb(216, 255, 246), 3),
				box(0.4, 0.4, 0.07, 0.2, -24, rgb(216, 255, 246), 3),
				box(0, -0.46, 0.05, 0.36, 0, rgb(70, 104, 178), 3),
				disc(0, -0.68, 0.2, rgb(58, 178, 150), 3),
				disc(0, -0.68, 0.13, rgb(255, 248, 160), 4),
			},
			mirror(disc(0.3, -0.1, 0.15, rgb(38, 214, 226), 3, 0.06)),
			mirror(disc(0.3, -0.1, 0.07, rgb(4, 6, 16), 4, 0.12))
		),
		{ Body = rgb(24, 40, 88), Rim = rgb(38, 214, 226) }
	),

	-- Second season: the cosmos --------------------------------------------------
	skin("Constellation", 2, pass(2), 4, false, {
		box(-0.39, -0.315, 0.03, 0.45, -57, rgb(122, 142, 236)),
		box(-0.06, -0.305, 0.03, 0.36, 50, rgb(122, 142, 236)),
		box(0.175, -0.07, 0.03, 0.72, -15, rgb(122, 142, 236)),
		box(0.435, 0.2, 0.03, 0.37, 64, rgb(122, 142, 236)),
		box(0.075, 0.44, 0.03, 0.5, 50, rgb(122, 142, 236)),
		disc(-0.58, -0.44, 0.09, WHITE, 2),
		disc(-0.2, -0.19, 0.07, rgb(196, 208, 255), 2),
		disc(0.08, -0.42, 0.1, WHITE, 2),
		disc(-0.3, 0.12, 0.05, rgb(196, 208, 255), 2),
		disc(0.27, 0.28, 0.1, WHITE, 2),
		disc(0.6, 0.12, 0.07, rgb(196, 208, 255), 2),
		disc(-0.12, 0.6, 0.09, WHITE, 2),
		disc(-0.5, 0.3, 0.04, rgb(196, 208, 255), 2),
		disc(0.5, -0.5, 0.04, rgb(196, 208, 255), 2),
	}, { Body = rgb(26, 32, 92), Rim = rgb(112, 132, 246) }),
	skin(
		"Astronaut",
		3,
		pass(2),
		0,
		false,
		join(mirror(box(0.76, 0, 0.15, 0.4, 0, rgb(232, 76, 88))), {
			disc(0, 0, 0.62, rgb(255, 178, 66), 2),
			disc(0, 0, 0.54, rgb(26, 32, 78), 3),
			disc(-0.18, -0.2, 0.17, rgb(108, 138, 236), 4),
			disc(0.04, -0.3, 0.06, rgb(108, 138, 236), 4),
			disc(0.22, 0.2, 0.09, rgb(58, 78, 172), 4),
			disc(-0.12, 0.77, 0.05, rgb(96, 226, 150)),
			disc(0.12, 0.77, 0.05, rgb(255, 196, 66)),
		}),
		{ Body = rgb(246, 249, 254), Rim = rgb(150, 162, 192) }
	),
	skin(
		"Eclipse",
		4,
		pass(2),
		-6,
		false,
		join(
			{ disc(0, 0, 0.82, rgb(255, 186, 72)), disc(0.02, 0.02, 0.71, rgb(12, 8, 24), 2) },
			around(12, 0.8, box(0, 0, 0.05, 0.15, 0, rgb(255, 240, 188), 2)),
			{
				disc(0.5, -0.5, 0.13, WHITE, 3),
				box(0.5, -0.5, 0.04, 0.5, 0, WHITE, 3),
				box(0.5, -0.5, 0.04, 0.5, 90, WHITE, 3),
			}
		),
		{ Body = rgb(12, 8, 24), Rim = rgb(255, 132, 34) }
	),
	skin("BlackHole", 5, pass(2), -16, false, {
		disc(0, 0, 0.76, rgb(120, 48, 170)),
		disc(0, 0, 0.65, rgb(255, 104, 58), 2),
		disc(0, 0, 0.54, rgb(255, 214, 128), 3),
		disc(0, 0, 0.42, rgb(3, 2, 10), 4),
		box(0, 0.03, 1.62, 0.1, 0, rgb(255, 232, 178), 4),
		disc(0.66, -0.34, 0.04, WHITE, 2),
		disc(-0.62, 0.42, 0.04, WHITE, 2),
		disc(-0.4, -0.66, 0.03, WHITE, 2),
	}, { Body = rgb(12, 8, 32), Rim = rgb(96, 64, 204) }),

	-- Third season: the sweets ---------------------------------------------------
	skin(
		"Mint",
		2,
		pass(3),
		30,
		false,
		join(around(6, 0.48, box(0, 0, 0.27, 0.66, 30, rgb(234, 52, 78))), { disc(0, 0, 0.17, WHITE, 2) }),
		{ Body = WHITE, Rim = rgb(226, 44, 70) }
	),
	skin("Lollipop", 3, pass(3), 70, false, {
		disc(0.05, 0.03, 0.78, rgb(255, 200, 72)),
		disc(-0.05, 0.04, 0.61, rgb(92, 220, 164), 2),
		disc(0.03, -0.04, 0.44, rgb(98, 166, 255), 3),
		disc(-0.03, 0.02, 0.26, rgb(196, 120, 255), 4),
	}, { Body = rgb(255, 92, 142), Rim = rgb(255, 214, 232) }),
	skin(
		"Gingerbread",
		4,
		pass(3),
		0,
		false,
		join(
			{
				disc(-0.42, 0.22, 0.065, WHITE),
				disc(-0.27, 0.38, 0.065, WHITE),
				disc(-0.09, 0.46, 0.065, WHITE),
				disc(0.09, 0.46, 0.065, WHITE),
				disc(0.27, 0.38, 0.065, WHITE),
				disc(0.42, 0.22, 0.065, WHITE),
				disc(0, 0.1, 0.09, rgb(238, 60, 80)),
				box(-0.36, -0.58, 0.08, 0.3, 42, WHITE),
				box(-0.18, -0.62, 0.08, 0.3, -42, WHITE),
				box(0, -0.62, 0.08, 0.3, 42, WHITE),
				box(0.18, -0.62, 0.08, 0.3, -42, WHITE),
				box(0.36, -0.58, 0.08, 0.3, 42, WHITE),
			},
			mirror(disc(0.3, -0.16, 0.13, WHITE, 1, 0.06)),
			mirror(disc(0.3, -0.16, 0.065, INK, 2, 0.1)),
			mirror(disc(0.58, 0.06, 0.09, rgb(255, 146, 140)))
		),
		{ Body = rgb(204, 128, 68), Rim = rgb(150, 84, 40) }
	),
	skin(
		"Cake",
		5,
		pass(3),
		6,
		false,
		join(
			around(8, 0.69, disc(0, 0, 0.2, rgb(255, 204, 222))),
			around(4, 0.69, disc(0, 0, 0.13, rgb(240, 48, 74), 2)),
			{ disc(0, 0, 0.42, rgb(255, 158, 190), 2), disc(0, 0, 0.35, rgb(255, 250, 244), 3) },
			around(3, 0.17, disc(0, 0, 0.1, rgb(104, 190, 255), 4)),
			{ disc(0, 0, 0.07, rgb(255, 206, 72), 4) }
		),
		{ Body = rgb(255, 247, 240), Rim = rgb(255, 168, 198) }
	),

	-- Packs ----------------------------------------------------------------------
	skin(
		"Neon",
		4,
		pack(1),
		20,
		false,
		join(
			{ disc(0, 0, 0.76, rgb(255, 56, 196)), disc(0, 0, 0.69, rgb(14, 14, 36), 2) },
			around(3, 0.23, box(0, 0, 0.8, 0.07, 0, rgb(60, 255, 226), 3)),
			around(3, 0.55, disc(0, 0, 0.06, rgb(255, 240, 96), 3), 60),
			{ disc(0, 0, 0.09, rgb(255, 240, 96), 3) }
		),
		{ Body = rgb(14, 14, 36), Rim = rgb(60, 255, 226) }
	),
	skin(
		"Fortune",
		4,
		pack(2),
		0,
		false,
		join({
			disc(0, 0, 0.72, rgb(222, 154, 38)),
			disc(0, 0, 0.64, rgb(255, 216, 100), 2),
			box(0, 0, 0.5, 0.5, 0, rgb(255, 248, 208), 3),
			box(0, 0, 0.5, 0.5, 45, rgb(255, 248, 208), 3),
			disc(0, 0, 0.15, rgb(222, 154, 38), 4),
		}, around(16, 0.805, disc(0, 0, 0.04, rgb(150, 92, 20)))),
		{ Body = rgb(255, 202, 72), Rim = rgb(150, 92, 20) }
	),
	skin(
		"Ninja",
		4,
		pack(3),
		0,
		false,
		join(
			{
				box(0, 0, 1.36, 0.36, 0, rgb(255, 208, 172)),
				box(0, -0.38, 1.44, 0.22, 0, rgb(230, 52, 72), 2),
				box(0, -0.38, 0.46, 0.18, 0, rgb(210, 218, 234), 3),
				disc(-0.15, -0.38, 0.03, rgb(96, 104, 130), 4),
				disc(0.15, -0.38, 0.03, rgb(96, 104, 130), 4),
			},
			mirror(disc(0.3, 0.02, 0.13, WHITE, 2, 0.04)),
			mirror(disc(0.29, 0.03, 0.075, INK, 3, 0.09)),
			mirror(box(0.32, -0.15, 0.36, 0.1, -16, rgb(48, 52, 78), 4))
		),
		{ Body = rgb(48, 52, 78), Rim = rgb(24, 26, 44) }
	),
}

return LIST
