--!strict
--[[
	Config.Glyphs
	The marks that trails and bursts leave behind (Config.Trails and Config.Bursts), one unit
	wide and centred on zero (see Figure). Tones are relative to the colour with which each
	one is drawn.
]]

local Figure = require(script.Parent.Figure)

local function disc(x: number, z: number, radius: number, tone: number?, layer: number?): Figure.Shape
	return Figure.disc(x, z, radius, tone or 0, layer)
end

local function box(
	x: number,
	z: number,
	width: number,
	length: number,
	angle: number,
	tone: number?,
	layer: number?
): Figure.Shape
	return Figure.box(x, z, width, length, angle, tone or 0, layer)
end

local LIST: { [string]: { Figure.Shape } } = {
	Drop = { disc(0, 0, 0.5) },
	Bubble = { disc(0, 0, 0.5), disc(-0.17, -0.17, 0.13, 0.75, 2) },
	Spark = { box(0, 0, 0.62, 0.62, 45) },
	Pixel = { box(0, 0, 0.8, 0.8, 0) },
	Twinkle = { box(0, 0, 0.17, 1, 0, 0.2), box(0, 0, 0.17, 1, 90, 0.2), box(0, 0, 0.36, 0.36, 45, 0.5) },
	Star = { box(0, 0, 0.64, 0.64, 0), box(0, 0, 0.64, 0.64, 45) },
	Heart = { box(0, 0.09, 0.5, 0.5, 45), disc(-0.177, -0.087, 0.25), disc(0.177, -0.087, 0.25) },
	Leaf = { disc(0, 0.1, 0.32), box(0, -0.12, 0.45, 0.45, 45), box(0, 0.1, 0.06, 0.8, 0, -0.35, 2) },
	Paw = { disc(0, 0.16, 0.27), disc(-0.33, -0.12, 0.14), disc(0, -0.29, 0.15), disc(0.33, -0.12, 0.14) },
	Snow = { box(0, 0, 0.13, 1, 0), box(0, 0, 0.13, 1, 60), box(0, 0, 0.13, 1, 120) },
	Coin = { disc(0, 0, 0.5), disc(0, 0, 0.36, 0.45, 2), box(0, 0, 0.14, 0.4, 0, -0.15, 3) },
	Candy = { box(-0.36, 0, 0.27, 0.27, 45, 0.35), box(0.36, 0, 0.27, 0.27, 45, 0.35), disc(0, 0, 0.3, 0, 2) },
	Popcorn = { disc(-0.2, 0.06, 0.26), disc(0.2, 0.08, 0.25, -0.08), disc(0.02, -0.18, 0.27, 0.3) },
	Gear = { box(0, 0, 0.72, 0.72, 0), box(0, 0, 0.72, 0.72, 45), disc(0, 0, 0.2, -0.7, 2) },
	Fish = { box(0.3, 0, 0.36, 0.36, 45, -0.2), disc(-0.1, 0, 0.34, 0, 2), disc(-0.24, -0.08, 0.07, -0.85, 3) },
	Ghost = { disc(0, -0.12, 0.36), box(0, 0.16, 0.72, 0.5, 0), box(0, -0.14, 0.34, 0.12, 0, -0.85, 2) },
	Medal = {
		box(-0.14, -0.29, 0.2, 0.4, 20, -0.4),
		box(0.14, -0.29, 0.2, 0.4, -20, -0.4),
		disc(0, 0.16, 0.34, 0, 2),
		disc(0, 0.16, 0.2, 0.5, 3),
	},
	Petal = { disc(0, 0.08, 0.3), box(0, -0.1, 0.42, 0.42, 45), disc(0, 0.14, 0.12, 0.4, 2) },
}

for name, shapes in LIST do
	LIST[name] = Figure.stack(shapes)
end

return LIST
