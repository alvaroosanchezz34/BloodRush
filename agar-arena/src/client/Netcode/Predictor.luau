--!strict
--[[
	Predictor
	History of the player's own cells: how they were and what the player wanted on each of
	the last ticks. When the server disagrees with a past state, that state is replaced and
	everything done since then is simulated again on top of it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Body = require(Shared.Simulation.Body)
local Ground = require(Shared.Simulation.Ground)
local Intent = require(Shared.Simulation.Intent)

local SIZE = 128 -- ticks remembered, more than four seconds
local TOLERANCE = Config.Net.CorrectionTolerance
local MASS_TOLERANCE = 1e-6 -- relative; masses travel as 32-bit floats

type Entry = {
	StateTick: number, -- tick this entry's body belongs to, -1 when empty
	Body: Body.Body,
	IntentTick: number,
	Intent: Intent.Intent,
}

local Predictor = {
	SIZE = SIZE,
}
Predictor.__index = Predictor

export type Predictor = typeof(setmetatable(
	{} :: {
		Tick: number, -- newest simulated tick
		Ground: Ground.Ground, -- the arena where the cells are
		_entries: { Entry },
		_observer: Body.Observer, -- told about each tick, but only the first time
	},
	Predictor
))

function Predictor.new(ground: Ground.Ground, observer: Body.Observer): Predictor
	local entries = table.create(SIZE) :: { Entry }
	for index = 1, SIZE do
		entries[index] = {
			StateTick = -1,
			Body = Body.new(),
			IntentTick = -1,
			Intent = { X = 0, Z = 0, Actions = 0 },
		}
	end
	return setmetatable({ Tick = 0, Ground = ground, _entries = entries, _observer = observer }, Predictor)
end

function Predictor._entry(self: Predictor, tick: number): Entry
	return self._entries[tick % SIZE + 1]
end

-- True when the state of `tick` is still in the history.
function Predictor.Has(self: Predictor, tick: number): boolean
	return tick <= self.Tick and self:_entry(tick).StateTick == tick
end

-- What the player wanted on `tick`, or nil when it is not in the history.
function Predictor.IntentAt(self: Predictor, tick: number): Intent.Intent?
	local entry = self:_entry(tick)
	return if entry.IntentTick == tick then entry.Intent else nil
end

-- The cells after the newest tick.
function Predictor.Current(self: Predictor): Body.Body
	return self:_entry(self.Tick).Body
end

-- The cells one tick before, if they are known.
function Predictor.Previous(self: Predictor): Body.Body?
	return if self:Has(self.Tick - 1) then self:_entry(self.Tick - 1).Body else nil
end

-- Starts over from a known state. Intents already recorded are kept.
function Predictor.Reset(self: Predictor, tick: number, body: Body.Body)
	for _, entry in self._entries do
		entry.StateTick = -1
	end
	local entry = self:_entry(tick)
	entry.StateTick = tick
	Body.copy(body, entry.Body)
	self.Tick = tick
end

function Predictor._advance(self: Predictor, intent: Intent.Intent, observer: Body.Observer?)
	local before, tick = self:Current(), self.Tick + 1
	local entry = self:_entry(tick)
	Body.copy(before, entry.Body)
	-- Set first, because the observer can ask for it.
	self.Tick, entry.StateTick = tick, tick
	Body.step(entry.Body, tick, intent, self.Ground, observer)
end

-- Simulates the next tick with a new intent.
function Predictor.Step(self: Predictor, x: number, z: number, actions: number)
	local tick = self.Tick + 1
	local entry = self:_entry(tick)
	entry.IntentTick = tick
	entry.Intent.X, entry.Intent.Z, entry.Intent.Actions = x, z, actions
	self:_advance(entry.Intent, self._observer)
end

-- Simulates up to `tick` with the recorded intents, and going to (x, z) where there is none.
function Predictor.FastForward(self: Predictor, tick: number, x: number, z: number)
	while self.Tick < tick do
		local intent = self:IntentAt(self.Tick + 1)
		if intent then
			self:_advance(intent)
		else
			self:Step(x, z, 0)
		end
	end
end

-- Compares the prediction of `tick` with what the server says. The first result is true
-- when some cell is in another place; the second one, when they are not the same cells or
-- do not have the same mass, which cannot always be predicted. Requires Has(tick).
function Predictor.Compare(self: Predictor, tick: number, body: Body.Body): (boolean, boolean)
	local predicted = self:_entry(tick).Body
	local misplaced = false
	local changed = #predicted.Pieces ~= #body.Pieces
		or predicted.NextSlot ~= body.NextSlot
		or math.max(predicted.ThrowTick, tick) ~= math.max(body.ThrowTick, tick)
	for _, piece in body.Pieces do
		local same = Body.find(predicted, piece.Slot)
		if same == nil then
			changed = true
		else
			if (same.X - piece.X) ^ 2 + (same.Z - piece.Z) ^ 2 > TOLERANCE * TOLERANCE then
				misplaced = true
			end
			if
				math.abs(same.Mass - piece.Mass) > MASS_TOLERANCE * piece.Mass
				or math.max(same.MergeTick, tick) ~= math.max(piece.MergeTick, tick)
			then
				changed = true
			end
		end
	end
	return misplaced, changed
end

-- Replaces the state of `tick` and simulates every tick since then again.
function Predictor.Replay(self: Predictor, tick: number, body: Body.Body)
	local newest = self.Tick
	Body.copy(body, self:_entry(tick).Body)
	self.Tick = tick
	while self.Tick < newest do
		local intent = self:IntentAt(self.Tick + 1)
		if intent == nil then
			break -- it cannot happen: every tick is simulated with an intent
		end
		self:_advance(intent)
	end
end

return Predictor
