--!strict
--[[
	Config.Hats
	What a cell can wear. A hat is drawn over the upper edge of the biggest cell of its owner
	(see Figure): the unit is the width of the hat and (0, 0) is the highest point of the
	cell, so what has a negative Z sticks out. The king takes it off to wear the crown, so no
	hat should look like one.

	Positive layers are over the cell. The negative ones are under it, which is how domes and
	points are made: only the part of a disc or of a square that sticks out is seen.
]]

local Figure = require(script.Parent.Figure)
local Unlock = require(script.Parent.Unlock)

export type Hat = {
	Id: string, -- saved with the progress of the player: never change it
	Rarity: number, -- in Config.Rarities
	Unlock: Unlock.Unlock,
	Width: number, -- as a fraction of the diameter of the cell
	Shapes: { Figure.Shape },
}

local rgb = Color3.fromRGB
local disc, box = Figure.disc, Figure.box
local join, mirror = Figure.join, Figure.mirror
local level, gacha, pass, pack, cup, CHEST =
	Unlock.level, Unlock.gacha, Unlock.pass, Unlock.pack, Unlock.cup, Unlock.CHEST

local INK = rgb(34, 34, 52)
local FELT = rgb(68, 68, 102) -- a black that can be seen in a dark arena
local WHITE = rgb(255, 255, 255)
local CREAM = rgb(255, 243, 220)
local GOLD = rgb(255, 205, 76)

local function hat(id: string, rarity: number, unlock: Unlock.Unlock, width: number, shapes: { Figure.Shape }): Hat
	return { Id = id, Rarity = rarity, Unlock = unlock, Width = width, Shapes = Figure.stack(shapes) }
end

-- A flat brim with round ends.
local function brim(z: number, width: number, thickness: number, color: Color3, layer: number): { Figure.Shape }
	local half = (width - thickness) / 2
	return join({ box(0, z, 2 * half, thickness, 0, color, layer) }, mirror(disc(half, z, thickness / 2, color, layer)))
end

-- A ring seen from the side: boxes along an ellipse.
local function hoop(z: number, width: number, height: number, thickness: number, count: number, color: Color3)
	local shapes: { Figure.Shape } = {}
	for index = 1, count do
		local angle = 2 * math.pi * index / count
		local x, y = math.cos(angle) * width / 2, math.sin(angle) * height / 2
		local dx, dz = -math.sin(angle) * width / 2, math.cos(angle) * height / 2
		local length = 2 * math.pi / count * math.sqrt(dx * dx + dz * dz) + thickness * 0.8
		table.insert(shapes, box(x, z + y, thickness, length, math.deg(math.atan2(-dx, dz)), color, 1))
	end
	return shapes
end

