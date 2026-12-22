local Engine = require("../harness/Engine")
local check = require("../harness/check")

return function(test)
	local engine = Engine.new({ Seed = 5 })
	local sandbox = engine:Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local CellMotion = sandbox:Require("Shared/Simulation/CellMotion")
	local CellTrack = sandbox:Require("Client/Netcode/CellTrack")
	local PredictedCell = sandbox:Require("Client/Netcode/PredictedCell")
	local Predictor = sandbox:Require("Client/Netcode/Predictor")
	local SnapshotClock = sandbox:Require("Client/Netcode/SnapshotClock")
	local TickClock = sandbox:Require("Client/Netcode/TickClock")

	local NET = Config.Net
	local DT = 1 / NET.TickRate

	local function state(x: number, z: number, vx: number?): any
		return { Id = 1, X = x, Z = z, VX = vx or 0, VZ = 0, Mass = Config.Cell.StartMass }
	end

	-- TickClock

	test("the clock produces the right number of ticks at any frame rate", function()
		for _, fps in { 24, 30, 60, 144, 240 } do
			local clock = TickClock.new()
			clock:Start(0)
			local ticks = 0
			for _ = 1, fps * 10 do
				ticks += clock:Advance(1 / fps)
				check.between(clock.Alpha, 0, 1, "alpha")
			end
			check.between(ticks, 299, 300, `ticks at {fps} fps`)
		end
	end)

	test("the clock settles at the wanted lead", function()
		-- A connection where inputs take 5 ticks to arrive after a snapshot was sent.
		for _, start in { -3, 0, 2, 6 } do
			local clock = TickClock.new()
			clock:Start(5 + start)
			local clientTime, serverTime = 5 + start, 0
			for _ = 1, 60 * 12 do
				clientTime += clock:Advance(1 / 60)
				serverTime += 0.5
				if serverTime % 2 == 0 then
					local distance = clientTime - serverTime
					clock:Feedback(serverTime, distance, distance - 5)
				end
			end
			local lead = clientTime - serverTime - 5
			check.near(lead, NET.TargetInputLead, 1, `lead when starting {start} ticks ahead`)
			check.near(clock.Distance, 5 + NET.TargetInputLead, 0.6, "measured distance")
		end
	end)

	test("the clock asks for a restart only when it is far off", function()
		local clock = TickClock.new()
		clock:Start(10)
		check.equal(clock:Feedback(9, 5, -50), true, "inputs from before the start")
		check.equal(clock:Feedback(14, 5, -50), true, "the last of them, arriving late")
		check.equal(clock:Feedback(30, 5, nil), true, "no inputs yet")
		check.equal(clock:Feedback(32, 5, NET.TargetInputLead - NET.ResyncTicks + 1), true, "small error")
		clock:Start(20)
		check.equal(clock:Feedback(40, 5, -20), false, "large error")
		check.equal(clock.Distance, 5 + NET.TargetInputLead + 20, "distance for the restart")
	end)

	-- Predictor

	test("prediction gives exactly the same result as the server", function()
		local predictor = Predictor.new()
		local server = state(10, 20)
		predictor:Reset(100, server)
		for tick = 101, 400 do
			local x, z = math.cos(tick / 20), math.sin(tick / 20)
			predictor:Step(x, z)
			CellMotion.step(server, x, z, DT)
			check.equal(predictor:IsMisplaced(tick, server), false)
			check.equal(predictor:HasOtherMass(tick, server), false)
		end
		local x, z = predictor:Sample(1)
		check.equal(x, server.X)
		check.equal(z, server.Z)
	end)

	test("a correction replays the inputs made since then", function()
		local predictor = Predictor.new()
		predictor:Reset(0, state(0, 0))
		for _ = 1, 20 do
			predictor:Step(1, 0)
		end
		-- The server did not receive the first ten inputs.
		local server = state(0, 0)
		for _ = 1, 10 do
			CellMotion.step(server, 0, 0, DT)
		end
		check.equal(predictor:IsMisplaced(10, server), true)
		predictor:Replay(10, server)
		for _ = 11, 20 do
			CellMotion.step(server, 1, 0, DT)
		end
		check.equal(predictor.Tick, 20)
		check.near((predictor:Sample(1)), server.X, 1e-9)
	end)

	test("the smallest bite of the biggest cell is noticed", function()
		local predictor = Predictor.new()
		local server = state(0, 0)
		server.Mass = Config.Cell.MaxMass - 1
		predictor:Reset(0, server)
		predictor:Step(0, 0)
		CellMotion.step(server, 0, 0, DT)
		check.equal(predictor:HasOtherMass(1, server), false, "after losing mass as expected")
		server.Mass += 1
		check.equal(predictor:HasOtherMass(1, server), true, "after eating")
		check.equal(predictor:IsMisplaced(1, server), false)
		predictor:Replay(1, server)
		check.equal(predictor:Mass(), server.Mass)
	end)

	test("the history forgets old ticks", function()
		local predictor = Predictor.new()
		predictor:Reset(0, state(0, 0))
		for _ = 1, 200 do
			predictor:Step(0.5, 0)
		end
		check.equal(predictor:Has(200), true)
		check.equal(predictor:Has(200 - Predictor.SIZE + 1), true)
		check.equal(predictor:Has(200 - Predictor.SIZE), false)
		check.equal(predictor:Has(201), false)
		check.equal((predictor:InputAt(200)), 0.5)
		check.equal((predictor:InputAt(50)), 0)
	end)

	-- PredictedCell

	test("a correction does not move the cell on screen, it fades in", function()
		local cell = PredictedCell.new()
		cell:OnSnapshot(100, state(0, 0), nil, 0.1)
		for _ = 1, 30 do
			cell:Update(1 / 60, 0, 0)
		end
		local before = cell.X
		cell:OnSnapshot(110, state(5, 0), nil, 0.1)
		check.equal(cell.Corrections, 1)
		check.near(cell.X, before, 1e-6, "position right after the correction")
		local previous = cell.X
		for _ = 1, 60 do
			cell:Update(1 / 60, 0, 0)
			check.that(cell.X >= previous - 1e-9 and cell.X - previous < 1, "the correction is not smooth")
			previous = cell.X
		end
		check.near(cell.X, 5, 0.01, "position one second later")
	end)

	test("a huge correction is applied at once", function()
		local cell = PredictedCell.new()
		cell:OnSnapshot(100, state(0, 0), nil, 0.1)
		for _ = 1, 30 do
			cell:Update(1 / 60, 0, 0)
		end
		cell:OnSnapshot(110, state(NET.SnapDistance + 20, 0), nil, 0.1)
		check.near(cell.X, NET.SnapDistance + 20, 0.01)
	end)

	-- CellTrack and SnapshotClock

	test("other cells move between snapshots and glide a little without them", function()
		local track = CellTrack.new()
		track:Push(10, 0, 0, 4)
		check.equal((track:Sample(9)), 0, "with one point")
		track:Push(12, 2, -4, 5)
		track:Push(14, 4, -8, 6)
		local x, z, radius, vx, vz = track:Sample(11)
		check.near(x, 1, 1e-9)
		check.near(z, -2, 1e-9)
		check.near(radius, 4.5, 1e-9)
		check.near(vx, NET.TickRate, 1e-9)
		check.near(vz, -2 * NET.TickRate, 1e-9)
		check.near((track:Sample(13.5)), 3.5, 1e-9)
		check.near((track:Sample(5)), 0, 1e-9, "before the first point")
		check.near((track:Sample(16)), 6, 1e-9, "extrapolated")
		check.near((track:Sample(100)), 4 + NET.MaxExtrapolation, 1e-9, "extrapolation limit")
		check.near((select(3, track:Sample(100))), 6, 1e-9, "the radius is not extrapolated")
	end)

	test("late news about another cell fade in instead of making it jump", function()
		local track = CellTrack.new()
		track:Push(10, 0, 0, 4)
		track:Push(12, 4, 0, 4)
		check.near((track:Sample(16)), 12, 1e-9, "gliding without news")
		track:Push(14, 4, 0, 4) -- it had stopped
		track:Push(16, 4, 0, 4)
		local previous = track:Sample(16)
		check.near(previous, 12, 1e-9, "right after the news")
		for tick = 16.5, 40, 0.5 do
			local x = track:Sample(tick)
			check.that(x <= previous and previous - x < 1.5, "the correction is not smooth")
			previous = x
		end
		check.near(previous, 4, 0.01, "at the end")
	end)

	test("a track stays correct after recycling its points", function()
		local track = CellTrack.new()
		for tick = 0, 200, 2 do
			track:Push(tick, tick * 3, 0, 4)
			if tick > 4 then
				check.near((track:Sample(tick - 3.5)), (tick - 3.5) * 3, 1e-9)
			end
		end
	end)

	test("the drawing clock ignores jitter", function()
		local clock = SnapshotClock.new()
		local now, worst = 0, 0
		local arrivals = {}
		for tick = 0, 900, 2 do
			table.insert(arrivals, { Tick = tick, At = tick / NET.TickRate + 0.1 + engine:Random() * 0.04 })
		end
		local drawn: number? = nil
		while #arrivals > 0 do
			now += 1 / 60
			while #arrivals > 0 and arrivals[1].At <= now do
				clock:Observe(table.remove(arrivals, 1).Tick)
			end
			local tick = clock:Advance(1 / 60)
			if drawn and now > 2 then
				worst = math.max(worst, math.abs(tick - drawn - NET.TickRate / 60))
			end
			drawn = tick
		end
		check.that(worst < 0.05, `the drawing clock jumped {worst} ticks`)
	end)

	test("the drawing clock recovers at once from a long pause", function()
		local clock = SnapshotClock.new()
		clock:Observe(0)
		clock:Advance(1 / 60)
		clock:Observe(500)
		check.near(clock:Advance(0), 500 - NET.InterpolationDelay, 1e-9)
	end)
end
