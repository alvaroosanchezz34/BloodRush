--!strict
--[[
	TickClock
	Decides which simulation tick the client is on. The client runs slightly ahead of the
	server, so that every input arrives just before the server needs it.

	The server reports how early inputs arrive (the lead). A small error is corrected by
	running this clock a little faster or slower, which nobody can notice. A large one is
	reported to the caller, which restarts the clock at the right distance.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local NET = Config.Net
local SMOOTHING = 0.15 -- weight of each new measurement
local SETTLE_TICKS = 8 -- after a start, for what was sent before it to finish arriving
local MAX_STEPS = NET.MaxInputLead -- older inputs would reach the server too late anyway

local TickClock = {}
TickClock.__index = TickClock

export type TickClock = typeof(setmetatable(
	{} :: {
		Rate: number, -- current speed, 1 is real time
		Alpha: number, -- progress (0 to 1) from the last tick to the next one
		Distance: number?, -- measured: ticks to stay ahead of the snapshots received
		_late: number?, -- smoothed error of the lead, in ticks; nil until it is measured
		_startTick: number,
	},
	TickClock
))

function TickClock.new(): TickClock
	return setmetatable({
		Rate = 1,
		Alpha = 0,
		Distance = nil :: number?,
		_late = nil :: number?,
		_startTick = 0,
	}, TickClock)
end

function TickClock.Start(self: TickClock, tick: number)
	self.Rate = 1
	self.Alpha = 0
	self._late = nil
	self._startTick = tick
end

-- Moves the clock forward and returns how many ticks must be simulated now.
function TickClock.Advance(self: TickClock, dt: number): number
	local elapsed = self.Alpha + dt * NET.TickRate * self.Rate
	local steps = math.floor(elapsed)
	self.Alpha = elapsed - steps
	return math.min(steps, MAX_STEPS)
end

-- Takes the lead reported by the snapshot of `serverTick`, received while the client was
-- `distance` ticks ahead of it. Returns false when the clock has to be restarted.
function TickClock.Feedback(self: TickClock, serverTick: number, distance: number, lead: number?): boolean
	-- Until the server has gone past the first tick of this run, the lead that it reports
	-- can belong to inputs sent before the clock was started.
	if lead == nil or serverTick < self._startTick + SETTLE_TICKS then
		return true
	end
	local late = NET.TargetInputLead - lead
	local wanted = distance + late
	local smoothed = if self._late then self._late + (late - self._late) * SMOOTHING else late
	self._late = smoothed

	if math.abs(smoothed) > NET.ResyncTicks then
		self.Distance = wanted
		return false
	end
	self.Distance = if self.Distance then self.Distance + (wanted - self.Distance) * SMOOTHING else wanted
	if math.abs(smoothed) > NET.LeadTolerance then
		self.Rate = 1 + math.clamp(smoothed * NET.LeadGain, -NET.MaxClockAdjust, NET.MaxClockAdjust)
	else
		self.Rate = 1
	end
	return true
end

return TickClock
