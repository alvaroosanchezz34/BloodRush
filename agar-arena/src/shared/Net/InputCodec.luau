--!strict
--[[
	InputCodec
	Binary format of the client -> server input packet.

	  u32 tick of the newest input
	  u8  number of inputs (newest first, one per tick)
	  per input: i16 x, i16 z  (direction * 32767)

	The client can only express a direction. The decoder accepts nothing else: a packet
	of the wrong type or size is rejected and any direction longer than 1 is shortened.
]]

local HEADER_BYTES = 5
local INPUT_BYTES = 4
local SCALE = 32767

export type InputPacket = {
	Tick: number,
	Count: number,
	X: { number }, -- X[1] belongs to Tick, X[2] to Tick - 1, ...
	Z: { number },
}

local InputCodec = {
	MAX_INPUTS = 8,
}

local function toInteger(value: number): number
	return math.round(math.clamp(value, -1, 1) * SCALE)
end

local function fromIntegers(x: number, z: number): (number, number)
	local directionX, directionZ = x / SCALE, z / SCALE
	local length = math.sqrt(directionX * directionX + directionZ * directionZ)
	if length > 1 then
		return directionX / length, directionZ / length
	end
	return directionX, directionZ
end

-- Rounds a direction exactly as the network will, so that the client predicts with the
-- same numbers the server is going to read.
function InputCodec.quantize(x: number, z: number): (number, number)
	return fromIntegers(toInteger(x), toInteger(z))
end

-- `inputAt(tick)` returns the direction used on that tick.
function InputCodec.encode(newestTick: number, count: number, inputAt: (tick: number) -> (number, number)): buffer
	count = math.clamp(count, 1, InputCodec.MAX_INPUTS)
	local packet = buffer.create(HEADER_BYTES + count * INPUT_BYTES)
	buffer.writeu32(packet, 0, newestTick)
	buffer.writeu8(packet, 4, count)
	for index = 1, count do
		local x, z = inputAt(newestTick - index + 1)
		local offset = HEADER_BYTES + (index - 1) * INPUT_BYTES
		buffer.writei16(packet, offset, toInteger(x))
		buffer.writei16(packet, offset + 2, toInteger(z))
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
	local xs, zs = table.create(count, 0), table.create(count, 0)
	for index = 1, count do
		local offset = HEADER_BYTES + (index - 1) * INPUT_BYTES
		xs[index], zs[index] = fromIntegers(buffer.readi16(packet, offset), buffer.readi16(packet, offset + 2))
	end
	return { Tick = buffer.readu32(packet, 0), Count = count, X = xs, Z = zs }
end

return InputCodec
