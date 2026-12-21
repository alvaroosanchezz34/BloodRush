--!strict
--[[
	InputBuffer
	Inputs received from one player, waiting for the tick they were made for.

	The server consumes exactly one input per tick, whatever the client sends: flooding or
	delaying packets can never make a cell move faster. When an input is missing the last
	one is held, so a lost packet is invisible; a player that stays silent eventually stops.

	It also measures how early inputs arrive. That number goes back to the client, which
	speeds its clock up or down so that inputs arrive just in time (see TickClock).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local InputCodec = require(ReplicatedStorage.Shared.Net.InputCodec)

local MAX_LEAD = Config.Net.MaxInputLead
local HOLD_TICKS = Config.Net.InputHoldTicks

type Direction = { X: number, Z: number }

local InputBuffer = {}
InputBuffer.__index = InputBuffer

export type InputBuffer = typeof(setmetatable(
	{} :: {
		_consumedTick: number, -- last tick already simulated
		_pending: { [number]: Direction },
		_held: Direction,
		_heldTick: number,
		_lead: number?, -- smallest lead since TakeLead was last called
	},
	InputBuffer
))

-- `tick` is the last tick the server has simulated.
function InputBuffer.new(tick: number): InputBuffer
	return setmetatable({
		_consumedTick = tick,
		_pending = {},
		_held = { X = 0, Z = 0 },
		_heldTick = tick,
		_lead = nil :: number?,
	}, InputBuffer)
end

function InputBuffer.Receive(self: InputBuffer, packet: InputCodec.InputPacket)
	local lead = packet.Tick - self._consumedTick
	self._lead = math.min(self._lead or lead, lead)
	if lead > MAX_LEAD then
		return -- the client clock is far ahead; the reported lead will make it restart
	end

	for index = 1, packet.Count do
		local tick = packet.Tick - index + 1
		if tick > self._consumedTick then
			self._pending[tick] = { X = packet.X[index], Z = packet.Z[index] }
		elseif tick > self._heldTick then
			-- Too late for its own tick, but still newer than what is being held.
			self._held = { X = packet.X[index], Z = packet.Z[index] }
			self._heldTick = tick
		end
	end
end

-- Returns the direction to use on `tick`. Call it once per tick, in order.
function InputBuffer.Consume(self: InputBuffer, tick: number): (number, number)
	self._consumedTick = tick
	local direction = self._pending[tick]
	if direction then
		self._pending[tick] = nil
		self._held = direction
		self._heldTick = tick
	elseif tick - self._heldTick > HOLD_TICKS then
		return 0, 0
	end
	return self._held.X, self._held.Z
end

-- How many ticks early inputs arrived since the last call (negative means late), or nil
-- when none arrived: silence says nothing about the client's clock.
function InputBuffer.TakeLead(self: InputBuffer): number?
	local lead = self._lead
	self._lead = nil
	return lead
end

return InputBuffer
