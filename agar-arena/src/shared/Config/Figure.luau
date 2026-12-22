--!strict
--[[
	Config.Figure
	The pieces with which cosmetics are drawn. Skins, hats and the marks of trails and
	bursts are lists of flat discs and boxes: there are no images, so the same data serves
	for the arena and for the pictures of the menu.

	Seen from above: X grows to the right and Z downwards. The unit depends on what is being
	drawn (see each list). Angles are degrees, clockwise.
]]

export type Shape = {
	Round: boolean, -- a disc of diameter Width, or a box of Width x Length
	X: number,
	Z: number,
	Width: number,
	Length: number,
	Angle: number,
	Tone: number, -- from -1 (almost black) to 1 (white); 0 is the base colour
	Color: Color3?, -- instead of a tone of the base colour
	Layer: number, -- each one is drawn over the ones before; see also stack
	Look: number, -- how much it moves towards where the cell is heading
}

export type Ink = number | Color3 -- a tone or a colour

local TOUCH = 0.004 -- shapes that overlap less than this only touch each other

local Figure = {}

function Figure.disc(x: number, z: number, radius: number, ink: Ink, layer: number?, look: number?): Shape
	return {
		Round = true,
		X = x,
		Z = z,
		Width = radius * 2,
		Length = radius * 2,
		Angle = 0,
		Tone = if type(ink) == "number" then ink else 0,
		Color = if type(ink) == "number" then nil else ink,
		Layer = layer or 1,
		Look = look or 0,
	}
end

function Figure.box(
	x: number,
	z: number,
	width: number,
	length: number,
	angle: number,
	ink: Ink,
	layer: number?,
	look: number?
): Shape
	return {
		Round = false,
		X = x,
		Z = z,
		Width = width,
		Length = length,
		Angle = angle,
		Tone = if type(ink) == "number" then ink else 0,
		Color = if type(ink) == "number" then nil else ink,
		Layer = layer or 1,
		Look = look or 0,
	}
end

-- `count` copies of a shape around the centre, `distance` away from it. Boxes point outwards.
function Figure.around(count: number, distance: number, shape: Shape, startAngle: number?): { Shape }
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

-- Several lists in one.
function Figure.join(...: { Shape }): { Shape }
	local shapes: { Shape } = {}
	for _, list in { ... } do
		table.move(list, 1, #list, #shapes + 1, shapes)
	end
	return shapes
end

-- A whole drawing, turned around the centre.
function Figure.turn(degrees: number, shapes: { Shape }): { Shape }
	local sin, cos = math.sin(math.rad(degrees)), math.cos(math.rad(degrees))
	local turned: { Shape } = {}
	for index, shape in shapes do
		local copy = table.clone(shape)
		copy.X = shape.X * cos - shape.Z * sin
		copy.Z = shape.X * sin + shape.Z * cos
		copy.Angle = shape.Angle + degrees
		turned[index] = copy
	end
	return turned
end

-- The same shape on both sides.
function Figure.mirror(shape: Shape): { Shape }
	local copy = table.clone(shape)
	copy.X, copy.Angle = -shape.X, -shape.Angle
	return { shape, copy }
end

-- Half of what a shape measures along a direction.
local function extent(shape: Shape, x: number, z: number): number
	if shape.Round then
		return shape.Width / 2
	end
	local sin, cos = math.sin(math.rad(shape.Angle)), math.cos(math.rad(shape.Angle))
	return shape.Width / 2 * math.abs(x * cos + z * sin) + shape.Length / 2 * math.abs(z * cos - x * sin)
end

-- Two convex shapes do not overlap if there is some direction in which they are apart. Near
-- the corners it can say that they do when there is a little space left.
local function overlap(a: Shape, b: Shape): boolean
	local dx, dz = b.X - a.X, b.Z - a.Z
	local function areApart(x: number, z: number): boolean
		return math.abs(dx * x + dz * z) > extent(a, x, z) + extent(b, x, z) - TOUCH
	end
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance > 0 and areApart(dx / distance, dz / distance) then
		return false
	end
	for _, shape in { a, b } do
		if not shape.Round then
			local sin, cos = math.sin(math.rad(shape.Angle)), math.cos(math.rad(shape.Angle))
			if areApart(cos, sin) or areApart(-sin, cos) then
				return false
			end
		end
	end
	return true
end

-- Each layer has its own height, and two colours at the same height flicker where they
-- overlap. This raises what is over something else of its own layer, in the order of the
-- list. Negative layers are under the cell and have to stay there.
function Figure.stack(shapes: { Shape }): { Shape }
	local order: { number } = {}
	for index in shapes do
		order[index] = index
	end
	table.sort(order, function(a, b)
		return if shapes[a].Layer ~= shapes[b].Layer then shapes[a].Layer < shapes[b].Layer else a < b
	end)
	local stacked: { Shape } = table.clone(shapes)
	local excess = 0 -- how much the ones that are under the cell have gone up
	for position, index in order do
		local shape = table.clone(shapes[index])
		local isUnder = shape.Layer < 0
		for before = 1, position - 1 do
			local other = stacked[order[before]]
			if
				(shapes[order[before]].Layer < 0) == isUnder
				and other.Layer >= shape.Layer
				and overlap(shape, other)
			then
				local isSame = shape.Color == other.Color and shape.Tone == other.Tone
				shape.Layer = if isSame then other.Layer else other.Layer + 1
			end
		end
		excess = if isUnder then math.max(excess, shape.Layer + 1) else excess
		stacked[index] = shape
	end
	for index, shape in shapes do
		if shape.Layer < 0 then
			stacked[index].Layer -= excess
		end
	end
	return stacked
end

return Figure
