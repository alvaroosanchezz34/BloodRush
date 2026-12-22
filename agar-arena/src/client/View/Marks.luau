--!strict
--[[
	Marks
	Small drawings (Config.Glyphs) that last for a moment: what the cells leave behind them
	and what flies out when one is absorbed. All of them share a fixed number of shapes: it
	does not matter how many players there are, they never cost more than that.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Figure = require(ReplicatedStorage.Shared.Config.Figure)

local Canvas = require(script.Parent.Canvas)
local Shape = require(script.Parent.Shape)
local Wear = require(script.Parent.Wear)

local DRAG = 4.5 -- 1 / seconds
-- A mark shrinks in this many steps: changing the size of a part costs more than moving it.
local STEPS = 16

export type Mark = {
	Glyph: string,
	Color: Color3,
	X: number,
	Z: number,
	VX: number, -- studs per second at the start; it slows down
	VZ: number,
	Size: number, -- studs, at the start
	Angle: number, -- radians
	Spin: number, -- radians per second
	Seconds: number,
}

type Alive = {
	Mark: Mark,
	Pieces: { Figure.Shape },
	Shapes: { Shape.Shape }, -- one for each piece
	Level: number, -- first of its layers
	Age: number,
}

local Marks = {
	DRAG = DRAG,
}
Marks.__index = Marks

export type Marks = typeof(setmetatable(
	{} :: {
		_parent: Instance,
		_limit: number, -- shapes
		_levels: number,
		_transparency: number,
		_alive: { Alive },
		_free: { [boolean]: { Shape.Shape } }, -- the ones that are waiting, by Round
		_used: number, -- shapes that are being drawn
		_level: number, -- for the next mark
	},
	Marks
))

-- `limit` is how many shapes there can be, and `levels` in how many layers they are drawn:
-- marks of one layer can overlap without flickering with the ones that came just before.
function Marks.new(parent: Instance, limit: number, levels: number, transparency: number): Marks
	return setmetatable({
		_parent = parent,
		_limit = limit,
		_levels = levels,
		_transparency = transparency,
		_alive = {} :: { Alive },
		_free = { [true] = {}, [false] = {} } :: { [boolean]: { Shape.Shape } },
		_used = 0,
		_level = 0,
	}, Marks)
end

-- Adds one, unless there is no room for it.
function Marks.Add(self: Marks, mark: Mark)
	local pieces: { Figure.Shape } = Config.Glyphs[mark.Glyph]
	if self._used + #pieces > self._limit then
		return
	end
	self._used += #pieces
	local shapes: { Shape.Shape }, layers = {}, 1
	for index, piece in pieces do
		local spare = table.remove(self._free[piece.Round])
		local shape: Shape.Shape = spare or Shape.new(self._parent, "Mark", piece.Round)
		shape:Paint(Wear.ink(piece, mark.Color), self._transparency)
		shapes[index] = shape
		layers = math.max(layers, piece.Layer)
	end
	if self._level + layers > self._levels then
		self._level = 0
	end
	table.insert(self._alive, { Mark = mark, Pieces = pieces, Shapes = shapes, Level = self._level, Age = 0 })
	self._level += layers
end

function Marks._release(self: Marks, index: number, canvas: Canvas.Canvas)
	local alive = self._alive
	local gone = alive[index]
	for position, piece in gone.Pieces do
		gone.Shapes[position]:Hide(canvas)
		table.insert(self._free[piece.Round], gone.Shapes[position])
	end
	self._used -= #gone.Pieces
	alive[index] = alive[#alive]
	alive[#alive] = nil
end

-- Takes all of them away now: this same frame could need their shapes for others, and a
-- part must not be moved twice at once.
function Marks.Clear(self: Marks, canvas: Canvas.Canvas)
	for index = #self._alive, 1, -1 do
		self:_release(index, canvas)
	end
	canvas:Flush()
end

-- Moves and draws all of them, from `height` up.
function Marks.Draw(self: Marks, canvas: Canvas.Canvas, dt: number, height: number)
	local slow = math.exp(-DRAG * dt)
	for index = #self._alive, 1, -1 do
		local alive = self._alive[index]
		local mark = alive.Mark
		alive.Age += dt
		local progress = alive.Age / mark.Seconds
		if progress >= 1 then
			self:_release(index, canvas)
			continue
		end
		mark.X += mark.VX * dt
		mark.Z += mark.VZ * dt
		mark.VX *= slow
		mark.VZ *= slow
		mark.Angle += mark.Spin * dt
		local size = mark.Size * math.ceil((1 - progress * progress) * STEPS) / STEPS
		local sin, cos = math.sin(mark.Angle), math.cos(mark.Angle)
		for position, piece in alive.Pieces do
			local x = mark.X + (piece.X * cos - piece.Z * sin) * size
			local z = mark.Z + (piece.X * sin + piece.Z * cos) * size
			local level = height + (alive.Level + piece.Layer - 1) * canvas.Step
			if piece.Round then
				alive.Shapes[position]:Disc(canvas, level, x, z, piece.Width / 2 * size)
			else
				local angle = mark.Angle + math.rad(piece.Angle)
				alive.Shapes[position]:Box(canvas, level, x, z, piece.Width * size, piece.Length * size, angle)
			end
		end
	end
end

return Marks
