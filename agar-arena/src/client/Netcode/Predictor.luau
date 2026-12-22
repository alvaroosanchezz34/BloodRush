--!strict
--[[
	Predictor
	History of the player's own cell: the state and the input of the last ticks. When the
	server disagrees with a past state, that state is replaced and every input made since
	is replayed on top of it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local CellMotion = require(Shared.Simulation.CellMotion)

local SIZE = 128 -- ticks remembered, more than four seconds
local TICK_SECONDS = 1 / Config.Net.TickRate
local TOLERANCE = Config.Net.CorrectionTolerance
local MASS_TOLERANCE = 1e-6 -- relative; masses travel as 32-bit floats

type Motion = CellMotion.Motion
type Entry = {
	StateTick: number, -- tick this entry's state belongs to, -1 when empty
	State: Motion,
	InputTick: number,
	InputX: number,
	InputZ: number,
}

local Predictor = {
	SIZE = SIZE,
}
Predictor.__index = Predictor

export type Predictor = typeof(setmetatable(
	{} :: {
		Tick: number, -- newest simulated tick
		_entries: { Entry },
	},
	Predictor
))

local function copy(from: Motion, to: Motion)
	to.X, to.Z = from.X, from.Z
	to.VX, to.VZ = from.VX, from.VZ
	to.Mass = from.Mass
end

function Predictor.new(): Predictor
	local entries = table.create(SIZE) :: { Entry }
	for index = 1, SIZE do
		entries[index] = {
			StateTick = -1,
			State = { X = 0, Z = 0, VX = 0, VZ = 0, Mass = 1 },
			InputTick = -1,
			InputX = 0,
			InputZ = 0,
		}
	end
	return setmetatable({ Tick = 0, _entries = entries }, Predictor)
end

function Predictor._entry(self: Predictor, tick: number): Entry
	return self._entries[tick % SIZE + 1]
end

-- True when the state of `tick` is still in the history.
function Predictor.Has(self: Predictor, tick: number): boolean
	return tick <= self.Tick and self:_entry(tick).StateTick == tick
end

-- The direction used on `tick`; zero when it is not in the history.
function Predictor.InputAt(self: Predictor, tick: number): (number, number)
	local entry = self:_entry(tick)
	if entry.InputTick == tick then
		return entry.InputX, entry.InputZ
	end
	return 0, 0
end

-- Starts over from a known state. Inputs already recorded are kept.
function Predictor.Reset(self: Predictor, tick: number, state: Motion)
	for _, entry in self._entries do
		entry.StateTick = -1
	end
	local entry = self:_entry(tick)
	entry.StateTick = tick
	copy(state, entry.State)
	self.Tick = tick
end

function Predictor._advance(self: Predictor, inputX: number, inputZ: number)
	local tick = self.Tick + 1
	local entry = self:_entry(tick)
	copy(self:_entry(self.Tick).State, entry.State)
	CellMotion.step(entry.State, inputX, inputZ, TICK_SECONDS)
	entry.StateTick = tick
	self.Tick = tick
end

-- Simulates the next tick with a new input.
function Predictor.Step(self: Predictor, inputX: number, inputZ: number)
	local entry = self:_entry(self.Tick + 1)
	entry.InputTick = self.Tick + 1
	entry.InputX, entry.InputZ = inputX, inputZ
	self:_advance(inputX, inputZ)
end

-- Simulates up to `tick` with the recorded inputs, using the given one where there is none.
function Predictor.FastForward(self: Predictor, tick: number, inputX: number, inputZ: number)
	while self.Tick < tick do
		if self:_entry(self.Tick + 1).InputTick == self.Tick + 1 then
			self:_advance(self:InputAt(self.Tick + 1))
		else
			self:Step(inputX, inputZ)
		end
	end
end

-- True when the server has the cell in another place on `tick`. Requires Has(tick).
function Predictor.IsMisplaced(self: Predictor, tick: number, state: Motion): boolean
	local predicted = self:_entry(tick).State
	return math.sqrt((predicted.X - state.X) ^ 2 + (predicted.Z - state.Z) ^ 2) > TOLERANCE
end

-- True when the server has another mass for the cell on `tick`. Requires Has(tick).
function Predictor.HasOtherMass(self: Predictor, tick: number, state: Motion): boolean
	return math.abs(self:_entry(tick).State.Mass - state.Mass) > MASS_TOLERANCE * state.Mass
end

-- Replaces the state of `tick` and simulates every tick since then again.
function Predictor.Replay(self: Predictor, tick: number, state: Motion)
	local newest = self.Tick
	copy(state, self:_entry(tick).State)
	self.Tick = tick
	while self.Tick < newest do
		self:_advance(self:InputAt(self.Tick + 1))
	end
end

-- Position and velocity between the last two ticks; `alpha` goes from 0 to 1.
function Predictor.Sample(self: Predictor, alpha: number): (number, number, number, number)
	local current = self:_entry(self.Tick).State
	if not self:Has(self.Tick - 1) then
		return current.X, current.Z, current.VX, current.VZ
	end
	local previous = self:_entry(self.Tick - 1).State
	return previous.X + (current.X - previous.X) * alpha,
		previous.Z + (current.Z - previous.Z) * alpha,
		previous.VX + (current.VX - previous.VX) * alpha,
		previous.VZ + (current.VZ - previous.VZ) * alpha
end

function Predictor.Mass(self: Predictor): number
	return self:_entry(self.Tick).State.Mass
end

return Predictor
