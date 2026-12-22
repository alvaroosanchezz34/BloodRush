--!strict
--[[
	SnapshotCodec
	Binary format of the server -> client snapshot: the cells that this client can see on
	one tick. When they do not fit in one packet they are divided into several parts, and
	each of them can be read without the others.

	  u32 tick
	  i8  input lead: how many ticks early this client's inputs are arriving, or -128 when
	      none arrived since the previous snapshot
	  u8  part (from 1) and number of parts, 4 bits each
	  u8  number of cells of this client; they are always in the first part
	  u8  number of other cells in this part
	  u16 who the camera follows: this client, or the player it is watching; 0 for nobody
	  u8  arena (position of its mode in Config.Modes): the last snapshots of the one that a
	      player has just left can arrive after the first ones of the next

	  own body, if there is one    (exact, for prediction)
	    u8 slot of the next piece, u8 ticks until it can throw, u8 ticks of protection
	    per cell: u8 slot, f32 x, f32 z, f32 vx, f32 vz, f32 mass, u16 ticks until it can join
	  other cells                  (compact, for drawing)
	    per cell: u16 id, i16 x, i16 z, u16 radius (15 bits) and protection (1 bit)
]]

local Config = require(script.Parent.Parent.Config)
local Body = require(script.Parent.Parent.Simulation.Body)
local CellMath = require(script.Parent.Parent.Simulation.CellMath)
local Position = require(script.Parent.Position)

local HEADER_BYTES = 11
local BODY_BYTES = 3
local PIECE_BYTES = 23
local OTHER_BYTES = 8
local RADIUS_SCALE = 256 -- steps per stud; radii up to 128 studs fit in 15 bits
local SHIELD_BIT = 0x8000
local MAX_PARTS = 15
local NO_LEAD = -128

export type VisibleCell = {
	Id: number,
	X: number,
	Z: number,
	Radius: number,
	Shielded: boolean,
}

export type OwnState = {
	Body: Body.Body,
	ShieldTicks: number, -- of protection left
}

export type Snapshot = {
	Arena: number,
	Tick: number,
	InputLead: number?,
	Part: number,
	Parts: number,
	Followed: number,
	Own: OwnState?, -- only in the first part
	Others: { VisibleCell },
}

local SnapshotCodec = {
	MAX_RADIUS = (SHIELD_BIT - 1) / RADIUS_SCALE,
}

-- Size of a packet with this many cells.
function SnapshotCodec.size(own: number, others: number): number
	return HEADER_BYTES + (if own > 0 then BODY_BYTES + own * PIECE_BYTES else 0) + others * OTHER_BYTES
end

local function writeOwn(packet: buffer, tick: number, own: OwnState): number
	local offset = HEADER_BYTES
	buffer.writeu8(packet, offset, own.Body.NextSlot)
	buffer.writeu8(packet, offset + 1, math.clamp(own.Body.ThrowTick - tick, 0, 255))
	buffer.writeu8(packet, offset + 2, math.clamp(own.ShieldTicks, 0, 255))
	offset += BODY_BYTES
	for _, piece in own.Body.Pieces do
		buffer.writeu8(packet, offset, piece.Slot)
		buffer.writef32(packet, offset + 1, piece.X)
		buffer.writef32(packet, offset + 5, piece.Z)
		buffer.writef32(packet, offset + 9, piece.VX)
		buffer.writef32(packet, offset + 13, piece.VZ)
		buffer.writef32(packet, offset + 17, piece.Mass)
		buffer.writeu16(packet, offset + 21, math.clamp(piece.MergeTick - tick, 0, 65535))
		offset += PIECE_BYTES
	end
	return offset
end

