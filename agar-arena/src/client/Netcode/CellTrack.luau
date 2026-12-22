--!strict
--[[
	CellTrack
	Recent snapshots of a cell of somebody else. Drawing it between two of them gives a fluid
	movement. When snapshots stop arriving the cell glides on for a moment; if it turns out
	that it went elsewhere, the difference fades out instead of appearing as a jump.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local CAPACITY = 12
local TICK_RATE = Config.Net.TickRate
local MAX_EXTRAPOLATION = Config.Net.MaxExtrapolation
local CORRECTION_RATE = Config.Net.CorrectionRate
local SNAP_DISTANCE = Config.Net.SnapDistance

type Point = { Tick: number, X: number, Z: number, Radius: number }

local CellTrack = {}
CellTrack.__index = CellTrack

export type CellTrack = typeof(setmetatable(
	{} :: {
		_points: { Point }, -- oldest first
		_drawnTick: number, -- tick of the last sample
		_offsetX: number, -- what remains of past corrections
		_offsetZ: number,
	},
	CellTrack
))

function CellTrack.new(): CellTrack
	return setmetatable({ _points = {}, _drawnTick = 0, _offsetX = 0, _offsetZ = 0 }, CellTrack)
end

-- The two points around `tick` and the progress from one to the other. After the last
-- point the progress goes beyond 1, up to the extrapolation limit.
function CellTrack._segment(self: CellTrack, tick: number): (Point, Point, number)
	local points = self._points
	local count = #points
	if count == 1 or tick <= points[1].Tick then
		return points[1], points[1], 0
	end
	local upper = count
	while upper > 2 and points[upper - 1].Tick > tick do
		upper -= 1
	end
	local from, to = points[upper - 1], points[upper]
	local elapsed = math.min(tick, to.Tick + MAX_EXTRAPOLATION) - from.Tick
	return from, to, elapsed / (to.Tick - from.Tick)
end

function CellTrack._position(self: CellTrack, tick: number): (number, number)
	local from, to, progress = self:_segment(tick)
	return from.X + (to.X - from.X) * progress, from.Z + (to.Z - from.Z) * progress
end

-- Where it was on a tick, without drawing it: position and radius.
function CellTrack.At(self: CellTrack, tick: number): (number, number, number)
	local from, to, progress = self:_segment(tick)
	local x, z = self:_position(tick)
	return x, z, from.Radius + (to.Radius - from.Radius) * math.min(progress, 1)
end

-- First and last ticks that are known.
function CellTrack.FirstTick(self: CellTrack): number
	return self._points[1].Tick
end

function CellTrack.LastTick(self: CellTrack): number
	return self._points[#self._points].Tick
end

-- Adds a snapshot. They must be added in order.
function CellTrack.Push(self: CellTrack, tick: number, x: number, z: number, radius: number)
	local points = self._points
	local known = #points > 0
	local beforeX, beforeZ = 0, 0
	if known then
		beforeX, beforeZ = self:_position(self._drawnTick)
	end

	-- The oldest point is recycled, so a full track creates no garbage.
	local point: Point = if #points >= CAPACITY
		then table.remove(points, 1) :: Point
		else { Tick = 0, X = 0, Z = 0, Radius = 0 }
	point.Tick, point.X, point.Z, point.Radius = tick, x, z, radius
	table.insert(points, point)

	if known then
		local afterX, afterZ = self:_position(self._drawnTick)
		self._offsetX += beforeX - afterX
		self._offsetZ += beforeZ - afterZ
		if math.sqrt(self._offsetX ^ 2 + self._offsetZ ^ 2) > SNAP_DISTANCE then
			self._offsetX, self._offsetZ = 0, 0
		end
	end
end

-- Position, radius and velocity (studs per second) at a fractional tick. Requires at
-- least one point.
function CellTrack.Sample(self: CellTrack, tick: number): (number, number, number, number, number)
	local elapsed = math.max(tick - self._drawnTick, 0) / TICK_RATE
	local fade = math.exp(-CORRECTION_RATE * elapsed)
	self._offsetX *= fade
	self._offsetZ *= fade
	self._drawnTick = tick

	local from, to, progress = self:_segment(tick)
	local x, z = self:_position(tick)
	local radius = from.Radius + (to.Radius - from.Radius) * math.min(progress, 1)
	local perSecond = TICK_RATE / math.max(to.Tick - from.Tick, 1)
	return x + self._offsetX, z + self._offsetZ, radius, (to.X - from.X) * perSecond, (to.Z - from.Z) * perSecond
end

return CellTrack
