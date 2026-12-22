--[[
	The parts of the client that hide the network: clocks, prediction of the own cells and
	drawing of the others.
]]

local Engine = require("../harness/Engine")
local check = require("../harness/check")

return function(test)
	local engine = Engine.new({ Seed = 5, Hazards = false })
	local sandbox = engine:Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local Body = sandbox:Require("Shared/Simulation/Body")
	local Ground = sandbox:Require("Shared/Simulation/Ground")
	local Intent = sandbox:Require("Shared/Simulation/Intent")
	local CellTrack = sandbox:Require("Client/Netcode/CellTrack")
	local PredictedBody = sandbox:Require("Client/Netcode/PredictedBody")
	local Predictor = sandbox:Require("Client/Netcode/Predictor")
	local SnapshotClock = sandbox:Require("Client/Netcode/SnapshotClock")
	local TickClock = sandbox:Require("Client/Netcode/TickClock")

	local NET = Config.Net
	local GROUND = Ground.new(1)
	local QUIET = { Thrown = function() end, Joined = function() end, Drained = function() end }

	-- Every cell is { x, z, mass }.
	local function body(...: { number }): any
		local group = Body.new()
		for _, place in { ... } do
			Body.add(group, place[1], place[2], place[3], 1e6)
		end
		return group
	end
	local function own(group: any): any
		return { Body = group, ShieldTicks = 0 }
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

	test("prediction gives exactly the same result as the server, whatever the player does", function()
		local predictor = Predictor.new(GROUND, QUIET)
		local server = body({ 10, 20, 5000 })
		predictor:Reset(100, server)
		for tick = 101, 700 do
			local x, z = 300 * math.cos(tick / 20), 300 * math.sin(tick / 20)
			local actions = if tick % 90 == 0 then Intent.SPLIT elseif tick % 7 == 0 then Intent.THROW else 0
			predictor:Step(x, z, actions)
			Body.step(server, tick, { X = x, Z = z, Actions = actions }, GROUND)
			local misplaced, changed = predictor:Compare(tick, server)
			check.equal(misplaced or changed, false, `disagreement on tick {tick}`)
		end
		check.that(#server.Pieces > 4, "nothing was divided")
		for index, piece in predictor:Current().Pieces do
			check.equal(piece.X, server.Pieces[index].X)
			check.equal(piece.Z, server.Pieces[index].Z)
		end
	end)

	test("a correction replays the inputs made since then, actions included", function()
		local predictor = Predictor.new(GROUND, QUIET)
		predictor:Reset(0, body({ 0, 0, 200 }))
		for tick = 1, 20 do
			predictor:Step(500, 0, if tick == 15 then Intent.SPLIT else 0)
		end
		-- The server did not receive the first ten inputs.
		local server = body({ 0, 0, 200 })
		for tick = 1, 10 do
			Body.step(server, tick, { X = 0, Z = 0, Actions = 0 }, GROUND)
		end
		check.equal((predictor:Compare(10, server)), true)
		predictor:Replay(10, server)
		for tick = 11, 20 do
			Body.step(server, tick, { X = 500, Z = 0, Actions = if tick == 15 then Intent.SPLIT else 0 }, GROUND)
		end
		check.equal(predictor.Tick, 20)
		check.equal(#predictor:Current().Pieces, 2)
		for index, piece in predictor:Current().Pieces do
			check.equal(piece.X, server.Pieces[index].X)
		end
	end)

	test("what happens on a tick is only told once, not each time that it is replayed", function()
		local throws, joins = 0, 0
		local predictor = Predictor.new(GROUND, {
			Thrown = function()
				throws += 1
			end,
			Joined = function()
				joins += 1
			end,
			Drained = function() end,
		})
		local start = body({ 0, 0, 200 }, { 3, 0, 100 })
		start.Pieces[1].MergeTick, start.Pieces[2].MergeTick = 0, 0
		predictor:Reset(0, start)
		predictor:Step(500, 0, Intent.THROW)
		predictor:Step(500, 0, 0)
		check.equal(joins, 1)
		check.equal(throws, 2)
		predictor:Replay(0, start)
		check.equal(joins, 1, "joins after replaying")
		check.equal(throws, 2, "throws after replaying")
	end)

	test("what happens is told with the tick in which it happens", function()
		local predictor, told
		predictor = Predictor.new(GROUND, {
			Thrown = function()
				told = predictor.Tick
			end,
			Joined = function() end,
			Drained = function() end,
		})
		predictor:Reset(50, body({ 0, 0, 200 }))
		predictor:Step(500, 0, 0)
		predictor:Step(500, 0, Intent.THROW)
		check.equal(told, 52)
	end)

	test("the smallest bite of the biggest cell is noticed", function()
		local predictor = Predictor.new(GROUND, QUIET)
		local server = body({ 0, 0, Config.Cell.MaxMass - 1 })
		predictor:Reset(0, server)
		predictor:Step(0, 0, 0)
		Body.step(server, 1, { X = 0, Z = 0, Actions = 0 }, GROUND)
		local misplaced, changed = predictor:Compare(1, server)
		check.equal(changed, false, "after losing mass as expected")
		Body.setMass(server.Pieces[1], server.Pieces[1].Mass + 1)
		misplaced, changed = predictor:Compare(1, server)
		check.equal(changed, true, "after eating")
		check.equal(misplaced, false)
		predictor:Replay(1, server)
		check.equal(predictor:Current().Pieces[1].Mass, server.Pieces[1].Mass)
	end)

	test("losing or gaining a cell is noticed", function()
		local predictor = Predictor.new(GROUND, QUIET)
		predictor:Reset(0, body({ 0, 0, 100 }, { 50, 0, 100 }))
		predictor:Step(0, 0, 0)
		for _, server in { body({ 0, 0, 100 }), body({ 0, 0, 100 }, { 50, 0, 100 }, { -50, 0, 100 }) } do
			check.equal((select(2, predictor:Compare(1, server))), true)
		end
	end)

	test("the history forgets old ticks", function()
		local predictor = Predictor.new(GROUND, QUIET)
		predictor:Reset(0, body({ 0, 0, 20 }))
		for _ = 1, 200 do
			predictor:Step(0.5, 0, 0)
		end
		check.equal(predictor:Has(200), true)
		check.equal(predictor:Has(200 - Predictor.SIZE + 1), true)
		check.equal(predictor:Has(200 - Predictor.SIZE), false)
		check.equal(predictor:Has(201), false)
		check.equal(predictor:IntentAt(200).X, 0.5)
		check.equal(predictor:IntentAt(50), nil)
	end)

	-- PredictedBody

	-- One that has been running for half a second, without moving.
	local function predicted(...: { number }): any
		local prediction = PredictedBody.new(GROUND, QUIET)
		prediction:OnSnapshot(100, own(body(...)), nil, 0.1)
		for _ = 1, 30 do
			prediction:Update(1 / 60, 0, 0, 0, 0)
		end
		return prediction
	end

	test("a correction does not move the cell on screen, it fades in", function()
		-- So big that it does not move to go to a place that is 5 studs away.
		local prediction = predicted({ 0, 0, 2000 })
		local cell = prediction.Pieces[0]
		local before = cell.X
		local server = Body.new()
		Body.copy(prediction._predictor:_entry(110).Body, server)
		server.Pieces[1].X += 5
		prediction:OnSnapshot(110, own(server), nil, 0.1)
		check.equal(prediction.Corrections, 1)
		check.near(cell.X, before, 1e-6, "position right after the correction")
		local previous = cell.X
		for _ = 1, 60 do
			prediction:Update(1 / 60, 0, 0, 0, 0)
			check.that(cell.X >= previous - 1e-9 and cell.X - previous < 1, "the correction is not smooth")
			previous = cell.X
		end
		check.near(cell.X, 5, 0.01, "position one second later")
	end)

	test("a huge correction is applied at once", function()
		local prediction = predicted({ 0, 0, 20 })
		local far = NET.SnapDistance + 60
		prediction:OnSnapshot(110, own(body({ far, 0, 20 })), nil, 0.1)
		check.near(prediction.Pieces[0].X, far, 15)
	end)

	test("cells come and go as the server says, without moving the ones that stay", function()
		local prediction = predicted({ 0, 0, 50 })
		local newest = body({ 0, 0, 50 }, { 80, 0, 60 })
		prediction:OnSnapshot(110, own(newest), nil, 0.1)
		check.near(prediction.Pieces[1].X, 80, 15)
		check.near(prediction.Pieces[0].X, 0, 1e-6)
		newest = body({ 0, 0, 50 }, { 80, 0, 60 })
		table.remove(newest.Pieces, 1)
		prediction:OnSnapshot(112, own(newest), nil, 0.1)
		check.equal(prediction.Pieces[0], nil)
		check.that(prediction.Pieces[1] ~= nil, "the wrong cell is gone")
	end)

	test("dividing is seen at once, from the inside of the cell", function()
		local prediction = predicted({ 0, 0, 200 })
		prediction:Update(1 / 60, 300, 0, Intent.SPLIT, 0)
		prediction:Update(1 / 60, 300, 0, 0, 0)
		local half = prediction.Pieces[1]
		check.that(half ~= nil, "there is only one cell")
		check.between(half.X, 0, 8, "where the new cell begins")
		check.equal(#prediction:Newest().Pieces, 2, "it was divided more than once")
	end)

	test("an action between two ticks waits for the next one", function()
		local prediction = predicted({ 0, 0, 200 })
		local divided = false
		for _ = 1, 20 do
			-- A very fast screen: most frames have no tick.
			local packet = prediction:Update(1 / 400, 300, 0, if divided then 0 else Intent.SPLIT, 0)
			divided = true
			if packet then
				break
			end
		end
		check.equal(#prediction:Newest().Pieces, 2)
	end)

	test("each packet carries the last intents, for when one is lost", function()
		local InputCodec = sandbox:Require("Shared/Net/InputCodec")
		local prediction = predicted({ 0, 0, 200 })
		for _ = 1, 40 do
			prediction:Update(1 / 60, 100, 50, 0, Intent.THROW)
		end
		local packet
		repeat
			packet = prediction:Update(1 / 60, 100, 50, 0, Intent.THROW)
		until packet
		local decoded = InputCodec.decode(packet)
		check.equal(decoded.Tick, prediction:Tick())
		check.equal(#decoded.Intents, NET.InputRedundancy)
		for _, intent in decoded.Intents do
			check.near(intent.X, 100, 0.02)
			check.equal(intent.Actions, Intent.THROW)
		end
	end)

	test("in another arena the prediction starts again, with its rules", function()
		local prediction = predicted({ 0, 0, 200 })
		local fastest = #Config.Modes
		local ground = Ground.new(fastest)
		check.that(ground.Rules.Speed > 1, "the last mode is as fast as the first one")
		prediction:Enter(ground)
		check.equal(prediction.Active, false, "it goes on with the cells of the other arena")
		check.equal(next(prediction.Pieces), nil, "cells on screen")
		check.equal(prediction:Update(1 / 60, 300, 0, 0, 0), nil, "it sends something")

		prediction:OnSnapshot(4000, own(body({ 0, 0, 200 })), nil, 0.1)
		local server = body({ 0, 0, 200 })
		Body.copy(prediction._predictor:_entry(4000).Body, server)
		local from = prediction:Tick()
		for tick = 4001, from do
			Body.step(server, tick, prediction._predictor:IntentAt(tick), ground)
		end
		for _ = 1, 40 do
			prediction:Update(1 / 30, 300, 0, 0, 0)
		end
		for tick = from + 1, prediction:Tick() do
			Body.step(server, tick, prediction._predictor:IntentAt(tick), ground)
		end
		check.equal(prediction:Newest().Pieces[1].X, server.Pieces[1].X)
		check.that(server.Pieces[1].X > 20, "it has not moved")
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
		check.equal(track:FirstTick(), 10)
		check.equal(track:LastTick(), 14)
		check.near((track:At(13)), 3, 1e-9, "a tick in the past")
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