local function readOwn(packet: buffer, tick: number, count: number): (OwnState, number)
	local offset = HEADER_BYTES
	local body: Body.Body = {
		Pieces = table.create(count) :: { Body.Piece },
		NextSlot = buffer.readu8(packet, offset),
		ThrowTick = tick + buffer.readu8(packet, offset + 1),
	}
	local own = { Body = body, ShieldTicks = buffer.readu8(packet, offset + 2) }
	offset += BODY_BYTES
	for index = 1, count do
		local mass = buffer.readf32(packet, offset + 17)
		body.Pieces[index] = {
			Slot = buffer.readu8(packet, offset),
			X = buffer.readf32(packet, offset + 1),
			Z = buffer.readf32(packet, offset + 5),
			VX = buffer.readf32(packet, offset + 9),
			VZ = buffer.readf32(packet, offset + 13),
			Mass = mass,
			Radius = CellMath.radius(mass),
			MergeTick = tick + buffer.readu16(packet, offset + 21),
		}
		offset += PIECE_BYTES
	end
	return own, offset
end

-- `others` are the visible cells of everybody else. Returns one or more packets.
function SnapshotCodec.encode(
	arena: number,
	tick: number,
	inputLead: number?,
	followed: number,
	own: OwnState?,
	others: { VisibleCell }
): { buffer }
	local limit = Config.Net.MaxPacketBytes
	local ownCount = if own then #own.Body.Pieces else 0
	local first = math.floor((limit - SnapshotCodec.size(ownCount, 0)) / OTHER_BYTES)
	local following = math.floor((limit - HEADER_BYTES) / OTHER_BYTES)
	local parts = math.min(1 + math.ceil(math.max(#others - first, 0) / following), MAX_PARTS)

	local packets = table.create(parts) :: { buffer }
	local written = 0
	for part = 1, parts do
		local ownHere = if part == 1 then ownCount else 0
		local count = math.min(#others - written, if part == 1 then first else following)
		local packet = buffer.create(SnapshotCodec.size(ownHere, count))
		buffer.writeu32(packet, 0, tick)
		buffer.writei8(packet, 4, if inputLead then math.clamp(inputLead, NO_LEAD + 1, 127) else NO_LEAD)
		buffer.writeu8(packet, 5, part * 16 + parts)
		buffer.writeu8(packet, 6, ownHere)
		buffer.writeu8(packet, 7, count)
		buffer.writeu16(packet, 8, followed)
		buffer.writeu8(packet, 10, arena)

		local offset = HEADER_BYTES
		if own and ownHere > 0 then
			offset = writeOwn(packet, tick, own)
		end
		for index = written + 1, written + count do
			local cell = others[index]
			buffer.writeu16(packet, offset, cell.Id)
			Position.write(packet, offset + 2, cell.X, cell.Z)
			local radius = math.round(cell.Radius * RADIUS_SCALE)
			buffer.writeu16(packet, offset + 6, radius + (if cell.Shielded then SHIELD_BIT else 0))
			offset += OTHER_BYTES
		end
		written += count
		packets[part] = packet
	end
	return packets
end

function SnapshotCodec.decode(packet: buffer): Snapshot
	local tick = buffer.readu32(packet, 0)
	local own: OwnState? = nil
	local offset = HEADER_BYTES
	local ownCount = buffer.readu8(packet, 6)
	if ownCount > 0 then
		own, offset = readOwn(packet, tick, ownCount)
	end
	local count = buffer.readu8(packet, 7)
	local others = table.create(count) :: { VisibleCell }
	for index = 1, count do
		local x, z = Position.read(packet, offset + 2)
		local radius = buffer.readu16(packet, offset + 6)
		others[index] = {
			Id = buffer.readu16(packet, offset),
			X = x,
			Z = z,
			Radius = radius % SHIELD_BIT / RADIUS_SCALE,
			Shielded = radius >= SHIELD_BIT,
		}
		offset += OTHER_BYTES
	end
	local lead, part = buffer.readi8(packet, 4), buffer.readu8(packet, 5)
	return {
		Arena = buffer.readu8(packet, 10),
		Tick = tick,
		InputLead = if lead == NO_LEAD then nil else lead,
		Part = bit32.rshift(part, 4),
		Parts = bit32.band(part, 15),
		Followed = buffer.readu16(packet, 8),
		Own = own,
		Others = others,
	}
end

return SnapshotCodec
