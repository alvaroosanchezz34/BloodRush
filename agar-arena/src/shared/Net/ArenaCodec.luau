--!strict
--[[
	ArenaCodec
	Binary format of the message that tells a client what there is in its arena besides
	cells: every pellet and every crystal, in order, each one with its place (see Position)
	or nowhere. It gets one when it enters and when the arena starts over; from then on it
	only hears about the changes (see EventCodec).
]]

local Crystals = require(script.Parent.Parent.Simulation.Crystals)
local FoodField = require(script.Parent.Parent.Simulation.FoodField)
local Pellets = require(script.Parent.Parent.Simulation.Pellets)
local Position = require(script.Parent.Position)

local FOOD_BYTES = Pellets.COUNT * Position.BYTES

local ArenaCodec = {}

function ArenaCodec.encode(food: FoodField.FoodField, crystals: Crystals.Crystals): buffer
	local packet = buffer.create(FOOD_BYTES + Crystals.COUNT * Position.BYTES)
	for pellet = 1, Pellets.COUNT do
		local offset = (pellet - 1) * Position.BYTES
		if food:Has(pellet) then
			Position.write(packet, offset, food.X[pellet], food.Z[pellet])
		else
			Position.writeNowhere(packet, offset)
		end
	end
	for index = 1, Crystals.COUNT do
		local offset = FOOD_BYTES + (index - 1) * Position.BYTES
		if crystals:IsStanding(index) then
			Position.write(packet, offset, crystals:Destination(index))
		else
			Position.writeNowhere(packet, offset)
		end
	end
	return packet
end

-- Replaces whatever there was.
function ArenaCodec.decode(packet: buffer, food: FoodField.FoodField, crystals: Crystals.Crystals)
	food:Clear()
	crystals:Clear()
	for pellet = 1, Pellets.COUNT do
		local offset = (pellet - 1) * Position.BYTES
		if not Position.isNowhere(packet, offset) then
			food:Place(pellet, Position.read(packet, offset))
		end
	end
	for index = 1, Crystals.COUNT do
		local offset = FOOD_BYTES + (index - 1) * Position.BYTES
		if not Position.isNowhere(packet, offset) then
			crystals:Place(index, Position.read(packet, offset))
		end
	end
end

return ArenaCodec
