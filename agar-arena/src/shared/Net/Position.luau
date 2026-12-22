--!strict
--[[
	Position
	How a place in the arena travels through the network: two 16-bit integers, in steps of
	less than two hundredths of a stud.
]]

local Config = require(script.Parent.Parent.Config)

local SCALE = 32767 / Config.Arena.Radius

local Position = {
	BYTES = 4,
}

function Position.write(packet: buffer, offset: number, x: number, z: number)
	buffer.writei16(packet, offset, math.round(x * SCALE))
	buffer.writei16(packet, offset + 2, math.round(z * SCALE))
end

function Position.read(packet: buffer, offset: number): (number, number)
	return buffer.readi16(packet, offset) / SCALE, buffer.readi16(packet, offset + 2) / SCALE
end

-- Rounds a place exactly as the network will. The server uses it for what never moves, so
-- that every client works with the same numbers.
function Position.quantize(x: number, z: number): (number, number)
	return math.round(x * SCALE) / SCALE, math.round(z * SCALE) / SCALE
end

return Position
