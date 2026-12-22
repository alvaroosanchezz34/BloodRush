--!strict
--[[
	RankingCodec
	Binary format of the ranking of an arena, sent to each one of its clients once per second.

	  u8  place of this client (0 when it is not playing), u8 number of participants
	  u16 the king (0 when nobody wears the crown), i16 x, i16 z of the king
	  u8  number of teams, u8 number of allies of this client
	  per team: u32 mass
	  per ally: i16 x, i16 z
	  per place, from the first: u16 owner, u32 mass
]]

local Position = require(script.Parent.Position)

local HEADER_BYTES = 6 + Position.BYTES
local TEAM_BYTES = 4
local ENTRY_BYTES = 6

export type Ranking = {
	Place: number,
	Total: number,
	King: number,
	KingX: number,
	KingZ: number,
	Teams: { number }, -- mass of each one; empty when everybody is for themselves
	Allies: { { X: number, Z: number } }, -- the others of the same team
	Top: { { Owner: number, Mass: number } },
}

local RankingCodec = {}

function RankingCodec.encode(ranking: Ranking): buffer
	local teams, allies, top = ranking.Teams, ranking.Allies, ranking.Top
	local packet = buffer.create(HEADER_BYTES + #teams * TEAM_BYTES + #allies * Position.BYTES + #top * ENTRY_BYTES)
	buffer.writeu8(packet, 0, ranking.Place)
	buffer.writeu8(packet, 1, ranking.Total)
	buffer.writeu16(packet, 2, ranking.King)
	Position.write(packet, 4, ranking.KingX, ranking.KingZ)
	buffer.writeu8(packet, 8, #teams)
	buffer.writeu8(packet, 9, #allies)
	local offset = HEADER_BYTES
	for _, mass in teams do
		buffer.writeu32(packet, offset, math.round(mass))
		offset += TEAM_BYTES
	end
	for _, ally in allies do
		Position.write(packet, offset, ally.X, ally.Z)
		offset += Position.BYTES
	end
	for _, entry in top do
		buffer.writeu16(packet, offset, entry.Owner)
		buffer.writeu32(packet, offset + 2, math.round(entry.Mass))
		offset += ENTRY_BYTES
	end
	return packet
end

function RankingCodec.decode(packet: buffer): Ranking
	local kingX, kingZ = Position.read(packet, 4)
	local teams, allies, top = {}, {}, {}
	local offset = HEADER_BYTES
	for _ = 1, buffer.readu8(packet, 8) do
		table.insert(teams, buffer.readu32(packet, offset))
		offset += TEAM_BYTES
	end
	for _ = 1, buffer.readu8(packet, 9) do
		local x, z = Position.read(packet, offset)
		table.insert(allies, { X = x, Z = z })
		offset += Position.BYTES
	end
	for place = offset, buffer.len(packet) - ENTRY_BYTES, ENTRY_BYTES do
		table.insert(top, { Owner = buffer.readu16(packet, place), Mass = buffer.readu32(packet, place + 2) })
	end
	return {
		Place = buffer.readu8(packet, 0),
		Total = buffer.readu8(packet, 1),
		King = buffer.readu16(packet, 2),
		KingX = kingX,
		KingZ = kingZ,
		Teams = teams,
		Allies = allies,
		Top = top,
	}
end

return RankingCodec
