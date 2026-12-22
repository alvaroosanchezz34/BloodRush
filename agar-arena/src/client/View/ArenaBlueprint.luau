--!strict
--[[
	ArenaBlueprint
	Lists the pieces that form the arena of a mode, as plain data computed from its radius,
	its colours and Config.Arena. The whole arena is about 400 parts, whatever happens in it.

	Pieces are stacked in levels a fixed distance apart, so two of them never share the
	same height where they overlap (that would flicker). All of them are under level 0, the
	playing surface: the camera has perspective, and what is higher or lower than that
	surface looks out of place towards the edges of the screen. Between the floor and the
	ring there is room for the whirlpools, which are drawn by their own controller.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Modes = require(ReplicatedStorage.Shared.Config.Modes)

local ARENA = Config.Arena

local LEVEL = 0.15 -- studs between levels
local MAX_PART_SIZE = 2048 -- Roblox limit per axis
local RING_LEVEL = -1
local WHIRLPOOL_LEVEL = -8 -- the lowest one that whirlpools can use; the ring is the limit
local CENTER_LEVEL = WHIRLPOOL_LEVEL - 1
local GRID_LEVEL = CENTER_LEVEL - 2
local FLOOR_LEVEL = GRID_LEVEL - 2 - ARENA.Bands
local BACKDROP_LEVEL = FLOOR_LEVEL - 40
local GLOW_WIDTH = 210 -- how far the glow reaches outside the ring
local GLOW_STEPS = 16

type Palette = typeof(Config.Theme.Arenas.Classic)

export type Piece = {
	Name: string,
	Round: boolean, -- a disc of diameter SizeX, or a box
	X: number,
	Z: number,
	Level: number, -- height of the upper face, in levels
	SizeX: number,
	SizeZ: number,
	Angle: number, -- around the vertical axis, in radians
	Color: Color3,
	Neon: boolean,
}

local ArenaBlueprint = {
	LEVEL = LEVEL,
	WHIRLPOOL_LEVEL = WHIRLPOOL_LEVEL,
	-- How far some pieces go beyond the border, hidden by the ring.
	FLOOR_REACH = ARENA.Border.Width * 0.7,
	LINE_REACH = ARENA.Border.Width / 2,
}

local function disc(name: string, radius: number, level: number, color: Color3): Piece
	local size = math.min(radius * 2, MAX_PART_SIZE)
	return {
		Name = name,
		Round = true,
		X = 0,
		Z = 0,
		Level = level,
		SizeX = size,
		SizeZ = size,
		Angle = 0,
		Color = color,
		Neon = false,
	}
end

local function box(
	name: string,
	x: number,
	z: number,
	level: number,
	sizeX: number,
	sizeZ: number,
	color: Color3
): Piece
	return {
		Name = name,
		Round = false,
		X = x,
		Z = z,
		Level = level,
		SizeX = sizeX,
		SizeZ = sizeZ,
		Angle = 0,
		Color = color,
		Neon = false,
	}
end

-- Colour of the ring at `position` (0 to 1 around the circle).
local function auroraColor(stops: { Color3 }, position: number): Color3
	local scaled = position * #stops
	local index = math.floor(scaled)
	local from = stops[index % #stops + 1]
	local to = stops[(index + 1) % #stops + 1]
	return from:Lerp(to, scaled - index)
end

local function addBackdrop(pieces: { Piece }, radius: number, colors: Palette)
	local half = MAX_PART_SIZE / 2
	for _, corner in { { -half, -half }, { half, -half }, { -half, half }, { half, half } } do
		local x, z = corner[1], corner[2]
		table.insert(pieces, box("Void", x, z, BACKDROP_LEVEL, MAX_PART_SIZE, MAX_PART_SIZE, colors.Void))
	end
	for step = 1, GLOW_STEPS do
		local reach = ARENA.Border.Width + GLOW_WIDTH * (1 - (step - 1) / GLOW_STEPS)
		local color = colors.Void:Lerp(colors.Glow, step / GLOW_STEPS)
		table.insert(pieces, disc("Glow", radius + reach, BACKDROP_LEVEL + step * 2, color))
	end
end

local function addFloor(pieces: { Piece }, radius: number, colors: Palette)
	-- The floor continues a little under the ring to leave no gap.
	table.insert(pieces, disc("Floor", radius + ArenaBlueprint.FLOOR_REACH, FLOOR_LEVEL, colors.FloorEdge))
	for band = 1, ARENA.Bands do
		local color = colors.FloorEdge:Lerp(colors.FloorCenter, band / ARENA.Bands)
		table.insert(pieces, disc("Floor", radius * (1 - band / (ARENA.Bands + 1)), FLOOR_LEVEL + band, color))
	end
end

local function addGrid(pieces: { Piece }, radius: number, colors: Palette)
	local grid = ARENA.Grid
	local last = math.ceil(radius / grid.Spacing) - 1
	local reach = radius + ArenaBlueprint.LINE_REACH
	for line = -last, last do
		local offset = line * grid.Spacing
		local length = 2 * math.sqrt(reach * reach - offset * offset)
		local major = line % grid.MajorEvery == 0
		local name = if major then "MajorLine" else "Line"
		local width = if major then grid.MajorLineWidth else grid.LineWidth
		local level = if major then GRID_LEVEL else GRID_LEVEL - 1
		local color = if major then colors.MajorGridLine else colors.GridLine
		table.insert(pieces, box(name, offset, 0, level, width, length, color))
		table.insert(pieces, box(name, 0, offset, level, length, width, color))
	end
end

local function addCenter(pieces: { Piece }, colors: Palette)
	local radius = ARENA.Grid.Spacing * 0.6
	table.insert(pieces, disc("CenterRing", radius, CENTER_LEVEL - 1, colors.MajorGridLine))
	table.insert(pieces, disc("CenterFill", radius - ARENA.Grid.MajorLineWidth, CENTER_LEVEL, colors.FloorCenter))
end

-- Where a segment of the ring goes when the border is at `radius`: X, Z, level and angle.
-- Neighbours overlap on the inside, so they alternate between two heights. `order` is the
-- position of the segment among the ones that are drawn.
function ArenaBlueprint.segment(index: number, order: number, radius: number): (number, number, number, number)
	local angle = 2 * math.pi * index / ARENA.Border.Segments
	local middle = radius + ARENA.Border.Width / 2
	return middle * math.cos(angle), middle * math.sin(angle), RING_LEVEL + order % 2 * 0.25, -angle
end

local function addBorder(pieces: { Piece }, radius: number, colors: Palette)
	local border = ARENA.Border
	-- Long enough for the outer corners of neighbours to meet.
	local length = 2 * (radius + border.Width) * math.tan(math.pi / border.Segments)
	for index = 1, border.Segments do
		local x, z, level, angle = ArenaBlueprint.segment(index, index, radius)
		local color = auroraColor(colors.Aurora, index / border.Segments)
		local piece = box("Border", x, z, level, border.Width, length, color)
		piece.Angle = angle
		piece.Neon = true
		table.insert(pieces, piece)
	end
end

function ArenaBlueprint.build(rules: Modes.Mode): { Piece }
	local radius, colors = rules.Radius, Config.Theme.Arenas[rules.Id]
	local pieces: { Piece } = {}
	addBackdrop(pieces, radius, colors)
	addFloor(pieces, radius, colors)
	addGrid(pieces, radius, colors)
	addCenter(pieces, colors)
	addBorder(pieces, radius, colors)
	return pieces
end

return ArenaBlueprint
