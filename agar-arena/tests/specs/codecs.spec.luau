local Engine = require("../harness/Engine")
local check = require("../harness/check")

return function(test)
	local engine = Engine.new({ Seed = 7 })
	local sandbox = engine:Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local Body = sandbox:Require("Shared/Simulation/Body")
	local CellId = sandbox:Require("Shared/Simulation/CellId")
	local CellMath = sandbox:Require("Shared/Simulation/CellMath")
	local Crystals = sandbox:Require("Shared/Simulation/Crystals")
	local FoodField = sandbox:Require("Shared/Simulation/FoodField")
	local Pellets = sandbox:Require("Shared/Simulation/Pellets")
	local ArenaCodec = sandbox:Require("Shared/Net/ArenaCodec")
	local EventCodec = sandbox:Require("Shared/Net/EventCodec")
	local InputCodec = sandbox:Require("Shared/Net/InputCodec")
	local Position = sandbox:Require("Shared/Net/Position")
	local RankingCodec = sandbox:Require("Shared/Net/RankingCodec")
	local SnapshotCodec = sandbox:Require("Shared/Net/SnapshotCodec")

	local RADIUS = Config.Arena.Radius
	local MAX_PIECES = 0 -- in any mode
	for _, mode in Config.Modes do
		MAX_PIECES = math.max(MAX_PIECES, mode.MaxPieces)
	end
	local PLACE_ERROR = RADIUS / 32767 / 2 + 1e-9 -- of a place that travels as two integers

	local function randomPlace(margin: number?): (number, number)
		local angle, distance = engine:Random() * 2 * math.pi, engine:Random() * (RADIUS - (margin or 0))
		return distance * math.cos(angle), distance * math.sin(angle)
	end

	local function randomBuffer(size: number): buffer
		local packet = buffer.create(size)
		for offset = 0, size - 1 do
			buffer.writeu8(packet, offset, math.floor(engine:Random() * 256))
		end
		return packet
	end

	-- Ids and places

	test("the id of a cell tells who owns it", function()
		for _, owner in { 1, 77, CellId.MAX_OWNER } do
			for _, slot in { 0, CellId.SLOTS - 1 } do
				check.equal(CellId.owner(CellId.of(owner, slot)), owner)
				check.that(CellId.of(owner, slot) < 65536, "the id does not fit in 16 bits")
			end
		end
		check.that(CellId.SLOTS > MAX_PIECES, "there are not enough slots")
	end)

	test("a place is rounded the same way everywhere", function()
		local packet = buffer.create(Position.BYTES)
		for _ = 1, 300 do
			local x, z = randomPlace()
			local exactX, exactZ = Position.quantize(x, z)
			check.near(exactX, x, PLACE_ERROR)
			Position.write(packet, 0, x, z)
			local readX, readZ = Position.read(packet, 0)
			check.equal(readX, exactX)
			check.equal(readZ, exactZ)
			check.equal(Position.isNowhere(packet, 0), false)
			local againX, againZ = Position.quantize(exactX, exactZ)
			check.that(againX == exactX and againZ == exactZ, "rounding twice changes the place")
		end
		Position.write(packet, 0, -RADIUS, -RADIUS)
		check.equal(Position.isNowhere(packet, 0), false, "the farthest place")
		Position.writeNowhere(packet, 0)
		check.equal(Position.isNowhere(packet, 0), true)
	end)

	-- Input

	test("inputs survive the trip, newest first", function()
		-- As far as it is possible to point at.
		local far = 2 * Config.Arena.Radius
		local intents = {
			[498] = { X = -40, Z = 12.5, Actions = 0 },
			[499] = { X = 0, Z = 0.6 * far, Actions = 1 },
			[500] = { X = far, Z = -far, Actions = 3 },
		}
		local packet = InputCodec.decode(InputCodec.encode(500, 8, function(tick: number)
			return intents[tick]
		end))
		check.equal(packet.Tick, 500)
		check.equal(#packet.Intents, 3, "inputs, as many as there are")
		for index, intent in packet.Intents do
			local sent = intents[501 - index]
			check.near(intent.X, sent.X, 0.02)
			check.near(intent.Z, sent.Z, 0.02)
			check.equal(intent.Actions, sent.Actions)
		end
	end)

	test("the client predicts with the same numbers that the server reads", function()
		for _ = 1, 500 do
			local x, z = InputCodec.quantize((engine:Random() - 0.5) * 3000, (engine:Random() - 0.5) * 3000)
			local packet = InputCodec.decode(InputCodec.encode(1, 1, function()
				return { X = x, Z = z, Actions = 0 }
			end))
			check.equal(packet.Intents[1].X, x)
			check.equal(packet.Intents[1].Z, z)
		end
	end)

	test("malformed input packets are rejected without errors", function()
		local wrongCount = buffer.create(10)
		buffer.writeu8(wrongCount, 4, 2)
		local tooMany = buffer.create(5 + 9 * 5)
		buffer.writeu8(tooMany, 4, 9)
		local cases: { any } =
			{ "text", 5, {}, true, buffer.create(0), buffer.create(5), buffer.create(10), wrongCount, tooMany }
		for index, case in cases do
			check.equal(InputCodec.decode(case), nil, `case {index}`)
		end
		check.equal(InputCodec.decode(nil), nil)
	end)

	test("random bytes never say anything that a player cannot", function()
		local accepted = 0
		for _ = 1, 3000 do
			local size = math.floor(engine:Random() * 50)
			local bytes = randomBuffer(size)
			if size > 4 then
				buffer.writeu8(bytes, 4, math.floor((size - 5) / 5))
			end
			local packet = InputCodec.decode(bytes)
			for _, intent in if packet then packet.Intents else {} do
				accepted += 1
				check.that(math.abs(intent.X) <= 2.001 * RADIUS, "too far")
				check.that(math.abs(intent.Z) <= 2.001 * RADIUS, "too far")
				check.between(intent.Actions, 0, 3, "actions")
			end
		end
		check.that(accepted > 100, "nothing was accepted, so nothing was checked")
	end)

	-- Snapshots

	local function randomBody(masses: { number }, tick: number): any
		local body = Body.new()
		for _, mass in masses do
			local x, z = randomPlace(60)
			local piece = Body.add(body, x, z, mass, tick + math.floor(engine:Random() * 600))
			piece.VX, piece.VZ = (engine:Random() - 0.5) * 300, (engine:Random() - 0.5) * 300
		end
		return body
	end

	local function randomOthers(count: number): { any }
		local others = {}
		for index = 1, count do
			local x, z = randomPlace()
			others[index] = {
				Id = CellId.of(index, index % 8),
				X = x,
				Z = z,
				Radius = CellMath.radius(20 + engine:Random() * (Config.Cell.MaxMass - 20)),
				Shielded = index % 3 == 0,
			}
		end
		return others
	end

	test("a snapshot keeps the own cells exact and the others precise enough to draw", function()
		local tick = 123456
		local body = randomBody({ 20, 700.25, Config.Cell.MaxMass }, tick)
		body.ThrowTick = tick + 3
		local others = randomOthers(5)
		others[6] = { Id = 65535, X = 0, Z = 0, Radius = CellMath.radius(Config.Cell.MaxMass), Shielded = true }
		local packets = SnapshotCodec.encode(3, tick, 4, 17, { Body = body, ShieldTicks = 33 }, others)
		check.equal(#packets, 1)
		local snapshot = SnapshotCodec.decode(packets[1])
		check.equal(snapshot.Arena, 3)
		check.equal(snapshot.Tick, tick)
		check.equal(snapshot.InputLead, 4)
		check.equal(snapshot.Followed, 17)
		check.equal(snapshot.Part, 1)
		check.equal(snapshot.Parts, 1)
		check.equal(snapshot.Own.ShieldTicks, 33)
		check.equal(snapshot.Own.Body.NextSlot, body.NextSlot)
		check.equal(snapshot.Own.Body.ThrowTick, body.ThrowTick)
		check.equal(#snapshot.Own.Body.Pieces, 3)
		for index, piece in snapshot.Own.Body.Pieces do
			local source = body.Pieces[index]
			check.equal(piece.Slot, source.Slot)
			check.equal(piece.MergeTick, source.MergeTick)
			check.equal(piece.Radius, CellMath.radius(piece.Mass))
			for _, key in { "X", "Z", "VX", "VZ", "Mass" } do
				check.near(piece[key], source[key], 1e-3, key)
			end
		end
		check.equal(#snapshot.Others, 6)
		for index, cell in snapshot.Others do
			local source = others[index]
			check.equal(cell.Id, source.Id)
			check.equal(cell.Shielded, source.Shielded)
			check.near(cell.X, source.X, PLACE_ERROR)
			check.near(cell.Z, source.Z, PLACE_ERROR)
			check.near(cell.Radius, source.Radius, 0.002)
		end
	end)

	test("times that are over or too long travel as the nearest possible one", function()
		local body = randomBody({ 50, 60 }, 1000)
		body.Pieces[1].MergeTick, body.Pieces[2].MergeTick = 10, 1e6
		body.ThrowTick = 10
		local own =
			SnapshotCodec.decode(SnapshotCodec.encode(1, 1000, nil, 0, { Body = body, ShieldTicks = 0 }, {})[1]).Own
		check.equal(own.Body.Pieces[1].MergeTick, 1000)
		check.equal(own.Body.Pieces[2].MergeTick, 1000 + 65535)
		check.equal(own.Body.ThrowTick, 1000)
	end)

	test("a snapshot tells late inputs from no inputs at all", function()
		local function leadThrough(lead: number?): number?
			return SnapshotCodec.decode(SnapshotCodec.encode(1, 1, lead, 0, nil, {})[1]).InputLead
		end
		for _, lead in { -127, -3, 0, 5, 127 } do
			check.equal(leadThrough(lead), lead)
		end
		check.equal(leadThrough(-5000), -127)
		check.equal(leadThrough(nil), nil)
	end)

	test("a crowded screen travels in several packets that fit", function()
		local body = randomBody(table.create(MAX_PIECES, 90), 50)
		for _, count in { 0, 70, 75, 76, 77, 85, 86, 87, 88, 200, 400 } do
			local others = randomOthers(count)
			local packets = SnapshotCodec.encode(2, 50, 2, 1, { Body = body, ShieldTicks = 0 }, others)
			local seen, ids = 0, {}
			for part, packet in packets do
				check.that(buffer.len(packet) <= Config.Net.MaxPacketBytes, `{buffer.len(packet)} bytes`)
				local snapshot = SnapshotCodec.decode(packet)
				check.equal(snapshot.Part, part)
				check.equal(snapshot.Parts, #packets)
				check.equal(snapshot.Arena, 2)
				check.equal(snapshot.Own ~= nil, part == 1, "own cells")
				for _, cell in snapshot.Others do
					check.equal(ids[cell.Id], nil, "a cell that travels twice")
					ids[cell.Id] = true
					seen += 1
				end
			end
			check.equal(seen, count, "cells received")
		end
	end)

	-- Events

	test("every kind of event arrives with all its fields", function()
		local tick = 9000
		local x, z = randomPlace()
		local fromX, fromZ = randomPlace()
		local events: { any } = {
			{ Kind = "Bite", Tick = tick, Pellet = Config.Food.Count, CellId = 65535, X = x, Z = z },
			{ Kind = "Eaten", Tick = tick - 1, Pellet = Pellets.COUNT, CellId = 1 },
			{
				Kind = "Throw",
				Tick = tick - 2,
				Pellet = Config.Food.Count + 1,
				CellId = 0,
				Crystal = 7,
				FromX = fromX,
				FromZ = fromZ,
				X = x,
				Z = z,
			},
			{ Kind = "Absorb", Tick = tick - 15, CellId = 16, By = 33 },
			{ Kind = "Break", Tick = tick, Crystal = 3, CellId = 40 },
			{ Kind = "Grow", Tick = tick, Crystal = 3, X = x, Z = z },
			{ Kind = "Push", Tick = tick, Crystal = 16, X = x, Z = z },
		}
		local decoded = EventCodec.decode(EventCodec.encode(tick, events))
		check.equal(#decoded, #events)
		for index, event in events do
			for key, value in event do
				if type(value) == "number" then
					check.near(decoded[index][key], value, PLACE_ERROR, `{event.Kind}.{key}`)
				else
					check.equal(decoded[index][key], value)
				end
			end
		end
		check.equal(#EventCodec.decode(EventCodec.encode(tick, {})), 0)
	end)

	test("an event that waited for too long keeps the oldest time that fits", function()
		local packet = EventCodec.encode(9000, { { Kind = "Eaten", Tick = 5000, Pellet = 1, CellId = 1 } :: any })
		check.equal(EventCodec.decode(packet)[1].Tick, 9000 - 15)
	end)

	-- Ranking and arena

	test("the ranking arrives as it was", function()
		local ranking = {
			Place = 12,
			Total = 30,
			King = 9,
			KingX = 120.5,
			KingZ = -333,
			Teams = { 700.4, 0, 1234567 },
			Allies = { { X = 1, Z = -2 }, { X = -RADIUS, Z = RADIUS } },
			Companions = { { Owner = 65000, X = 12, Z = 300 }, { Owner = 3, X = RADIUS, Z = -1 } },
			Top = {} :: { any },
		}
		for index = 1, Config.Contest.Ranking.Places do
			ranking.Top[index] = { Owner = index * 100, Mass = 100000 / index }
		end
		local decoded = RankingCodec.decode(RankingCodec.encode(ranking))
		check.equal(decoded.Place, 12)
		check.equal(decoded.Total, 30)
		check.equal(decoded.King, 9)
		check.near(decoded.KingX, 120.5, PLACE_ERROR)
		check.near(decoded.KingZ, -333, PLACE_ERROR)
		check.equal(table.concat(decoded.Teams, " "), "700 0 1234567")
		check.equal(#decoded.Allies, 2)
		for index, ally in decoded.Allies do
			check.near(ally.X, ranking.Allies[index].X, PLACE_ERROR)
			check.near(ally.Z, ranking.Allies[index].Z, PLACE_ERROR)
		end
		check.equal(#decoded.Companions, 2)
		for index, companion in decoded.Companions do
			check.equal(companion.Owner, ranking.Companions[index].Owner)
			check.near(companion.X, ranking.Companions[index].X, PLACE_ERROR)
			check.near(companion.Z, ranking.Companions[index].Z, PLACE_ERROR)
		end
		check.equal(#decoded.Top, #ranking.Top)
		for index, entry in decoded.Top do
			check.equal(entry.Owner, ranking.Top[index].Owner)
			check.near(entry.Mass, ranking.Top[index].Mass, 0.5)
		end
		local empty = RankingCodec.decode(RankingCodec.encode({
			Place = 0,
			Total = 0,
			King = 0,
			KingX = 0,
			KingZ = 0,
			Teams = {},
			Allies = {},
			Companions = {},
			Top = {},
		}))
		check.equal(#empty.Teams + #empty.Allies + #empty.Companions + #empty.Top, 0)
	end)

	test("whoever arrives receives the food and the crystals", function()
		local food, crystals = FoodField.new(), Crystals.new()
		for pellet = 1, Pellets.COUNT do
			if pellet % 5 ~= 0 then
				food:Place(pellet, Position.quantize(randomPlace(6)))
			end
		end
		for index = 1, Crystals.COUNT do
			if index % 4 ~= 0 then
				crystals:Place(index, Position.quantize(randomPlace(40)))
			end
		end
		local moved = { Position.quantize(5, -5) }
		crystals:Push(1, 100, moved[1], moved[2])

		local packet = ArenaCodec.encode(food, crystals)
		check.that(buffer.len(packet) < 12000, `{buffer.len(packet)} bytes`)
		local otherFood, otherCrystals = FoodField.new(), Crystals.new()
		ArenaCodec.decode(packet, otherFood, otherCrystals)
		for pellet = 1, Pellets.COUNT do
			check.equal(otherFood:Has(pellet), food:Has(pellet))
			if food:Has(pellet) then
				check.equal(otherFood.X[pellet], food.X[pellet])
				check.equal(otherFood.Z[pellet], food.Z[pellet])
			end
		end
		for index = 1, Crystals.COUNT do
			check.equal(otherCrystals:IsStanding(index), crystals:IsStanding(index))
			if crystals:IsStanding(index) then
				local x, z = otherCrystals:At(index, 0)
				local wantedX, wantedZ = crystals:Destination(index)
				check.equal(x, wantedX)
				check.equal(z, wantedZ)
			end
		end
		check.equal((otherCrystals:At(1, 0)), moved[1], "a crystal that was sliding is where it will stop")
	end)
end
