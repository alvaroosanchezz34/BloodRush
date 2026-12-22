--!strict
--[[
	CellId
	Everybody in the arena, player or wild cell, has a number, and each of their cells a
	slot. The id of a cell joins both, so knowing who owns a cell never needs a message.
]]

local SLOTS = 16

local CellId = {
	SLOTS = SLOTS,
	MAX_OWNER = 4095, -- ids travel as 16-bit integers
}

function CellId.of(owner: number, slot: number): number
	return owner * SLOTS + slot
end

function CellId.owner(id: number): number
	return math.floor(id / SLOTS)
end

return CellId
