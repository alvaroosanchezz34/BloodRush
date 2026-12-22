--!strict
--[[
	InputBuffer
	Intents received from one player, waiting for the tick they were made for.

	The server consumes exactly one intent per tick, whatever the client sends: flooding or
	delaying packets can never make a cell move faster. When one is missing the last place
	is held, so a lost packet is invisible and a player that stays silent stops there. An
	action that arrives late is done late, but only once.

	It also measures how early inputs arrive. That number goes back to the client, which
	speeds its clock up or down so that inputs arrive just in time (see TickClock).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local InputCodec = require(Shared.Net.InputCodec)
local Intent = require(Shared.Simulation.Intent)

local MAX_LEAD = Config.Net.MaxInputLead

local InputBuffer = {}
InputBuffer.__index = InputBuffer

export type InputBuffer = typeof(setmetatable(
	{} :: {
		_consumedTick: number, -- last tick already simulated
		_pending: { [number]: Intent.Intent },
		_heldX: number,
		_heldZ: number,
		_heldTick: number,
		_lateActions: number,
		_lead: number?, -- smallest lead since TakeLead was last called
	},
	InputBuffer
))

-- `tick` is the last tick the server has simulated and (x, z) the place of the new cell.
function InputBuffer.new(tick: number, x: number, z: number): InputBuffer
	return setmetatable({
		_consumedTick = tick,
		_pending = {},
		_heldX = x,
		_heldZ = z,
		_heldTick = tick,
		_lateActions = 0,
		_lead = nil :: number?,
	}, InputBuffer)
end

function InputBuffer.Receive(self: InputBuffer, packet: InputCodec.InputPacket)
	local lead = packet.Tick - self._consumedTick
	self._lead = math.min(self._lead or lead, lead)
	if lead > MAX_LEAD then
		return -- the client clock is far ahead; the reported lead will make it restart
	end

	for index = #packet.Intents, 1, -1 do -- from the oldest to the newest
		local intent, tick = packet.Intents[index], packet.Tick - index + 1
		if tick > self._consumedTick then
			self._pending[tick] = intent
		elseif tick > self._heldTick then
			-- Too late for its own tick, but still newer than what is being held.
			self._heldX, self._heldZ, self._heldTick = intent.X, intent.Z, tick
			self._lateActions = bit32.bor(self._lateActions, intent.Actions)
		end
	end
end

-- Returns the place and the actions for `tick`. Call it once per tick, in order.
function InputBuffer.Consume(self: InputBuffer, tick: number): (number, number, number)
	self._consumedTick = tick
	local actions = self._lateActions
	self._lateActions = 0
	local intent = self._pending[tick]
	if intent then
		self._pending[tick] = nil
		self._heldX, self._heldZ, self._heldTick = intent.X, intent.Z, tick
		actions = bit32.bor(actions, intent.Actions)
	end
	return self._heldX, self._heldZ, actions
end

-- How many ticks early inputs arrived since the last call (negative means late), or nil
-- when none arrived: silence says nothing about the client's clock.
function InputBuffer.TakeLead(self: InputBuffer): number?
	local lead = self._lead
	self._lead = nil
	return lead
end

return InputBuffer
