--!strict
--[[
	ArenaView
	The parts of an arena (see ArenaBlueprint). They only move in the modes whose border
	closes in: then the ring comes closer, and the floor, the lines and the glow end with it.

	The ring moves on every frame, with a single engine call. The rest needs parts of another
	size, which is more expensive: the lines and the glow take turns, and nobody can see that
	they are a little late because the ring hides their ends.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Modes = require(ReplicatedStorage.Shared.Config.Modes)

local ArenaBlueprint = require(script.Parent.ArenaBlueprint)
local Parts = require(script.Parent.Parts)

local FLOOR_Y = Config.Arena.FloorY
local SEGMENTS = Config.Arena.Border.Segments
local TURNS_PER_FRAME = 12
local JUMP = 5 -- studs; when the border moves more than this at once, nothing waits for its turn

type Floor = { Parts: { BasePart }, Natural: number, Drawn: number } -- radii

local ArenaView = {}
ArenaView.__index = ArenaView

export type ArenaView = typeof(setmetatable(
	{} :: {
		_folder: Folder,
		_natural: number, -- radius of the arena when it is open
		_radius: number, -- to which everything is fitted, or is about to be
		_ring: { BasePart },
		_places: { CFrame }, -- of the ring; reused
		_floors: { Floor }, -- the discs of the floor, from the biggest to the smallest
		_turns: { (radius: number) -> () }, -- each one fits a line or a disc of the glow
		_next: number,
		_pending: number, -- turns until everything is fitted
	},
	ArenaView
))

local function placeAt(x: number, z: number, level: number, angle: number): CFrame
	local top = FLOOR_Y + level * ArenaBlueprint.LEVEL
	return CFrame.new(x, top - Parts.THICKNESS / 2, z) * CFrame.Angles(0, angle, 0)
end

local function build(piece: ArenaBlueprint.Piece, parent: Instance): { BasePart }
	local place = placeAt(piece.X, piece.Z, piece.Level, piece.Angle)
	local parts: { BasePart } = {}
	if piece.Round then
		for index, turn in Parts.DISC_TURNS do
			local part = Parts.disc(piece.Name, piece.Color, piece.Neon)
			part.Size = Parts.discSize(piece.SizeX / 2)
			part.CFrame = place * turn
			parts[index] = part
		end
	else
		local part = Parts.box(piece.Name, piece.Color, piece.Neon)
		part.Size = Vector3.new(piece.SizeX, Parts.THICKNESS, piece.SizeZ)
		part.CFrame = place
		parts[1] = part
	end
	for _, part in parts do
		part.Parent = parent
	end
	return parts
end

local function resizeDisc(parts: { BasePart }, radius: number)
	for _, part in parts do
		part.Size = Parts.discSize(math.max(radius, 0.05))
	end
end

-- What fits a line of the grid, which goes from one side of the ring to the other.
local function lineTurn(part: BasePart, piece: ArenaBlueprint.Piece): (radius: number) -> ()
	local isVertical = piece.SizeZ > piece.SizeX
	local offset, width = piece.X + piece.Z, math.min(piece.SizeX, piece.SizeZ)
	return function(radius: number)
		local reach = radius + ArenaBlueprint.LINE_REACH
		local isInside = math.abs(offset) < radius
		part.Transparency = if isInside then 0 else 1
		if isInside then
			local length = 2 * math.sqrt(reach * reach - offset * offset)
			part.Size = if isVertical
				then Vector3.new(width, Parts.THICKNESS, length)
				else Vector3.new(length, Parts.THICKNESS, width)
		end
	end
end

function ArenaView.new(rules: Modes.Mode): ArenaView
	local folder = Instance.new("Folder")
	folder.Name = "Arena"
	local ring: { BasePart }, floors: { Floor }, turns: { (radius: number) -> () } = {}, {}, {}
	for _, piece in ArenaBlueprint.build(rules) do
		local parts = build(piece, folder)
		if piece.Name == "Border" then
			table.insert(ring, parts[1])
		elseif piece.Name == "Floor" then
			table.insert(floors, { Parts = parts, Natural = piece.SizeX / 2, Drawn = piece.SizeX / 2 })
		elseif piece.Name == "Glow" then
			local reach = piece.SizeX / 2 - rules.Radius
			table.insert(turns, function(radius: number)
				resizeDisc(parts, radius + reach)
			end)
		elseif piece.Name == "Line" or piece.Name == "MajorLine" then
			table.insert(turns, lineTurn(parts[1], piece))
		end
	end
	return setmetatable({
		_folder = folder,
		_natural = rules.Radius,
		_radius = rules.Radius,
		_ring = ring,
		_places = table.create(SEGMENTS, Parts.PARKED),
		_floors = floors,
		_turns = turns,
		_next = 1,
		_pending = 0,
	}, ArenaView)
end

function ArenaView.SetParent(self: ArenaView, parent: Instance?)
	self._folder.Parent = parent
end

-- Segments always have the same length. When the ring is half as big, every other one is
-- enough to cover it, and so on.
function ArenaView._moveRing(self: ArenaView)
	local stride = 1
	while 2 * stride * self._radius <= self._natural do
		stride *= 2
	end
	for index in self._ring do
		if index % stride == 0 then
			self._places[index] = placeAt(ArenaBlueprint.segment(index, index / stride, self._radius))
		else
			self._places[index] = Parts.PARKED
		end
	end
	Workspace:BulkMoveTo(self._ring, self._places, Enum.BulkMoveMode.FireCFrameChanged)
end

-- Each disc of the floor is over the bigger ones. Those that come out of the ring are cut to
-- its size; then only the smallest of them can be seen.
function ArenaView._fitFloor(self: ArenaView)
	local limit = self._radius + ArenaBlueprint.FLOOR_REACH
	for index, floor in self._floors do
		local following = self._floors[index + 1]
		local isHidden = following ~= nil and following.Natural >= limit
		local radius = if isHidden then 0 else math.min(floor.Natural, limit)
		if radius ~= floor.Drawn then
			floor.Drawn = radius
			resizeDisc(floor.Parts, radius)
		end
	end
end

-- Puts the border at a distance from the centre. Call it on every frame.
function ArenaView.Fit(self: ArenaView, radius: number)
	local turns = TURNS_PER_FRAME
	if radius ~= self._radius then
		if math.abs(radius - self._radius) > JUMP then
			turns = #self._turns
		end
		self._radius = radius
		self._pending = #self._turns
		self:_moveRing()
		self:_fitFloor()
	end
	for _ = 1, math.min(turns, self._pending) do
		self._turns[self._next](radius)
		self._next = self._next % #self._turns + 1
		self._pending -= 1
	end
end

return ArenaView
