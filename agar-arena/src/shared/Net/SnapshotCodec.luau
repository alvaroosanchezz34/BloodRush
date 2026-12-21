--!strict
--[[
	SnapshotCodec
	Binary format of the server -> client snapshot.

	  u32 tick
	  i8  input lead: how many ticks early this client's inputs are arriving, or -128 when
	      none arrived since the previous snapshot
	  u8  1 when the client has a cell, 0 otherwise
	  u16 number of other cells
	  own cell:    u16 id, f32 x, f32 z, f32 vx, f32 vz, f32 mass   (exact, for prediction)
	  other cells: u16 id, i16 x, i16 z, u16 radius                 (compact, for drawing)
]]

local Config = require(script.Parent.Parent.Config)
local CellMath = require(script.Parent.Parent.Simulation.CellMath)
local CellMotion = require(script.Parent.Parent.Simulation.CellMotion)

local HEADER_BYTES = 8
local OWN_BYTES = 22
local OTHER_BYTES = 8
local POSITION_SCALE = 32767 / Config.Arena.Radius
local RADIUS_SCALE = 256 -- steps per stud; radii up to 256 studs fit in 16 bits
local NO_LEAD = -128

export type CellState = CellMotion.Motion & { Id: number }

export type RemoteState = {
	Id: number,
	X: number,
	Z: number,
	Radius: number,
}

export type Snapshot = {
	Tick: number,
	InputLead: number?,
	Own: CellState?,
	Others: { RemoteState },
}

local SnapshotCodec = {
	MAX_RADIUS = 65535 / RADIUS_SCALE,
}

-- Size of a snapshot for a player that sees `others` cells besides their own.
function SnapshotCodec.size(others: number): number
	return HEADER_BYTES + OWN_BYTES + others * OTHER_BYTES
end

-- `cells` is every cell in the arena; `own` must be one of them.
function SnapshotCodec.encode(tick: number, inputLead: number?, own: CellState?, cells: { CellState }): buffer
	local ownId = if own then own.Id else nil
	local others = if own then #cells - 1 else #cells
	local packet = buffer.create(HEADER_BYTES + (if own then OWN_BYTES else 0) + others * OTHER_BYTES)

	buffer.writeu32(packet, 0, tick)
	buffer.writei8(packet, 4, if inputLead then math.clamp(inputLead, NO_LEAD + 1, 127) else NO_LEAD)
	buffer.writeu8(packet, 5, if own then 1 else 0)
	buffer.writeu16(packet, 6, others)

	local offset = HEADER_BYTES
	if own then
		buffer.writeu16(packet, offset, own.Id)
		buffer.writef32(packet, offset + 2, own.X)
		buffer.writef32(packet, offset + 6, own.Z)
		buffer.writef32(packet, offset + 10, own.VX)
		buffer.writef32(packet, offset + 14, own.VZ)
		buffer.writef32(packet, offset + 18, own.Mass)
		offset += OWN_BYTES
	end
	for _, cell in cells do
		if cell.Id ~= ownId then
			buffer.writeu16(packet, offset, cell.Id)
			buffer.writei16(packet, offset + 2, math.round(cell.X * POSITION_SCALE))
			buffer.writei16(packet, offset + 4, math.round(cell.Z * POSITION_SCALE))
			buffer.writeu16(packet, offset + 6, math.round(CellMath.radius(cell.Mass) * RADIUS_SCALE))
			offset += OTHER_BYTES
		end
	end
	return packet
end

function SnapshotCodec.decode(packet: buffer): Snapshot
	local own: CellState? = nil
	local offset = HEADER_BYTES
	if buffer.readu8(packet, 5) == 1 then
		own = {
			Id = buffer.readu16(packet, offset),
			X = buffer.readf32(packet, offset + 2),
			Z = buffer.readf32(packet, offset + 6),
			VX = buffer.readf32(packet, offset + 10),
			VZ = buffer.readf32(packet, offset + 14),
			Mass = buffer.readf32(packet, offset + 18),
		}
		offset += OWN_BYTES
	end
	local count = buffer.readu16(packet, 6)
	local others = table.create(count) :: { RemoteState }
	for index = 1, count do
		others[index] = {
			Id = buffer.readu16(packet, offset),
			X = buffer.readi16(packet, offset + 2) / POSITION_SCALE,
			Z = buffer.readi16(packet, offset + 4) / POSITION_SCALE,
			Radius = buffer.readu16(packet, offset + 6) / RADIUS_SCALE,
		}
		offset += OTHER_BYTES
	end
	local lead = buffer.readi8(packet, 4)
	return {
		Tick = buffer.readu32(packet, 0),
		InputLead = if lead == NO_LEAD then nil else lead,
		Own = own,
		Others = others,
	}
end

return SnapshotCodec
