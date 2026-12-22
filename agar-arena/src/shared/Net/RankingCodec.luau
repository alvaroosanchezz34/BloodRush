--!strict
--[[
	RankingCodec
	Binary format of the ranking, sent to every client once per second.

	  u8  place of this client (0 when it is not playing), u8 number of participants
	  u16 the king (0 when nobody wears the crown), i16 x, i16 z of the king
	  per place, from the first: u16 owner, u32 mass
]]

local Position = require(script.Parent.Position)

local HEADER_BYTES = 4 + Position.BYTES
local ENTRY_BYTES = 6

export type Ranking = {
	Place: number,
	Total: number,
	King: number,
	KingX: number,
	KingZ: number,
	Top: { { Owner: number, Mass: number } },
}

local RankingCodec = {}

function RankingCodec.encode(ranking: Ranking): buffer
	local packet = buffer.create(HEADER_BYTES + #ranking.Top * ENTRY_BYTES)
	buffer.writeu8(packet, 0, ranking.Place)
	buffer.writeu8(packet, 1, ranking.Total)
	buffer.writeu16(packet, 2, ranking.King)
	Position.write(packet, 4, ranking.KingX, ranking.KingZ)
	for index, entry in ranking.Top do
		local offset = HEADER_BYTES + (index - 1) * ENTRY_BYTES
		buffer.writeu16(packet, offset, entry.Owner)
		buffer.writeu32(packet, offset + 2, math.round(entry.Mass))
	end
	return packet
end

function RankingCodec.decode(packet: buffer): Ranking
	local kingX, kingZ = Position.read(packet, 4)
	local top = {}
	for offset = HEADER_BYTES, buffer.len(packet) - ENTRY_BYTES, ENTRY_BYTES do
		table.insert(top, { Owner = buffer.readu16(packet, offset), Mass = buffer.readu32(packet, offset + 2) })
	end
	return {
		Place = buffer.readu8(packet, 0),
		Total = buffer.readu8(packet, 1),
		King = buffer.readu16(packet, 2),
		KingX = kingX,
		KingZ = kingZ,
		Top = top,
	}
end

return RankingCodec
