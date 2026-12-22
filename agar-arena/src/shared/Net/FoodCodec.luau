--!strict
--[[
	FoodCodec
	Binary format of the two messages about food, both from server to client.

	Food, once for each client: where every pellet is, in order
	  i16 x, i16 z

	Bites, whenever somebody has eaten since the last snapshot
	  u32 tick
	  per bite: u16 pellet, u16 id of the cell, i16 x, i16 z (where the pellet is now)
]]

local Config = require(script.Parent.Parent.Config)
local FoodField = require(script.Parent.Parent.Simulation.FoodField)
local Position = require(script.Parent.Position)

local COUNT = Config.Food.Count
local HEADER_BYTES = 4
local BITE_BYTES = 4 + Position.BYTES

export type Bite = {
	Pellet: number,
	CellId: number,
	X: number,
	Z: number,
}

local FoodCodec = {}

function FoodCodec.encodeFood(food: FoodField.FoodField): buffer
	local packet = buffer.create(COUNT * Position.BYTES)
	for pellet = 1, COUNT do
		Position.write(packet, (pellet - 1) * Position.BYTES, food.X[pellet], food.Z[pellet])
	end
	return packet
end

function FoodCodec.decodeFood(packet: buffer, food: FoodField.FoodField)
	for pellet = 1, COUNT do
		food:Place(pellet, Position.read(packet, (pellet - 1) * Position.BYTES))
	end
end

function FoodCodec.encodeBites(tick: number, bites: { Bite }): buffer
	local packet = buffer.create(HEADER_BYTES + #bites * BITE_BYTES)
	buffer.writeu32(packet, 0, tick)
	for index, bite in bites do
		local offset = HEADER_BYTES + (index - 1) * BITE_BYTES
		buffer.writeu16(packet, offset, bite.Pellet)
		buffer.writeu16(packet, offset + 2, bite.CellId)
		Position.write(packet, offset + 4, bite.X, bite.Z)
	end
	return packet
end

function FoodCodec.decodeBites(packet: buffer): (number, { Bite })
	local bites: { Bite } = {}
	for offset = HEADER_BYTES, buffer.len(packet) - BITE_BYTES, BITE_BYTES do
		local x, z = Position.read(packet, offset + 4)
		table.insert(bites, {
			Pellet = buffer.readu16(packet, offset),
			CellId = buffer.readu16(packet, offset + 2),
			X = x,
			Z = z,
		})
	end
	return buffer.readu32(packet, 0), bites
end

return FoodCodec
