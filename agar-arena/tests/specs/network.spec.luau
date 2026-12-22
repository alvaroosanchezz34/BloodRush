--[[
	How the whole game behaves over good, bad and interrupted connections. The specs that
	look for exact results run without food, because eating changes the size and the speed.
]]

local Engine = require("../harness/Engine")
local check = require("../harness/check")
local play = require("../harness/play")

local checkQuiet, start, world, serverWorld = play.quiet, play.start, play.world, play.serverWorld

return function(test)
	test("on a good connection the prediction is never wrong", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Ping = 0.05, Jitter = 0.01 } })
		local history = play.recordServer(server)
		play.join(engine, ana)
		local result = play.measure(ana, history, 42)
		play.steerInCircles(ana, 120)
		engine:Run(20)
		local _, worst = result.Error()
		check.that(worst < 0.01, `the prediction was {worst} studs away`)
		check.equal(world(ana).Prediction.Corrections, 0, "corrections")
		check.equal(world(ana).Prediction.Restarts, 0, "restarts")
		check.that(result.WorstOwnSpeed < 1.03, `the cell moved at {result.WorstOwnSpeed} times its speed`)
		checkQuiet(engine)
	end)

	for _, network in
		{
			{ Name = "wifi", Ping = 0.09, Jitter = 0.03, Loss = 0.01, Average = 0.01, Other = 1.03 },
			{ Name = "bad mobile", Ping = 0.2, Jitter = 0.06, Loss = 0.05, Average = 0.03, Other = 1.1 },
			{ Name = "awful", Ping = 0.35, Jitter = 0.12, Loss = 0.15, Average = 0.1, Other = 2.5 },
		}
	do
		test(`the game stays smooth and fair with a {network.Name} connection`, function()
			local settings = { Ping = network.Ping, Jitter = network.Jitter, Loss = network.Loss }
			local engine, server, ana, beto = start({ Seed = 9 }, { settings, settings })
			local history = play.recordServer(server)
			play.join(engine, ana, beto)
			play.steerInCircles(ana, 100)
			play.steerInCircles(beto, -70)
			engine:Run(3) -- the first guess of the delay can need one correction
			local result = play.measure(ana, history, 42)
			engine:Run(30)
			local average = result.Error()
			check.that(average < network.Average, `the prediction is {average} studs away on average`)
			check.that(result.WorstOwnSpeed < 1.05, `the own cell moved at {result.WorstOwnSpeed} times its speed`)
			check.that(
				result.WorstOtherSpeed < network.Other,
				`the other cell moved at {result.WorstOtherSpeed} times its speed`
			)
			check.that(world(ana).Prediction.Restarts <= 1, `{world(ana).Prediction.Restarts} restarts`)
			checkQuiet(engine)
		end)
	end

	test("other players are seen where they were a moment ago", function()
		local engine, server, ana, beto = start({}, { { Ping = 0.08, Jitter = 0.02 }, { Ping = 0.08 } })
		local history = play.recordServer(server)
		play.join(engine, ana, beto)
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
		local result = play.measure(ana, history, 42)
		engine:Run(5)
		local _, worst = result.Error()
		check.that(worst < 0.01, `still {worst} studs away`)
		check.that(result.WorstOwnSpeed < 1.1, "the cell still jumps")
		checkQuiet(engine)
	end)

	test("a server that freezes for a second recovers too", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { { Ping = 0.1, Jitter = 0.02 }, {} })
		local history = play.recordServer(server)
		play.join(engine, ana, beto)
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
		local result = play.measure(ana, history, 42)
		engine:Run(5)
		local _, worst = result.Error()
		check.that(worst < 0.01, `still {worst} studs away`)
		check.that(result.WorstOtherSpeed < 1.1, "other cells still jump")
		check.that(longest <= 8, `{longest} ticks were simulated in one frame`)
		checkQuiet(engine)
	end)

	test("a snapshot that arrives after a newer one is ignored", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.steerInCircles(ana, 60)
		play.steerInCircles(beto, 60)
		local SnapshotCodec = server:Require("Shared/Net/SnapshotCodec")
		local state = serverWorld(server)
		local old = SnapshotCodec.encode(state.Tick, 2, state.Cells[1], state.Cells)
		engine:Run(2)
		local result = play.measure(ana, {}, 42)
		for _ = 1, 10 do
			server:Find("Shared/Remotes/Snapshot"):FireClient(ana.ServerPlayer, old)
			engine:Run(0.1)
		end
		check.equal(world(ana).Prediction.Restarts, 0, "restarts")
		check.equal(world(ana).Prediction.Corrections, 0, "corrections")
		check.that(result.WorstOtherSpeed < 1.05, "the other cell jumped back")
		checkQuiet(engine)
	end)

	test("the frame rate changes nothing for the simulation", function()
		local engine, server, slow, fast = start({ Pellets = 0 }, { { Fps = 25 }, { Fps = 144 } })
		play.join(engine, slow, fast)
		for _, client in { slow, fast } do
			local own = world(client).Own
			play.point(client, math.deg(math.atan2(-own.Z, -own.X)))
		end
		engine:Run(4)
		for _, cell in serverWorld(server).Cells do
			check.near(math.sqrt(cell.VX ^ 2 + cell.VZ ^ 2), 42, 0.1, "speed")
		end
		for _, client in { slow, fast } do
			check.equal(world(client).Prediction.Corrections, 0, "corrections")
		end
	end)

	test("a full server works and stays within the packet limit", function()
		local clients = {}
		for index = 1, 30 do
			clients[index] = { Ping = 0.03 + index * 0.005, Jitter = 0.02, Loss = 0.01, Fps = 30 }
		end
		local engine = Engine.new({ Seed = 21 })
		local server = engine:StartServer()
		for _, settings in clients do
			engine:Join(settings)
		end
		engine:Run(1)
		play.join(engine, table.unpack(engine.Clients))
		for _, client in engine.Clients do
			play.hunt(client)
		end
		engine:Run(1)
		local ana = engine.Clients[1]
		local down = ana.Traffic.OnClientEvent
		local before = down.Bytes
		engine:Run(4)
		check.equal(#serverWorld(server).Cells, 30)
		local rate = (down.Bytes - before) / 4 / 1024
		check.between(rate, 3, 5.5, "KB per second for one player")
		local parts = 0
		for _, instance in ana.Game:GetService("Workspace").Cells:GetDescendants() do
			parts += if instance:IsA("BasePart") then 1 else 0
		end
		check.equal(parts, 30 * 11, "parts used by 30 cells")
		checkQuiet(engine)
	end)
end
