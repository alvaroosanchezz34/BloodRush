--!strict
--[[
	EventCodec
	Binary format of everything that happens in the arena and cannot be deduced from the
	snapshots. The server gathers it and sends one message to everybody after a snapshot.

	  u32 tick of the snapshot
	  per event: u8 kind (4 bits) and how many ticks ago it happened (4 bits)
	             its fields, in the order of the list below
]]

local Position = require(script.Parent.Position)

type Field = { Name: string, Bytes: number }

local HEADER_BYTES = 4
local MAX_AGE = 15

local function short(name: string): Field
	return { Name = name, Bytes = 2 }
end

-- A place takes the fields `X` and `Z`, or the same with something before.
local function place(prefix: string): Field
	return { Name = prefix, Bytes = Position.BYTES }
end

local KINDS: { { Name: string, Fields: { Field } } } = {
	-- A cell has eaten a pellet of food, which is now in another place.
	{ Name = "Bite", Fields = { short("Pellet"), short("CellId"), place("") } },
	-- A cell has eaten thrown mass.
	{ Name = "Eaten", Fields = { short("Pellet"), short("CellId") } },
	-- Mass flies from one place to another. CellId is 0 when nobody has thrown it, and
	-- Crystal is not 0 when it ends in a crystal instead of on the floor.
	{ Name = "Throw", Fields = { short("Pellet"), short("CellId"), short("Crystal"), place("From"), place("") } },
	-- A cell has disappeared into another one, of the same player or not.
	{ Name = "Absorb", Fields = { short("CellId"), short("By") } },
	-- A cell has broken a crystal; it has grown again; it has been pushed towards a place.
	{ Name = "Break", Fields = { short("Crystal"), short("CellId") } },
	{ Name = "Grow", Fields = { short("Crystal"), place("") } },
	{ Name = "Push", Fields = { short("Crystal"), place("") } },
}

export type Event = {
	Kind: string,
	Tick: number,
	[string]: any,
}

local numberOf: { [string]: number } = {}
local sizeOf: { number } = {}
for number, kind in KINDS do
	numberOf[kind.Name] = number
	sizeOf[number] = 1
	for _, field in kind.Fields do
		sizeOf[number] += field.Bytes
	end
end

local EventCodec = {}

function EventCodec.encode(tick: number, events: { Event }): buffer
	local size = HEADER_BYTES
	for _, event in events do
		size += sizeOf[numberOf[event.Kind]]
	end
	local packet = buffer.create(size)
	buffer.writeu32(packet, 0, tick)
	local offset = HEADER_BYTES
	for _, event in events do
		local number = numberOf[event.Kind]
		buffer.writeu8(packet, offset, number * 16 + math.clamp(tick - event.Tick, 0, MAX_AGE))
		offset += 1
		for _, field in KINDS[number].Fields do
			if field.Bytes == Position.BYTES then
				Position.write(packet, offset, event[field.Name .. "X"], event[field.Name .. "Z"])
			else
				buffer.writeu16(packet, offset, event[field.Name])
			end
			offset += field.Bytes
		end
	end
	return packet
end

function EventCodec.decode(packet: buffer): { Event }
	local events: { Event } = {}
	local tick = buffer.readu32(packet, 0)
	local offset, size = HEADER_BYTES, buffer.len(packet)
	while offset < size do
		local head = buffer.readu8(packet, offset)
		local kind = KINDS[bit32.rshift(head, 4)]
		local event: Event = { Kind = kind.Name, Tick = tick - head % 16 }
		offset += 1
		for _, field in kind.Fields do
			if field.Bytes == Position.BYTES then
				event[field.Name .. "X"], event[field.Name .. "Z"] = Position.read(packet, offset)
			else
				event[field.Name] = buffer.readu16(packet, offset)
			end
			offset += field.Bytes
		end
		table.insert(events, event)
	end
	return events
end

return EventCodec
