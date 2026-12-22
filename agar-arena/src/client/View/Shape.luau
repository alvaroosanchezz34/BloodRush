--!strict
--[[
	Shape
	A disc or a box drawn on a Canvas. It remembers how its parts are, so that nothing is
	changed twice, and creates them when they are needed for the first time.
]]

local Canvas = require(script.Parent.Canvas)
local Parts = require(script.Parent.Parts)

local SIZE_TOLERANCE = 0.002 -- relative change of size too small to be worth applying
local MIN_SIZE = 0.05

-- Pixels of radius from which a disc needs two and three parts to look round.
local TWO_PARTS = 45
local THREE_PARTS = 150

local Shape = {}
Shape.__index = Shape

export type Shape = typeof(setmetatable(
	{} :: {
		_name: string,
		_round: boolean,
		_neon: boolean,
		_parent: Instance,
		_parts: { Part },
		_drawn: number, -- parts that are in their place now
		_color: Color3,
		_transparency: number, -- of the whole shape
		_width: number,
		_length: number,
	},
	Shape
))

function Shape.new(parent: Instance, name: string, round: boolean, neon: boolean?): Shape
	return setmetatable({
		_name = name,
		_round = round,
		_neon = neon == true,
		_parent = parent,
		_parts = {} :: { Part },
		_drawn = 0,
		_color = Color3.new(1, 1, 1),
		_transparency = 0,
		_width = 0,
		_length = 0,
	}, Shape)
end

-- Several parts in the same place let less light through than one, so each one of them has
-- to be more transparent.
function Shape._applyTransparency(self: Shape, count: number)
	local each = self._transparency ^ (1 / math.max(count, 1))
	for _, part in self._parts do
		part.Transparency = each
	end
end

function Shape.Paint(self: Shape, color: Color3, transparency: number?)
	if color ~= self._color then
		self._color = color
		for _, part in self._parts do
			part.Color = color
		end
	end
	local value = transparency or 0
	if math.abs(value - self._transparency) > 0.004 then
		self._transparency = value
		self:_applyTransparency(self._drawn)
	end
end

function Shape._resize(self: Shape, width: number, length: number)
	self._width, self._length = width, length
	local size = if self._round then Parts.discSize(width / 2) else Vector3.new(width, Parts.THICKNESS, length)
	for _, part in self._parts do
		part.Size = size
	end
end

function Shape._show(self: Shape, canvas: Canvas.Canvas, count: number)
	for index = #self._parts + 1, count do
		local part = if self._round
			then Parts.disc(self._name, self._color, self._neon)
			else Parts.box(self._name, self._color, self._neon)
		part.Size = if self._round
			then Parts.discSize(self._width / 2)
			else Vector3.new(self._width, Parts.THICKNESS, self._length)
		part.Parent = self._parent
		self._parts[index] = part
	end
	for index = count + 1, self._drawn do
		canvas:Move(self._parts[index], Parts.PARKED)
	end
	self._drawn = count
	self:_applyTransparency(count)
end

local function differs(a: number, b: number): boolean
	return math.abs(a - b) > SIZE_TOLERANCE * a
end

function Shape._draw(self: Shape, width: number, length: number)
	if differs(width, self._width) or differs(length, self._length) then
		self:_resize(width, length)
	end
end

-- Draws a disc centred on (x, z). `maxParts` limits how many parts can form it.
function Shape.Disc(
	self: Shape,
	canvas: Canvas.Canvas,
	height: number,
	x: number,
	z: number,
	radius: number,
	maxParts: number?
)
	local place, scale = canvas:Locate(x, z, height)
	local pixels = radius * canvas.PixelsPerStud
	local count = if pixels < TWO_PARTS then 1 elseif pixels < THREE_PARTS then 2 else 3
	count = math.min(count, maxParts or 1)
	if count ~= self._drawn then
		self:_show(canvas, count)
	end
	local diameter = math.max(2 * radius * scale, MIN_SIZE)
	self:_draw(diameter, diameter)
	for index = 1, count do
		canvas:Move(self._parts[index], place * Parts.DISC_TURNS[index])
	end
end

-- Draws a box centred on (x, z), turned `angle` radians clockwise.
function Shape.Box(
	self: Shape,
	canvas: Canvas.Canvas,
	height: number,
	x: number,
	z: number,
	width: number,
	length: number,
	angle: number
)
	local place, scale = canvas:Locate(x, z, height)
	if self._drawn == 0 then
		self:_show(canvas, 1)
	end
	self:_draw(math.max(width * scale, MIN_SIZE), math.max(length * scale, MIN_SIZE))
	canvas:Move(self._parts[1], place * CFrame.Angles(0, -angle, 0))
end

function Shape.Hide(self: Shape, canvas: Canvas.Canvas)
	if self._drawn > 0 then
		self:_show(canvas, 0)
	end
end

function Shape.Destroy(self: Shape)
	for _, part in self._parts do
		part:Destroy()
	end
	table.clear(self._parts)
	self._drawn = 0
end

-- The part on which interface can be hung, or nil when the shape has never been drawn.
function Shape.Anchor(self: Shape): Part?
	return self._parts[1]
end

return Shape
