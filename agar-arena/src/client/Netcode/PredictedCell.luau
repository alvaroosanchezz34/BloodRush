--!strict
--[[
	PredictedCell
	The player's own cell as they see it. It answers to input without waiting for the
	server, and stays true to the server at the same time:

	  - TickClock keeps the client the right number of ticks ahead.
	  - Predictor simulates those ticks and replays them when a snapshot disagrees.
	  - The difference caused by a correction becomes an offset that fades out, so the
	    cell never jumps on screen.

	Eating is not predicted: only the server changes the mass, and the next snapshot brings
	it. The replay then puts the cell where it should be with its new speed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local InputCodec = require(Shared.Net.InputCodec)
local SnapshotCodec = require(Shared.Net.SnapshotCodec)

local Predictor = require(script.Parent.Predictor)
local TickClock = require(script.Parent.TickClock)

local NET = Config.Net
local MAX_DISTANCE = Predictor.SIZE - 28 -- leaves room for the snapshots still on their way

local PredictedCell = {}
PredictedCell.__index = PredictedCell

export type PredictedCell = typeof(setmetatable(
	{} :: {
		Active: boolean,
		X: number,
		Z: number,
		VX: number,
		VZ: number,
		Mass: number,
		Corrections: number, -- times that it was in the wrong place
		Restarts: number,
		Clock: TickClock.TickClock,
		_predictor: Predictor.Predictor,
		_inputAt: (tick: number) -> (number, number),
		_heldX: number,
		_heldZ: number,
		_offsetX: number,
		_offsetZ: number,
	},
	PredictedCell
))

function PredictedCell.new(): PredictedCell
	local predictor = Predictor.new()
	return setmetatable({
		Active = false,
		X = 0,
		Z = 0,
		VX = 0,
		VZ = 0,
		Mass = Config.Cell.StartMass,
		Corrections = 0,
		Restarts = 0,
		Clock = TickClock.new(),
		_predictor = predictor,
		_inputAt = function(tick: number)
			return predictor:InputAt(tick)
		end,
		_heldX = 0,
		_heldZ = 0,
		_offsetX = 0,
		_offsetZ = 0,
	}, PredictedCell)
end

-- Newest simulated tick.
function PredictedCell.Tick(self: PredictedCell): number
	return self._predictor.Tick
end

-- Where the newest simulated tick leaves the cell: the place where the server will have it.
function PredictedCell.Newest(self: PredictedCell): (number, number)
	local x, z = self._predictor:Sample(1)
	return x, z
end

-- Reads the simulated position, plus what remains of the last correction.
function PredictedCell._refresh(self: PredictedCell)
	local x, z, vx, vz = self._predictor:Sample(self.Clock.Alpha)
	self.X, self.Z = x + self._offsetX, z + self._offsetZ
	self.VX, self.VZ = vx, vz
	self.Mass = self._predictor:Mass()
end

-- Runs `change`, which may move the simulated cell, without moving the one on screen.
function PredictedCell._smoothly(self: PredictedCell, change: () -> ())
	local x, z = self.X, self.Z
	change()
	self._offsetX, self._offsetZ = 0, 0
	self:_refresh()
	local offsetX, offsetZ = x - self.X, z - self.Z
	if math.sqrt(offsetX * offsetX + offsetZ * offsetZ) <= NET.SnapDistance then
		self._offsetX, self._offsetZ = offsetX, offsetZ
		self:_refresh()
	end
end

function PredictedCell._start(self: PredictedCell, tick: number, state: SnapshotCodec.CellState, distance: number)
	local target = tick + math.clamp(math.round(distance), 1, MAX_DISTANCE)
	self._predictor:Reset(tick, state)
	self._predictor:FastForward(target, self._heldX, self._heldZ)
	self.Clock:Start(target)
end

-- Takes the authoritative state from a snapshot. `roundTrip` (seconds) is the time that a
-- message takes to reach the server and come back. It only serves for the first guess of
-- how far ahead to run; after that the distance is measured.
function PredictedCell.OnSnapshot(
	self: PredictedCell,
	tick: number,
	state: SnapshotCodec.CellState,
	lead: number?,
	roundTrip: number
)
	local guess = math.ceil(roundTrip * NET.TickRate) + NET.TargetInputLead
	if not self.Active then
		self.Active = true
		self:_start(tick, state, self.Clock.Distance or guess)
		self:_refresh()
		return
	end

	local distance = self._predictor.Tick - tick
	local known = distance >= 1 and self._predictor:Has(tick)
	if not known or not self.Clock:Feedback(tick, distance, lead) then
		self.Restarts += 1
		self:_smoothly(function()
			self:_start(tick, state, self.Clock.Distance or guess)
		end)
		return
	end

	local fed = self._predictor:HasOtherMass(tick, state)
	local misplaced = self._predictor:IsMisplaced(tick, state)
	if misplaced and not fed then
		self.Corrections += 1
	end
	if misplaced or fed then
		self:_smoothly(function()
			self._predictor:Replay(tick, state)
		end)
	end
end

-- Advances one frame. Returns the packet to send when at least one tick was simulated.
function PredictedCell.Update(self: PredictedCell, dt: number, inputX: number, inputZ: number): buffer?
	if not self.Active then
		return nil
	end
	-- Predict with exactly the numbers that the server will read from the packet.
	self._heldX, self._heldZ = InputCodec.quantize(inputX, inputZ)
	local steps = self.Clock:Advance(dt)
	for _ = 1, steps do
		self._predictor:Step(self._heldX, self._heldZ)
	end
	local fade = math.exp(-NET.CorrectionRate * dt)
	self._offsetX *= fade
	self._offsetZ *= fade
	self:_refresh()

	if steps == 0 then
		return nil
	end
	return InputCodec.encode(self._predictor.Tick, math.max(steps, NET.InputRedundancy), self._inputAt)
end

-- The cell is gone. The measured distance is kept for the next one.
function PredictedCell.Stop(self: PredictedCell)
	self.Active = false
	self._heldX, self._heldZ = 0, 0
	self._offsetX, self._offsetZ = 0, 0
end

return PredictedCell