-- One of the two rows of leaves of a wreath that follows the edge of the cell.
local function laurel(out: number, lean: number, color: Color3): { Figure.Shape }
	local shapes: { Figure.Shape } = {}
	local edge = 0.48 -- radius of the cell, for a hat a little wider than it
	for step = 1, 4 do
		local along = 5 + step * 14
		local x = (edge + out) * math.sin(math.rad(along))
		local z = edge - (edge + out) * math.cos(math.rad(along))
		table.move(mirror(box(x, z, 0.085, 0.17, along + lean, color, 1)), 1, 2, #shapes + 1, shapes)
	end
	return shapes
end

-- Four feathers on each side that come out from behind the cell, the longest one on top.
local function wings(light: Color3, shade: Color3): { Figure.Shape }
	local shapes: { Figure.Shape } = {}
	for index, feather in { { 25, 0.4 }, { 42, 0.3 }, { 60, 0.23 }, { 78, 0.2 } } do
		local angle, length = feather[1], feather[2]
		local x, z = math.sin(math.rad(angle)), -math.cos(math.rad(angle))
		local color = if index % 2 == 1 then light else shade
		for _, shape in
			{
				box(0.25 + x * length / 2, 0.22 + z * length / 2, 0.09, length, angle, color, -index),
				disc(0.25 + x * length, 0.22 + z * length, 0.045, color, -index),
			}
		do
			table.move(mirror(shape), 1, 2, #shapes + 1, shapes)
		end
	end
	return shapes
end

local LIST: { Hat } = {
	-- Earned with the level ------------------------------------------------------
	hat(
		"Sprout",
		1,
		level(5),
		0.6,
		join(
			{ box(0, -0.1, 0.07, 0.3, 0, rgb(66, 168, 84), -1) },
			mirror(box(0.16, -0.3, 0.2, 0.2, 45, rgb(104, 214, 100), 1)),
			mirror(disc(0.14, -0.28, 0.13, rgb(104, 214, 100), 1)),
			mirror(box(0.13, -0.27, 0.03, 0.2, 52, rgb(66, 168, 84), 2))
		)
	),
	hat("Beret", 2, level(12), 0.85, {
		disc(-0.08, -0.02, 0.3, rgb(220, 58, 84), -1),
		disc(0.16, -0.02, 0.28, rgb(220, 58, 84), -1),
		disc(0.3, -0.03, 0.17, rgb(220, 58, 84), -1),
		box(0.02, -0.33, 0.05, 0.1, 8, rgb(150, 34, 60), -1),
		box(0, 0.02, 0.74, 0.08, 0, rgb(150, 34, 60), 1),
		disc(-0.37, 0.02, 0.04, rgb(150, 34, 60), 1),
		disc(0.37, 0.02, 0.04, rgb(150, 34, 60), 1),
	}),

	-- Chests, and the offers of the shop -----------------------------------------
	hat(
		"Cap",
		1,
		CHEST,
		0.9,
		join(
			{ disc(0, 0.06, 0.34, rgb(64, 132, 255), -1), disc(0, -0.28, 0.045, rgb(38, 86, 190), -1) },
			brim(0.03, 0.82, 0.12, rgb(38, 86, 190), 1),
			{ disc(0, -0.13, 0.085, WHITE, 1), box(0, -0.13, 0.075, 0.075, 45, rgb(64, 132, 255), 2) }
		)
	),
	hat(
		"Beanie",
		1,
		CHEST,
		0.88,
		join(
			{ disc(0, -0.05, 0.33, rgb(255, 128, 70), -2), disc(0, -0.41, 0.115, WHITE, 1) },
			mirror(box(0.17, -0.16, 0.07, 0.28, 14, rgb(255, 178, 118), -1)),
			{ box(0, -0.18, 0.07, 0.32, 0, rgb(255, 178, 118), -1) },
			brim(0.01, 0.78, 0.15, rgb(226, 92, 44), 1)
		)
	),
	hat(
		"Bow",
		1,
		CHEST,
		0.72,
		join(
			mirror(disc(0.3, -0.06, 0.19, rgb(255, 96, 152), 1)),
			mirror(box(0.2, -0.06, 0.26, 0.26, 45, rgb(255, 96, 152), 1)),
			mirror(disc(0.32, -0.06, 0.09, rgb(214, 56, 116), 2)),
			mirror(box(0.24, -0.06, 0.13, 0.13, 45, rgb(214, 56, 116), 2)),
			{ disc(0, -0.06, 0.11, rgb(255, 152, 192), 3) }
		)
	),
	hat(
		"Daisy",
		2,
		CHEST,
		0.62,
		join(
			Figure.around(7, 0.2, disc(0, 0, 0.115, WHITE, 1)),
			{ disc(0, 0, 0.13, rgb(255, 200, 60), 2), disc(-0.03, -0.03, 0.06, rgb(255, 224, 130), 3) },
			mirror(box(0.27, 0.13, 0.2, 0.2, 45, rgb(74, 190, 96), -1))
		)
	),
	hat(
		"TopHat",
		2,
		CHEST,
		0.82,
		join(brim(0, 0.92, 0.11, FELT, 1), {
			box(0, -0.3, 0.54, 0.56, 0, FELT, 1),
			box(0, -0.11, 0.54, 0.12, 0, rgb(222, 56, 84), 2),
			box(-0.18, -0.36, 0.05, 0.32, 0, rgb(118, 120, 164), 2),
		})
	),
	hat("Party", 2, CHEST, 0.74, {
		box(0, 0.06, 0.66, 0.66, 45, rgb(154, 96, 255), -1),
		disc(-0.14, -0.06, 0.055, rgb(255, 214, 72), 1),
		disc(0.13, -0.08, 0.05, rgb(80, 222, 255), 1),
		disc(0, -0.2, 0.05, rgb(255, 120, 190), 1),
		disc(0.02, -0.02, 0.04, rgb(120, 240, 160), 1),
		disc(0, -0.41, 0.11, rgb(255, 214, 72), 1),
	}),
	hat(
		"Cowboy",
		3,
		CHEST,
		1.02,
		join(
			brim(-0.02, 0.8, 0.11, rgb(168, 102, 54), 1),
			mirror(box(0.42, -0.07, 0.2, 0.1, -28, rgb(168, 102, 54), 1)),
			mirror(disc(0.14, -0.33, 0.12, rgb(190, 122, 68), 1)),
			{
				box(0, -0.2, 0.52, 0.3, 0, rgb(190, 122, 68), 1),
				box(0, -0.1, 0.52, 0.08, 0, rgb(96, 54, 32), 2),
				box(0, -0.1, 0.1, 0.1, 45, GOLD, 3),
				box(0, -0.1, 0.1, 0.1, 0, GOLD, 3),
			}
		)
	),
	hat(
		"Pirate",
		3,
		CHEST,
		1.02,
		join(
			{ disc(0, 0.03, 0.37, FELT, -1) },
			brim(-0.01, 0.92, 0.15, FELT, 1),
			{ box(0, 0.05, 0.86, 0.03, 0, GOLD, 2), disc(0, -0.17, 0.095, WHITE, 2) },
			{ box(0, -0.08, 0.1, 0.07, 0, WHITE, 2) },
			mirror(disc(0.04, -0.17, 0.027, INK, 3)),
			mirror(box(0.17, -0.1, 0.16, 0.035, 24, WHITE, 1))
		)
	),
	hat("Halo", 3, CHEST, 0.78, hoop(-0.22, 0.86, 0.24, 0.07, 14, rgb(255, 226, 110))),
	hat(
		"Wizard",
		4,
		CHEST,
		1.04,
		join(
			{
				box(0, -0.06, 0.54, 0.54, 45, rgb(76, 66, 190), -2),
				box(0.05, -0.45, 0.14, 0.14, 45, rgb(76, 66, 190), -2),
			},
			brim(0, 0.98, 0.14, rgb(58, 48, 156), 1),
			{
				box(0, -0.1, 0.6, 0.07, 0, GOLD, 2),
				box(-0.12, -0.2, 0.075, 0.075, 45, rgb(255, 226, 120), 1),
				box(0.1, -0.24, 0.1, 0.1, 45, rgb(255, 226, 120), 1),
				box(0.1, -0.24, 0.1, 0.1, 0, rgb(255, 226, 120), 1),
				disc(-0.02, -0.34, 0.03, WHITE, 1),
			}
		)
	),
	hat(
		"Viking",
		4,
		CHEST,
		1.02,
		join(
			mirror(box(0.42, -0.1, 0.14, 0.24, 48, CREAM, -2)),
			mirror(box(0.49, -0.25, 0.11, 0.24, 4, CREAM, -2)),
			mirror(box(0.49, -0.37, 0.078, 0.078, 49, CREAM, -2)),
			{ disc(0, 0.12, 0.42, rgb(150, 164, 192), -1), box(0, -0.13, 0.09, 0.34, 0, rgb(202, 142, 66), 1) },
			brim(0.01, 0.82, 0.11, rgb(202, 142, 66), 1),
			{ disc(0, 0.01, 0.035, GOLD, 2), disc(0.28, 0.01, 0.035, GOLD, 2), disc(-0.28, 0.01, 0.035, GOLD, 2) }
		)
	),
	hat("Blaze", 5, CHEST, 0.96, {
		box(0, -0.12, 0.44, 0.44, 45, rgb(255, 92, 40), -2),
		box(-0.26, -0.02, 0.34, 0.34, 40, rgb(255, 92, 40), -2),
		box(0.26, -0.02, 0.34, 0.34, 50, rgb(255, 92, 40), -2),
		box(0, -0.07, 0.3, 0.3, 45, rgb(255, 178, 48), -1),
		box(-0.23, 0.01, 0.21, 0.21, 40, rgb(255, 178, 48), -1),
		box(0.23, 0.01, 0.21, 0.21, 50, rgb(255, 178, 48), -1),
		box(0, -0.06, 0.15, 0.15, 45, rgb(255, 240, 160), 1),
		box(-0.12, -0.42, 0.07, 0.07, 45, rgb(255, 178, 48), 1),
		box(0.2, -0.36, 0.055, 0.055, 45, rgb(255, 178, 48), 1),
	}),

	-- Gachapon -------------------------------------------------------------------
	hat(
		"BunnyEars",
		3,
		gacha(1),
		0.84,
		join(
			mirror(box(0.2, -0.24, 0.18, 0.38, 8, WHITE, -2)),
			mirror(disc(0.2265, -0.428, 0.09, WHITE, -2)),
			mirror(box(0.2, -0.22, 0.085, 0.34, 8, rgb(255, 158, 190), -1)),
			mirror(disc(0.2236, -0.388, 0.0425, rgb(255, 158, 190), -1))
		)
	),
	hat(
		"ChefHat",
		3,
		gacha(2),
		0.86,
		join(mirror(disc(0.24, -0.34, 0.19, WHITE, -1)), {
			disc(0, -0.42, 0.22, WHITE, -1),
			box(0, -0.2, 0.6, 0.34, 0, WHITE, -1),
			box(-0.13, -0.2, 0.025, 0.24, 6, rgb(206, 214, 232), 1),
			box(0.13, -0.2, 0.025, 0.24, -6, rgb(206, 214, 232), 1),
		}, brim(0, 0.68, 0.14, rgb(230, 235, 246), 2))
	),
	hat(
		"Horns",
		2,
		gacha(3),
		0.92,
		join(
			mirror(disc(0.28, 0.03, 0.13, rgb(226, 48, 72), -1)),
			mirror(box(0.33, -0.1, 0.17, 0.22, 16, rgb(226, 48, 72), -1)),
			mirror(box(0.3603, -0.2057, 0.12, 0.12, 61, rgb(226, 48, 72), -1)),
			mirror(box(0.315, -0.09, 0.045, 0.2, 16, rgb(255, 122, 122), 1))
		)
	),
	hat(
		"Propeller",
		3,
		gacha(4),
		0.86,
		join(
			{ disc(0, 0.05, 0.34, rgb(236, 62, 82), -2), box(0, -0.1, 0.2, 0.34, 0, rgb(255, 206, 70), -1) },
			brim(0.02, 0.76, 0.1, rgb(60, 132, 250), 1),
			{
				box(0, -0.33, 0.05, 0.14, 0, rgb(120, 130, 160), -1),
				box(-0.2, -0.41, 0.34, 0.09, 7, rgb(70, 214, 240), 1),
				box(0.2, -0.41, 0.34, 0.09, -7, rgb(70, 214, 240), 1),
				disc(0, -0.41, 0.06, GOLD, 2),
			}
		)
	),

	-- Pass -----------------------------------------------------------------------
	hat(
		"Snorkel",
		2,
		pass(1),
		0.82,
		join({
			box(0.4, -0.2, 0.09, 0.6, 0, rgb(255, 122, 60), -1),
			box(0.4, -0.48, 0.09, 0.1, 0, rgb(250, 250, 255), 1),
			box(0, 0.12, 0.62, 0.26, 0, rgb(30, 40, 74), 1),
			box(0, 0.12, 0.54, 0.19, 0, rgb(126, 220, 255), 2),
			box(-0.13, 0.12, 0.06, 0.19, 24, rgb(214, 246, 255), 3),
		}, mirror(disc(0.31, 0.12, 0.13, rgb(30, 40, 74), 1)), mirror(disc(0.27, 0.12, 0.095, rgb(126, 220, 255), 2)))
	),
	hat(
		"Coralline",
		3,
		pass(1),
		0.86,
		join(
			{
				box(0, -0.18, 0.1, 0.44, 0, rgb(255, 110, 130), -1),
				disc(0, -0.41, 0.065, rgb(255, 150, 160), -1),
				box(-0.13, -0.22, 0.08, 0.3, -38, rgb(255, 110, 130), -1),
				disc(-0.23, -0.35, 0.055, rgb(255, 150, 160), -1),
				box(0.14, -0.16, 0.08, 0.32, 42, rgb(255, 110, 130), -1),
				disc(0.25, -0.28, 0.055, rgb(255, 150, 160), -1),
			},
			mirror(box(0.27, -0.05, 0.075, 0.26, 8, rgb(255, 156, 96), -1)),
			mirror(disc(0.29, -0.19, 0.05, rgb(255, 190, 140), -1))
		)
	),
	hat(
		"Submarine",
		4,
		pass(1),
		0.9,
		join(mirror(disc(0.24, -0.16, 0.17, rgb(255, 200, 48), 1)), {
			box(0, -0.16, 0.48, 0.34, 0, rgb(255, 200, 48), 1),
			box(0, -0.37, 0.2, 0.12, 0, rgb(228, 160, 30), 1),
			box(0.03, -0.48, 0.045, 0.14, 0, rgb(150, 164, 192), 1),
			box(0.075, -0.54, 0.13, 0.05, 0, rgb(150, 164, 192), 1),
			box(-0.45, -0.16, 0.05, 0.24, 0, rgb(150, 164, 192), 1),
			disc(-0.17, -0.17, 0.085, rgb(228, 160, 30), 2),
			disc(0.03, -0.17, 0.085, rgb(228, 160, 30), 2),
			disc(0.23, -0.17, 0.085, rgb(228, 160, 30), 2),
			disc(-0.17, -0.17, 0.058, rgb(120, 220, 255), 3),
			disc(0.03, -0.17, 0.058, rgb(120, 220, 255), 3),
			disc(0.23, -0.17, 0.058, rgb(120, 220, 255), 3),
		})
	),
	hat(
		"Antennae",
		2,
		pass(2),
		0.76,
		join(
			mirror(box(0.17, -0.18, 0.055, 0.36, 18, rgb(92, 190, 120), -1)),
			mirror(disc(0.225, -0.38, 0.105, rgb(150, 250, 120), 1)),
			mirror(disc(0.2, -0.41, 0.035, rgb(232, 255, 216), 2))
		)
	),
	hat("Saturn", 3, pass(2), 0.84, {
		disc(0, -0.28, 0.21, rgb(255, 170, 96), 1),
		box(-0.01, -0.36, 0.34, 0.05, 0, rgb(255, 204, 148), 2),
		box(0, -0.2, 0.36, 0.045, 0, rgb(226, 128, 74), 2),
		box(0, -0.28, 0.72, 0.065, -20, rgb(255, 238, 190), 3),
		disc(0.33, -0.5, 0.055, rgb(214, 222, 246), 1),
		disc(-0.34, -0.42, 0.03, rgb(214, 222, 246), 1),
	}),
	hat(
		"Rocket",
		4,
		pass(2),
		0.7,
		join({
			box(0, -0.62, 0.198, 0.198, 45, rgb(236, 62, 84), 1),
			box(0, -0.38, 0.28, 0.48, 0, rgb(244, 247, 255), 2),
			disc(0, -0.44, 0.095, rgb(90, 108, 160), 3),
			box(0, -0.2, 0.28, 0.06, 0, rgb(236, 62, 84), 3),
			box(0, -0.12, 0.19, 0.19, 45, rgb(255, 160, 48), 1),
		}, mirror(box(0.16, -0.2, 0.19, 0.19, 45, rgb(236, 62, 84), 1)))
	),
	hat("Cherries", 2, pass(3), 0.7, {
		box(-0.09, -0.32, 0.035, 0.34, 26, rgb(92, 170, 74), 1),
		box(0.1, -0.33, 0.035, 0.34, -22, rgb(92, 170, 74), 1),
		disc(-0.18, -0.12, 0.17, rgb(232, 40, 70), 2),
		disc(0.19, -0.13, 0.17, rgb(232, 40, 70), 2),
		disc(-0.24, -0.18, 0.045, rgb(255, 170, 184), 3),
		disc(0.13, -0.19, 0.045, rgb(255, 170, 184), 3),
		box(0.12, -0.5, 0.17, 0.17, 45, rgb(110, 206, 92), 2),
		disc(0.05, -0.49, 0.07, rgb(110, 206, 92), 2),
	}),
	hat(
		"Cupcake",
		3,
		pass(3),
		0.76,
		join(
			{ box(0, -0.06, 0.5, 0.2, 0, rgb(120, 200, 240), 1) },
			mirror(box(0.1, -0.06, 0.045, 0.2, 0, rgb(222, 244, 255), 2)),
			mirror(disc(0.18, -0.2, 0.15, rgb(255, 176, 208), 3)),
			{
				disc(0, -0.2, 0.15, rgb(255, 176, 208), 3),
				disc(0, -0.33, 0.17, rgb(255, 202, 224), 3),
				disc(0, -0.5, 0.075, rgb(232, 40, 70), 3),
			}
		)
	),
	hat("IceCream", 4, pass(3), 0.8, {
		box(0, -0.36, 0.4, 0.4, 45, rgb(232, 172, 98), 1),
		box(-0.07, -0.43, 0.025, 0.3, 45, rgb(196, 130, 64), 2),
		box(0.07, -0.43, 0.025, 0.3, -45, rgb(196, 130, 64), 2),
		disc(0, -0.12, 0.29, rgb(255, 170, 200), 2),
		disc(-0.24, 0, 0.1, rgb(255, 170, 200), 2),
		disc(0, 0.12, 0.1, rgb(255, 170, 200), 2),
		disc(0.24, 0.01, 0.1, rgb(255, 170, 200), 2),
		box(-0.12, -0.18, 0.04, 0.11, 40, rgb(110, 226, 255), 3),
		box(0.1, -0.22, 0.04, 0.11, -30, rgb(255, 240, 120), 3),
		box(0.14, -0.04, 0.04, 0.11, 70, WHITE, 3),
		box(-0.04, -0.03, 0.04, 0.11, 10, rgb(150, 250, 170), 3),
	}),

	-- Packs ----------------------------------------------------------------------
	hat(
		"Mohawk",
		4,
		pack(1),
		0.86,
		join(
			{ box(0, -0.14, 0.34, 0.34, 45, rgb(255, 56, 196), -2) },
			mirror(box(0.17, -0.1, 0.29, 0.29, 52, rgb(60, 255, 226), -1)),
			mirror(box(0.32, 0, 0.24, 0.24, 60, rgb(255, 240, 96), -2)),
			{ box(0, -0.12, 0.17, 0.17, 45, rgb(255, 190, 236), -1) }
		)
	),
	hat(
		"Laurel",
		4,
		pack(2),
		1.04,
		join(laurel(0.055, -55, rgb(255, 214, 92)), laurel(-0.05, -125, rgb(232, 170, 48)), {
			disc(0, -0.01, 0.1, rgb(255, 236, 156), 2),
			disc(0, -0.01, 0.07, rgb(236, 62, 84), 3),
		})
	),
	hat(
		"Katanas",
		4,
		pack(3),
		1.1,
		join(
			mirror(box(0.27, -0.06, 0.07, 0.5, 42, rgb(206, 214, 232), -2)),
			mirror(box(0.355, -0.155, 0.19, 0.05, 42, GOLD, -1)),
			mirror(box(0.43, -0.238, 0.07, 0.18, 42, rgb(214, 44, 66), -1)),
			mirror(disc(0.497, -0.312, 0.045, GOLD, -1))
		)
	),

	-- The weekly cup -------------------------------------------------------------
	hat("Wings", 4, cup(3), 1.25, wings(WHITE, rgb(178, 206, 255))),
}

return LIST
