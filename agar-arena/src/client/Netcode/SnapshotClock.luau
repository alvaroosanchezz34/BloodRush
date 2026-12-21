--!strict
--[[
	SnapshotClock
	Estimates which server tick is arriving right now and gives the tick at which the other
	cells must be drawn: slightly in the past, so that there are usually two snapshots to
	move between. The estimate follows the average arrival time, so jitter is not visible.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local NET = Config.Net
local SMOOTHING = 0.1 -- weight of each new measurement
local CATCH_UP_RATE = 2 -- how quickly a measured drift is corrected (1 / seconds)
local MAX_DRIFT = 15 -- ticks; beyond this the clock jumps

local SnapshotClock = {}
SnapshotClock.__index = SnapshotClock

export type SnapshotClock = typeof(setmetatable(
	{} :: {
		_tick: number?, -- estimated tick arriving now; nil until the first snapshot
		_drift: number,
	},
	SnapshotClock
))

function SnapshotClock.new(): SnapshotClock
	return setmetatable({ _tick = nil :: number?, _drift = 0 }, SnapshotClock)
end

-- Call when a snapshot arrives.
function SnapshotClock.Observe(self: SnapshotClock, tick: number)
	local drift = if self._tick then tick - self._tick else math.huge
	if math.abs(drift) > MAX_DRIFT then
		self._tick = tick
		self._drift = 0
	else
		self._drift += (drift - self._drift) * SMOOTHING
	end
end

-- Moves forward one frame and returns the (fractional) tick to draw.
function SnapshotClock.Advance(self: SnapshotClock, dt: number): number
	if self._tick == nil then
		return 0
	end
	local correction = self._drift * (1 - math.exp(-CATCH_UP_RATE * dt))
	self._drift -= correction
	self._tick += dt * NET.TickRate + correction
	return self._tick - NET.InterpolationDelay
end

return SnapshotClock
