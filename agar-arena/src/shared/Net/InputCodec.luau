--!strict
--[[
	InputCodec
	Binary format of the client -> server input packet.

	  u32 tick of the newest input
	  u8  number of inputs (newest first, one per tick)
	  per input: i16 x, i16 z  (the place where the player points)
	             u8 actions    (see Intent)

	The client can only express an intent. The decoder accepts nothing else: a packet of
	the wrong type or size is rejected and unknown actions are ignored.
]]

local Config = require(script.Parent.Parent.Config)
local Intent = require(script.Parent.Parent.Simulation.Intent)

local HEADER_BYTES = 5
local INPUT_BYTES = 5
-- Players can point outside the arena, up to a whole radius away from the border.
local LIMIT = 2 * Config.Arena.Radius
local SCALE = 32767 / LIMIT

export type InputPacket = {
	Tick: number,
	Intents: { Intent.Intent }, -- the first one belongs to Tick, the second to Tick - 1, ...
}

local InputCodec = {
	MAX_INPUTS = 8,
}

local function toInteger(coordinate: number): number
	return math.round(math.clamp(coordinate, -LIMIT, LIMIT) * SCALE)
end

-- Rounds a place exactly as the network will, so that the client predicts with the same
-- numbers the server is going to read.
function InputCodec.quantize(x: number, z: number): (number, number)
	return toInteger(x) / SCALE, toInteger(z) / SCALE
end

-- `intentAt(tick)` returns the intent of that tick, or nil when it is not known.
function InputCodec.encode(newestTick: number, count: number, intentAt: (tick: number) -> Intent.Intent?): buffer
	local intents: { Intent.Intent } = {}
	for index = 1, math.clamp(count, 1, InputCodec.MAX_INPUTS) do
		local intent = intentAt(newestTick - index + 1)
		if intent == nil then
			break
		end
		table.insert(intents, intent)
	end
	local packet = buffer.create(HEADER_BYTES + #intents * INPUT_BYTES)
	buffer.writeu32(packet, 0, newestTick)
	buffer.writeu8(packet, 4, #intents)
	for index, intent in intents do
		local offset = HEADER_BYTES + (index - 1) * INPUT_BYTES
		buffer.writei16(packet, offset, toInteger(intent.X))
		buffer.writei16(packet, offset + 2, toInteger(intent.Z))
		buffer.writeu8(packet, offset + 4, intent.Actions)
	end
	return packet
end

-- Returns nil when the packet is malformed. `packet` comes from a client: trust nothing.
function InputCodec.decode(packet: unknown): InputPacket?
	if typeof(packet) ~= "buffer" then
		return nil
	end
	local size = buffer.len(packet)
	if size < HEADER_BYTES + INPUT_BYTES then
		return nil
	end
	local count = buffer.readu8(packet, 4)
	if count < 1 or count > InputCodec.MAX_INPUTS or size ~= HEADER_BYTES + count * INPUT_BYTES then
		return nil
	end
	local intents = table.create(count) :: { Intent.Intent }
	for index = 1, count do
		local offset = HEADER_BYTES + (index - 1) * INPUT_BYTES
		intents[index] = {
			X = buffer.readi16(packet, offset) / SCALE,
			Z = buffer.readi16(packet, offset + 2) / SCALE,
			Actions = bit32.band(buffer.readu8(packet, offset + 4), Intent.ALL),
		}
	end
	return { Tick = buffer.readu32(packet, 0), Intents = intents }
end

return InputCodec
