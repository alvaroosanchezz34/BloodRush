--[[
	How the whole game behaves over good, bad and interrupted connections. The specs that
	look for exact results run without food, because eating cannot be predicted.
]]

local roblox = require("@lune/roblox")

local check = require("../harness/check")
local play = require("../harness/play")

local KeyCode = roblox.Enum.KeyCode
local checkQuiet, start, world, serverWorld = play.quiet, play.start, play.world, play.serverWorld

-- Studs of error that nobody can see and that are not corrected (Net.CorrectionTolerance).
-- After an interruption something so small can be left; without them, there is no error.
local IGNORED = 0.05

return function(test)
	test("on a good connection the prediction is never wrong", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Ping = 0.05, Jitter = 0.01 } })
		local history = play.recordServer(server)
		play.join(engine, ana)
		local result = play.measure(ana, history)
		play.steerInCircles(ana, 120)
		engine:Run(20)
		local _, worst = result.Error()
		check.that(worst < 0.01, `the prediction was {worst} studs away`)
		check.equal(world(ana).Prediction.Corrections, 0, "corrections")
		check.equal(world(ana).Prediction.Restarts, 0, "restarts")
		check.that(result.WorstOwnSpeed < 1.03, `the cell moved at {result.WorstOwnSpeed} times its speed`)
		checkQuiet(engine)
	end)

	test("dividing, throwing and joining are predicted exactly too, dangers included", function()
		local engine, server, ana = start(
			{ Pellets = 0, Hazards = true, Changes = { { "Modes", "Crystals = %d+", "Crystals = 0" } } },
			{ { Ping = 0.12, Jitter = 0.01 } }
		)
		local history = play.recordServer(server)
		play.join(engine, ana)
		-- Eating cannot be predicted, so what is thrown disappears at once.
		local arena = serverWorld(server)
		arena._land = function()
			table.clear(arena._flights)
			table.clear(arena._flying)
		end
		-- Next to a whirlpool, so that the water moves them all the time.
		local Whirlpools = server:Require("Shared/Simulation/Whirlpools")
		local x, z = Whirlpools.place(arena.Ground, 1, arena.Tick)
		play.put(server, ana, { x + 40, z, 900 })
		engine:Run(1)
		local prediction = world(ana).Prediction
		local before = prediction.Corrections
		local result = play.measure(ana, history)
		play.steerInCircles(ana, 50)
		local most = 1
		for second = 1, 32 do
			if second == 2 or second == 4 or second == 6 then
				ana:Press(KeyCode.Space)
			elseif second % 5 == 0 then
				ana:Press(KeyCode.W)
			end
			engine:Run(1)
			most = math.max(most, #prediction:Newest().Pieces)
		end
		check.equal(most, 8, "cells at once")
		check.that(#prediction:Newest().Pieces < 8, "they never joined")
		local _, worst = result.Error()
		check.that(worst < 0.01, `the prediction was {worst} studs away`)
		check.equal(prediction.Corrections, before, "corrections")
		checkQuiet(engine)
	end)

	for _, network in
		{
			{ Name = "wifi", Ping = 0.09, Jitter = 0.03, Loss = 0.01, Average = 0.01, Other = 1, Jump = 1.5 },
			{ Name = "bad mobile", Ping = 0.2, Jitter = 0.06, Loss = 0.05, Average = 0.03, Other = 1, Jump = 2.5 },
			{ Name = "awful", Ping = 0.35, Jitter = 0.12, Loss = 0.15, Average = 0.1, Other = 1.2, Jump = 4 },
		}
	do
		test(`the game stays smooth and fair with a {network.Name} connection`, function()
			local settings = { Ping = network.Ping, Jitter = network.Jitter, Loss = network.Loss }
			local engine, server, ana, beto = start({ Seed = 9 }, { settings, settings })
			local history = play.recordServer(server)
			play.join(engine, ana, beto)
			-- Close enough to see each other all the time.
			play.put(server, ana, { -40, 0, 30 })
			play.put(server, beto, { 40, 0, 30 })
			play.steerInCircles(ana, 100)
			play.steerInCircles(beto, -100)
			engine:Run(3) -- the first guess of the delay can need one correction
			local result = play.measure(ana, history)
			engine:Run(30)
			local average = result.Error()
			check.that(average < network.Average, `the prediction is {average} studs away on average`)
			check.that(result.WorstOwnSpeed < 1.05, `the own cell moved at {result.WorstOwnSpeed} times its speed`)
			check.between(result.OtherSpeed(0.98), 0.5, network.Other, "speed of the other cell, in times its own")
			-- When three packets in a row are lost it stops, and then has to hurry.
			check.that(result.WorstOtherSpeed < network.Jump, `the other cell jumps: {result.WorstOtherSpeed}`)
			check.that(world(ana).Prediction.Restarts <= 1, `{world(ana).Prediction.Restarts} restarts`)
			checkQuiet(engine)
		end)
	end

	test("other players are seen where they were a moment ago", function()
		local engine, server, ana, beto = start({}, { { Ping = 0.08, Jitter = 0.02 }, { Ping = 0.08 } })
		local history = play.recordServer(server)
		play.join(engine, ana, beto)
		play.put(server, ana, { -30, 0, 30 })
		play.put(server, beto, { 30, 0, 30 })
		play.steerInCircles(beto, 90)
		engine:Run(2)
		local seen
		for _, cell in world(ana).Cells do
			if not cell.IsOwn then
				seen = cell
			end
		end
		-- Finds the delay that best explains what Ana sees.
		local tick = serverWorld(server).Tick
		local best, bestDelay = math.huge, 0
		for delay = 0, 20 do
			local past = history[tick - delay] and history[tick - delay][seen.Id]
			if past then
				local distance = math.sqrt((past.X - seen.X) ^ 2 + (past.Z - seen.Z) ^ 2)
				if distance < best then
					best, bestDelay = distance, delay
				end
			end
		end
		check.that(best < 0.8, `never closer than {best} studs`)
		check.that(bestDelay / 30 < 0.22, `seen {bestDelay / 30} seconds late`)
	end)

	test("a client that freezes for a second recovers by itself", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Ping = 0.1, Jitter = 0.02 } })
		local history = play.recordServer(server)
		play.join(engine, ana)
		play.steerInCircles(ana, 60)
		engine:Run(3)
		ana.Stall = 1.2
		engine:Run(3)
		local result = play.measure(ana, history)
		engine:Run(5)
		local _, worst = result.Error()
		check.that(worst < IGNORED, `still {worst} studs away`)
		check.that(result.WorstOwnSpeed < 1.1, "the cell still jumps")
		checkQuiet(engine)
	end)

	test("a server that freezes for a second recovers too", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { { Ping = 0.1, Jitter = 0.02 }, {} })
		local history = play.recordServer(server)
		play.join(engine, ana, beto)
		play.put(server, ana, { -40, 0, 20 })
		play.put(server, beto, { 40, 0, 20 })
		play.steerInCircles(ana, 60)
		play.steerInCircles(beto, 60)
		engine:Run(3)
		local tick, longest = serverWorld(server).Tick, 0
		server:OnFrame(function()
			longest = math.max(longest, serverWorld(server).Tick - tick)
			tick = serverWorld(server).Tick
		end)
		server.Stall = 1.2
		engine:Run(5)
		local result = play.measure(ana, history)
		engine:Run(5)
		local _, worst = result.Error()
		check.that(worst < IGNORED, `still {worst} studs away`)
		check.between(result.WorstOtherSpeed, 0.5, 1.1, "speed of the other cell, in times its own")
		check.that(longest <= 8, `{longest} ticks were simulated in one frame`)
		checkQuiet(engine)
	end)

	test("a snapshot that arrives after a newer one, or that is about another arena, is ignored", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { -40, 0, 20 })
		play.put(server, beto, { 40, 0, 20 })
		play.steerInCircles(ana, 60)
		play.steerInCircles(beto, 60)
		engine:Run(1)
		local SnapshotCodec = server:Require("Shared/Net/SnapshotCodec")
		local Body = server:Require("Shared/Simulation/Body")
		local state, old = serverWorld(server), Body.new()
		Body.copy(play.colony(server, ana), old)
		local others = table.clone(play.colony(server, beto).Pieces)
		for index, cell in others do
			others[index] = table.clone(cell)
		end
		local packets = SnapshotCodec.encode(1, state.Tick, 2, 0, { Body = old, ShieldTicks = 0 }, others)
		engine:Run(2)
		local result = play.measure(ana, {})
		-- The same with one about another arena, whatever its tick: the player has just left it.
		local elsewhere = SnapshotCodec.encode(2, state.Tick + 60, 2, 0, { Body = old, ShieldTicks = 0 }, others)
		for _ = 1, 10 do
			server:Find("Shared/Remotes/Snapshot"):FireClient(ana.ServerPlayer, packets[1])
			server:Find("Shared/Remotes/Snapshot"):FireClient(ana.ServerPlayer, elsewhere[1])
			engine:Run(0.1)
		end
		check.equal(world(ana).Prediction.Restarts, 0, "restarts")
		check.equal(world(ana).Prediction.Corrections, 0, "corrections")
		check.between(result.WorstOtherSpeed, 0.5, 1.05, "speed of the other cell, in times its own")
		checkQuiet(engine)
	end)

	test("a cell that has been absorbed does not come back with a snapshot of the past", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { -40, 0, 400 })
		play.put(server, beto, { 20, 0, 50 })
		play.stop(ana)
		play.stop(beto)
		engine:Run(1)
		local SnapshotCodec = server:Require("Shared/Net/SnapshotCodec")
		local Body = server:Require("Shared/Simulation/Body")
		local EventCodec = server:Require("Shared/Net/EventCodec")
		local state = serverWorld(server)
		local own, prey = Body.new(), table.clone(play.colony(server, beto).Pieces[1])
		Body.copy(play.colony(server, ana), own)
		-- The event arrives before the last snapshot in which the prey was still there.
		local late = SnapshotCodec.encode(1, state.Tick + 60, 2, 0, { Body = own, ShieldTicks = 0 }, { prey })
		local absorb = { Kind = "Absorb", Tick = state.Tick + 61, CellId = prey.Id, By = play.own(ana).Id }
		local news = EventCodec.encode(state.Tick + 61, { absorb })
		check.that(world(ana).Cells[prey.Id], "the prey cannot be seen")
		server:Find("Shared/Remotes/WorldEvent"):FireClient(ana.ServerPlayer, "Events", news)
		engine:Run(0.05)
		check.equal(world(ana).Cells[prey.Id], nil, "it has not been absorbed")
		server:Find("Shared/Remotes/Snapshot"):FireClient(ana.ServerPlayer, late[1])
		engine:Run(0.4)
		check.equal(world(ana).Cells[prey.Id], nil, "it has come back")
	end)

	test("an own cell that has been absorbed goes away before any snapshot says so", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { -40, 0, 60 }, { 0, 0, 60 })
		play.stop(ana)
		engine:Run(1)
		local EventCodec = server:Require("Shared/Net/EventCodec")
		local lost, tick = play.colony(server, ana).Pieces[2].Id, serverWorld(server).Tick + 61
		local by = play.colony(server, beto).Pieces[1].Id
		check.equal(play.count(world(ana).OwnCells), 2)
		local news = EventCodec.encode(tick, { { Kind = "Absorb", Tick = tick, CellId = lost, By = by } })
		server:Find("Shared/Remotes/WorldEvent"):FireClient(ana.ServerPlayer, "Events", news)
		local added = 0
		world(ana).CellAdded:Connect(function()
			added += 1
		end)
		engine:Run(0.5)
		check.equal(play.count(world(ana).OwnCells), 1)
		check.equal(added, 0, "times that it has come back")
	end)

	test("when a part of a snapshot is lost, its cells stay on the screen", function()
		local engine, server, ana, beto, carla = start({
			Pellets = 0,
			Seed = 3,
			Changes = {
				{ "Net", "MaxPacketBytes = %d+", "MaxPacketBytes = 210" },
				{ "Modes", "MaxPieces = %d+", "MaxPieces = 8" }, -- more would not fit
			},
		}, { { Loss = 0.3 }, {}, {} })
		play.join(engine, ana, beto, carla)
		-- With so little room, only one of the others goes with the cells of Ana.
		for index, client in { ana, beto, carla } do
			local places = {}
			for piece = 1, 8 do
				places[piece] = { piece * 20 - 90, index * 40 - 80, 30 }
			end
			play.put(server, client, table.unpack(places))
		end
		for _, client in { ana, beto, carla } do
			play.stop(client)
		end
		engine:Run(2)
		local fewest = math.huge
		ana:OnFrame(function()
			fewest = math.min(fewest, play.count(world(ana).Cells))
		end)
		engine:Run(6)
		check.equal(fewest, 24, "cells on the screen in the worst moment")
	end)

	test("the frame rate changes nothing for the simulation", function()
		local engine, server, slow, fast = start({ Pellets = 0 }, { { Fps = 25 }, { Fps = 144 } })
		play.join(engine, slow, fast)
		for _, client in { slow, fast } do
			local _, own = next(world(client).OwnCells)
			play.point(client, math.deg(math.atan2(-own.Z, -own.X)))
		end
		engine:Run(4)
		for _, cell in serverWorld(server).Cells do
			check.near(math.sqrt(cell.VX ^ 2 + cell.VZ ^ 2), play.TOP_SPEED, 0.1, "speed")
		end
		for _, client in { slow, fast } do
			check.equal(world(client).Prediction.Corrections, 0, "corrections")
		end
	end)

	test("one press divides once, also when packets are lost or arrive late", function()
		for _, network in { { Ping = 0.05 }, { Ping = 0.3, Jitter = 0.1, Loss = 0.2 } } do
			local engine, server, ana = start({ Pellets = 0, Seed = 4 }, { network })
			play.join(engine, ana)
			play.put(server, ana, { 0, 0, 3000 })
			engine:Run(1)
			for wanted = 1, 3 do
				ana:Press(KeyCode.Space)
				engine:Run(1.2)
				check.equal(#play.colony(server, ana).Pieces, 2 ^ wanted, `cells after {wanted} presses`)
			end
			checkQuiet(engine)
		end
	end)

	test("a full server works and each player only receives what is around them", function()
		local clients = {}
		for index = 1, 30 do
			clients[index] = { Ping = 0.03 + index * 0.005, Jitter = 0.02, Loss = 0.01, Fps = 30 }
		end
		local engine, server = start({ Seed = 21, Hazards = true }, clients)
		play.join(engine, table.unpack(engine.Clients))
		for _, client in engine.Clients do
			play.hunt(client)
		end
		engine:Run(1)
		local function traffic(direction: string): number
			local bytes = 0
			for _, client in engine.Clients do
				bytes += client.Traffic[direction].Bytes
			end
			return bytes
		end
		local down, up = traffic("OnClientEvent"), traffic("OnServerEvent")
		engine:Run(4)
		check.that(#serverWorld(server).Cells >= 20, `{#serverWorld(server).Cells} cells`)
		local perSecond = 1 / 30 / 4 / 1024
		check.between((traffic("OnClientEvent") - down) * perSecond, 0.5, 6, "KB per second to each player")
		check.between((traffic("OnServerEvent") - up) * perSecond, 0.3, 1.2, "KB per second from each player")
		local seen = 0
		for _, client in engine.Clients do
			seen += play.count(world(client).Cells)
		end
		check.that(seen / 30 < 8, `each player knows about {seen / 30} cells`)
		checkQuiet(engine)
	end)
end
