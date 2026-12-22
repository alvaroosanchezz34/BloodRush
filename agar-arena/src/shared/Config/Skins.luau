--!strict
--[[
	Config.Skins
	The looks that a player can choose. Each one is a pattern of flat discs and boxes drawn
	over the body of the cell, in tones of its colour: there are no images, so the same
	data serves for the cell in the arena and for its picture in the menu.

	Positions and sizes are fractions of the radius of the cell, seen from above: X grows
	to the right and Z downwards. Order is only the order in which they are shown.
]]

export type Shape = {
	Round: boolean, -- a disc of diameter Width, or a box of Width x Length
	X: number,
	Z: number,
	Width: number,
	Length: number,
	Angle: number, -- degrees
	Tone: number, -- from -1 (almost black) to 1 (white); 0 is the colour of the cell
	Layer: number, -- 1 or 2; the second one is drawn over the first
	Look: number, -- how much it moves towards where the cell is heading
}

export type Unlock = {
	Kind: string, -- "Level" or one of the statistics of the player
	Value: number,
}

export type Skin = {
	Id: string, -- saved with the progress of the player: never change it
	Unlock: Unlock,
	Spin: number, -- degrees per second
	Core: boolean, -- whether the nucleus is visible
	Shapes: { Shape },
}

local function disc(x: number, z: number, radius: number, tone: number, layer: number?, look: number?): Shape
	return {
		Round = true,
		X = x,
		Z = z,
		Width = radius * 2,
		Length = radius * 2,
		Angle = 0,
		Tone = tone,
		Layer = layer or 1,
		Look = look or 0,
	}
end

local function box(
	x: number,
	z: number,
	width: number,
	length: number,
	angle: number,
	tone: number,
	layer: number?
): Shape
	return {
		Round = false,
		X = x,
		Z = z,
		Width = width,
		Length = length,
		Angle = angle,
		Tone = tone,
		Layer = layer or 1,
		Look = 0,
	}
end

-- `count` copies of a shape around the centre, `distance` away from it. Boxes point outwards.
local function around(count: number, distance: number, shape: Shape, startAngle: number?): { Shape }
	local shapes: { Shape } = {}
	for index = 1, count do
		local degrees = (startAngle or 0) + 360 * index / count
		local copy = table.clone(shape)
		copy.X = distance * math.sin(math.rad(degrees))
		copy.Z = -distance * math.cos(math.rad(degrees))
		copy.Angle = degrees + shape.Angle
		table.insert(shapes, copy)
	end
	return shapes
end

local function join(...: { Shape }): { Shape }
	local shapes: { Shape } = {}
	for _, list in { ... } do
		table.move(list, 1, #list, #shapes + 1, shapes)
	end
	return shapes
end

local function skin(id: string, unlock: Unlock, spin: number, core: boolean, shapes: { Shape }): Skin
	return { Id = id, Unlock = unlock, Spin = spin, Core = core, Shapes = shapes }
end

local function level(value: number): Unlock
	return { Kind = "Level", Value = value }
end

local LIST: { Skin } = {
	skin("Classic", level(1), 0, true, {}),
	skin("Ring", level(1), 0, true, { disc(0, 0, 0.7, 0.38), disc(0, 0, 0.56, -0.08, 2) }),
	skin("Dots", level(2), 10, true, around(6, 0.6, disc(0, 0, 0.13, 0.5))),
	skin("Eyes", level(3), 0, false, {
		disc(-0.34, -0.1, 0.29, 0.95, 1, 0.18),
		disc(0.34, -0.1, 0.29, 0.95, 1, 0.18),
		disc(-0.34, -0.1, 0.14, -0.92, 2, 0.36),
		disc(0.34, -0.1, 0.14, -0.92, 2, 0.36),
	}),
	skin("Target", level(4), 0, true, { disc(0, 0, 0.72, -0.3), disc(0, 0, 0.5, 0.45, 2) }),
	skin("Clover", level(6), 14, true, around(4, 0.42, disc(0, 0, 0.27, 0.36), 45)),
	skin("Star", level(8), 18, true, {
		box(0, 0, 0.92, 0.92, 0, 0.42),
		box(0, 0, 0.92, 0.92, 45, 0.42, 2),
	}),
	skin("Flower", level(10), -12, true, around(8, 0.54, disc(0, 0, 0.21, 0.55))),
	skin(
		"Atom",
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
		level(16),
		24,
		true,
		join(around(8, 0.68, box(0, 0, 0.2, 0.26, 0, -0.45)), { disc(0, 0, 0.6, -0.45) })
	),
	skin(
		"Planet",
		level(20),
		16,
		false,
		{ disc(0, 0, 0.5, 0.3), box(0, 0, 1.62, 0.14, -24, 0.78, 2), disc(0.56, -0.5, 0.11, 0.95, 2) }
	),
	skin(
		"Galaxy",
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
	skin("Sun", level(30), 22, true, join(around(12, 0.62, box(0, 0, 0.09, 0.3, 0, 0.72)), { disc(0, 0, 0.44, 0.5) })),
	skin(
		"Hunter",
		{ Kind = "Absorbed", Value = 100 },
		-20,
		true,
		join(around(4, 0.62, box(0, 0, 0.12, 0.42, 0, -0.75)), { disc(0, 0, 0.46, -0.75), disc(0, 0, 0.38, 0.1, 2) })
	),
	skin(
		"Titan",
		{ Kind = "BestMass", Value = 2500 },
		8,
		true,
		join(around(6, 0.6, box(0, 0, 0.42, 0.42, 45, -0.62)), around(6, 0.6, box(0, 0, 0.22, 0.22, 45, 0.65, 2)))
	),
	skin(
		"Royal",
		{ Kind = "KingSeconds", Value = 300 },
		0,
		false,
		join({ box(0, 0.3, 0.92, 0.2, 0, 0.8), disc(0, 0, 0.12, -0.7, 2) }, {
			box(-0.34, 0.02, 0.3, 0.3, 45, 0.8),
			box(0, -0.08, 0.36, 0.36, 45, 0.8),
			box(0.34, 0.02, 0.3, 0.3, 45, 0.8),
		})
	),
}

return LIST
