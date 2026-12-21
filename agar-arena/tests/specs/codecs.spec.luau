local Engine = require("../harness/Engine")
local check = require("../harness/check")

return function(test)
	local engine = Engine.new({ Seed = 7 })
	local sandbox = engine:Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local CellMath = sandbox:Require("Shared/Simulation/CellMath")
	local InputCodec = sandbox:Require("Shared/Net/InputCodec")
	local SnapshotCodec = sandbox:Require("Shared/Net/SnapshotCodec")

	test("inputs survive the trip, newest first", function()
		local packet = InputCodec.decode(InputCodec.encode(500, 3, function(tick: number)
			return (tick - 498) / 4, -(tick - 498) / 4
		end))
		check.equal(packet.Tick, 500)
		check.equal(packet.Count, 3)
		for index = 1, 3 do
			local expected = (3 - index) / 4
			check.near(packet.X[index], expected, 1e-4)
			check.near(packet.Z[index], -expected, 1e-4)
		end
	end)

	test("the client predicts with the same numbers the server reads", function()
		for _ = 1, 500 do
			local angle, length = engine:Random() * 2 * math.pi, engine:Random()
			local x, z = InputCodec.quantize(length * math.cos(angle), length * math.sin(angle))
			local packet = InputCodec.decode(InputCodec.encode(1, 1, function()
				return x, z
			end))
			check.equal(packet.X[1], x)
			check.equal(packet.Z[1], z)
		end
	end)

	test("a direction longer than 1 is shortened", function()
		local bytes = buffer.create(9)
		buffer.writeu8(bytes, 4, 1)
		buffer.writei16(bytes, 5, 32767)
		buffer.writei16(bytes, 7, -32768)
		local packet = InputCodec.decode(bytes)
		check.near(math.sqrt(packet.X[1] ^ 2 + packet.Z[1] ^ 2), 1, 1e-9)
	end)

	test("malformed input packets are rejected without errors", function()
		local wrongCount = buffer.create(9)
		buffer.writeu8(wrongCount, 4, 2)
		local tooMany = buffer.create(5 + 9 * 4)
		buffer.writeu8(tooMany, 4, 9)
		local cases: { any } =
			{ "text", 5, {}, true, buffer.create(0), buffer.create(5), buffer.create(9), wrongCount, tooMany }
		for index, case in cases do
			check.equal(InputCodec.decode(case), nil, `case {index}`)
		end
		check.equal(InputCodec.decode(nil), nil)
	end)

	test("random bytes never give an invalid direction", function()
		for _ = 1, 2000 do
			local size = math.floor(engine:Random() * 45)
			local bytes = buffer.create(size)
			for offset = 0, size - 1 do
				buffer.writeu8(bytes, offset, math.floor(engine:Random() * 256))
			end
			if size > 4 then
				buffer.writeu8(bytes, 4, (size - 5) // 4)
			end
			local packet = InputCodec.decode(bytes)
			if packet then
				for index = 1, packet.Count do
					check.that(packet.X[index] ^ 2 + packet.Z[index] ^ 2 <= 1 + 1e-9, "direction longer than 1")
				end
			end
		end
	end)

	local function cell(id: number, mass: number): any
		local angle = engine:Random() * 2 * math.pi
		local distance = engine:Random() * (Config.Arena.Radius - CellMath.radius(mass))
		return {
			Id = id,
			X = distance * math.cos(angle),
			Z = distance * math.sin(angle),
			VX = engine:Random() * 40,
			VZ = -engine:Random() * 40,
			Mass = mass,
		}
	end

	test("a snapshot keeps the own cell exact and the others precise enough to draw", function()
		local cells = { cell(1, 20), cell(65535, Config.Cell.MaxMass), cell(300, 750) }
		local own = cells[3]
		local snapshot = SnapshotCodec.decode(SnapshotCodec.encode(123456, 4, own, cells))
		check.equal(snapshot.Tick, 123456)
		check.equal(snapshot.InputLead, 4)
		check.equal(snapshot.Own.Id, 300)
		for _, key in { "X", "Z", "VX", "VZ", "Mass" } do
			check.near(snapshot.Own[key], own[key], 1e-4, key)
		end
		check.equal(#snapshot.Others, 2)
		for index, state in snapshot.Others do
			local source = cells[index]
			check.equal(state.Id, source.Id)
			check.near(state.X, source.X, 0.01)
			check.near(state.Z, source.Z, 0.01)
			check.near(state.Radius, CellMath.radius(source.Mass), 0.002)
		end
	end)

	test("a snapshot tells late inputs from no inputs at all", function()
		for _, lead in { -127, -3, 0, 5, 127 } do
			check.equal(SnapshotCodec.decode(SnapshotCodec.encode(1, lead, nil, {})).InputLead, lead)
		end
		check.equal(SnapshotCodec.decode(SnapshotCodec.encode(1, -5000, nil, {})).InputLead, -127)
		check.equal(SnapshotCodec.decode(SnapshotCodec.encode(1, nil, nil, {})).InputLead, nil)
	end)

	test("a full server fits in one packet", function()
		local cells = {}
		for id = 1, Config.Game.MaxPlayers do
			cells[id] = cell(id, 100)
		end
		local size = buffer.len(SnapshotCodec.encode(1, 0, cells[1], cells))
		check.equal(size, SnapshotCodec.size(Config.Game.MaxPlayers - 1))
		check.that(size <= Config.Net.MaxPacketBytes, `{size} bytes`)
	end)
end
