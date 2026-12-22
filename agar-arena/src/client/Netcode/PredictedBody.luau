--!strict
--[[
	PredictedBody
	The player's own cells as they see them. They answer to input without waiting for the
	server, and stay true to the server at the same time:

	  - TickClock keeps the client the right number of ticks ahead.
	  - Predictor simulates those ticks and replays them when a snapshot disagrees.
	  - The difference caused by a correction becomes an offset that fades out, so the
	    cells never jump on screen.

	Moving, dividing, throwing mass and joining are predicted. Eating, being absorbed and
	crystals are not: only the server decides them, and the next snapshot brings the result.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local InputCodec = require(Shared.Net.InputCodec)
local SnapshotCodec = require(Shared.Net.SnapshotCodec)
local Body = require(Shared.Simulation.Body)
local Ground = require(Shared.Simulation.Ground)
local Intent = require(Shared.Simulation.Intent)

local Predictor = require(script.Parent.Predictor)
local TickClock = require(script.Parent.TickClock)

local NET = Config.Net
local TICK_SECONDS = 1 / NET.TickRate
local MAX_DISTANCE = Predictor.SIZE - 28 -- leaves room for the snapshots still on their way

-- A cell with the values that have to be drawn on this frame.
export type DrawnPiece = {
	Slot: number,
	X: number,
	Z: number,
	VX: number,
	VZ: number,
	Mass: number,
	Radius: number,
	OffsetX: number, -- what remains of past corrections
	OffsetZ: number,
	Seen: boolean, -- it still exists
}

local PredictedBody = {}
PredictedBody.__index = PredictedBody

export type PredictedBody = typeof(setmetatable(
	{} :: {
		Active: boolean,
		Pieces: { [number]: DrawnPiece }, -- by slot
		ShieldTick: number, -- the cells are protected until this tick
		Corrections: number, -- times that something was in the wrong place
		Restarts: number,
		Clock: TickClock.TickClock,
		_predictor: Predictor.Predictor,
		_intentAt: (tick: number) -> Intent.Intent?,
		_heldX: number,
		_heldZ: number,
		_pressed: number, -- actions waiting for the next tick
	},
	PredictedBody
))

function PredictedBody.new(ground: Ground.Ground, observer: Body.Observer): PredictedBody
	local predictor = Predictor.new(ground, observer)
	return setmetatable({
		Active = false,
		Pieces = {},
		ShieldTick = 0,
		Corrections = 0,
		Restarts = 0,
		Clock = TickClock.new(),
		_predictor = predictor,
		_intentAt = function(tick: number)
			return predictor:IntentAt(tick)
		end,
		_heldX = 0,
		_heldZ = 0,
		_pressed = 0,
	}, PredictedBody)
end

-- Newest simulated tick.
function PredictedBody.Tick(self: PredictedBody): number
	return self._predictor.Tick
end

-- The cells on that tick: how the server will have them.
function PredictedBody.Newest(self: PredictedBody): Body.Body
	return self._predictor:Current()
end

-- Places every cell between the last two ticks, plus what remains of its last correction.
function PredictedBody._refresh(self: PredictedBody)
	local current, previous = self._predictor:Current(), self._predictor:Previous()
	local alpha = self.Clock.Alpha
	for _, drawn in self.Pieces do
		drawn.Seen = false
	end
	for _, piece in current.Pieces do
		local drawn = self.Pieces[piece.Slot]
		if drawn == nil then
			drawn = {
				Slot = piece.Slot,
				X = 0,
				Z = 0,
				VX = 0,
				VZ = 0,
				Mass = 0,
				Radius = 0,
				OffsetX = 0,
				OffsetZ = 0,
				Seen = true,
			}
			self.Pieces[piece.Slot] = drawn
		end
		-- One that was not there comes from where its speed says.
		local fromX, fromZ = piece.X - piece.VX * TICK_SECONDS, piece.Z - piece.VZ * TICK_SECONDS
		local fromVX, fromVZ = piece.VX, piece.VZ
		local before = if previous then Body.find(previous, piece.Slot) else nil
		if before then
			fromX, fromZ, fromVX, fromVZ = before.X, before.Z, before.VX, before.VZ
		end
		drawn.Seen = true
		drawn.X = fromX + (piece.X - fromX) * alpha + drawn.OffsetX
		drawn.Z = fromZ + (piece.Z - fromZ) * alpha + drawn.OffsetZ
		drawn.VX = fromVX + (piece.VX - fromVX) * alpha
		drawn.VZ = fromVZ + (piece.VZ - fromVZ) * alpha
		drawn.Mass, drawn.Radius = piece.Mass, piece.Radius
	end
	for slot, drawn in self.Pieces do
		if not drawn.Seen then
			self.Pieces[slot] = nil
		end
	end
end

-- Runs `change`, which may move the simulated cells, without moving the ones on screen.
function PredictedBody._smoothly(self: PredictedBody, change: () -> ())
	local before: { [number]: { X: number, Z: number } } = {}
	for slot, drawn in self.Pieces do
		before[slot] = { X = drawn.X, Z = drawn.Z }
		drawn.OffsetX, drawn.OffsetZ = 0, 0
	end
	change()
	self:_refresh()
	for slot, drawn in self.Pieces do
		local old = before[slot]
		if old then
			local offsetX, offsetZ = old.X - drawn.X, old.Z - drawn.Z
			if offsetX * offsetX + offsetZ * offsetZ <= NET.SnapDistance ^ 2 then
				drawn.OffsetX, drawn.OffsetZ = offsetX, offsetZ
				drawn.X, drawn.Z = old.X, old.Z
			end
		end
	end
end

function PredictedBody._start(self: PredictedBody, tick: number, body: Body.Body, distance: number)
	local target = tick + math.clamp(math.round(distance), 1, MAX_DISTANCE)
	self._predictor:Reset(tick, body)
	self._predictor:FastForward(target, self._heldX, self._heldZ)
	self.Clock:Start(target)
end

-- Takes the authoritative state from a snapshot. `roundTrip` (seconds) is the time that a
-- message takes to reach the server and come back. It only serves for the first guess of
-- how far ahead to run; after that the distance is measured.
function PredictedBody.OnSnapshot(
	self: PredictedBody,
	tick: number,
	own: SnapshotCodec.OwnState,
	lead: number?,
	roundTrip: number
)
	local body = own.Body
	self.ShieldTick = tick + own.ShieldTicks
	local guess = math.ceil(roundTrip * NET.TickRate) + NET.TargetInputLead
	if not self.Active then
		self.Active = true
		self._heldX, self._heldZ = InputCodec.quantize(body.Pieces[1].X, body.Pieces[1].Z)
		self:_start(tick, body, self.Clock.Distance or guess)
		self:_refresh()
		return
	end

	local distance = self._predictor.Tick - tick
	local known = distance >= 1 and self._predictor:Has(tick)
	if not known or not self.Clock:Feedback(tick, distance, lead) then
		self.Restarts += 1
		self:_smoothly(function()
			self:_start(tick, body, self.Clock.Distance or guess)
		end)
		return
	end

	local misplaced, changed = self._predictor:Compare(tick, body)
	if misplaced and not changed then
		self.Corrections += 1
	end
	if misplaced or changed then
		self:_smoothly(function()
			self._predictor:Replay(tick, body)
		end)
	end
end

-- Advances one frame going to (x, z). `pressed` are the actions to do once and `held` the
-- ones to repeat on every tick. Returns the packet to send when some tick was simulated.
function PredictedBody.Update(
	self: PredictedBody,
	dt: number,
	x: number,
	z: number,
	pressed: number,
	held: number
): buffer?
	if not self.Active then
		return nil
	end
	-- Predict with exactly the numbers that the server will read from the packet.
	self._heldX, self._heldZ = InputCodec.quantize(x, z)
	self._pressed = bit32.bor(self._pressed, pressed)
	local steps = self.Clock:Advance(dt)
	for _ = 1, steps do
		self._predictor:Step(self._heldX, self._heldZ, bit32.bor(self._pressed, held))
		self._pressed = 0
	end
	local fade = math.exp(-NET.CorrectionRate * dt)
	for _, drawn in self.Pieces do
		drawn.OffsetX *= fade
		drawn.OffsetZ *= fade
	end
	self:_refresh()

	if steps == 0 then
		return nil
	end
	return InputCodec.encode(self._predictor.Tick, math.max(steps, NET.InputRedundancy), self._intentAt)
end

-- There are no cells any more. The measured distance is kept for the next ones.
function PredictedBody.Stop(self: PredictedBody)
	self.Active = false
	self._pressed = 0
	table.clear(self.Pieces)
end

-- The next cells will be in another arena.
function PredictedBody.Enter(self: PredictedBody, ground: Ground.Ground)
	self:Stop()
	self._predictor.Ground = ground
end

return PredictedBody
