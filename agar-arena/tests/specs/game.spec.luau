--[[
	The whole game from the player's side: the real server and client scripts, joined by a
	simulated network.
]]

local roblox = require("@lune/roblox")

local check = require("../harness/check")
local play = require("../harness/play")

local KeyCode = roblox.Enum.KeyCode
local Vector2 = roblox.Vector2
local checkQuiet, start, world, serverWorld = play.quiet, play.start, play.world, play.serverWorld

return function(test)
	local function said(machine: any, words: string): boolean
		for _, line in machine.Output do
			if string.find(line.Text, words, 1, true) then
				return true
			end
		end
		return false
	end

	-- What the Loader says when nothing has failed.
	local function allRunning(folder: any): string
		local count = #folder:GetChildren()
		return `{count}/{count} modules running`
	end

	-- Puts everybody in a row: on the same screen, but too far from each other to touch.
	local function lineUp(engine: any, server: any, mass: number, ...: any)
		for index, client in { ... } do
			play.put(server, client, { (index - 2) * 60, 0, mass })
			play.stop(client)
		end
		engine:Run(1)
	end

	test("server and clients start without errors or warnings, with everything on", function()
		local engine, server, ana, beto = start({ Wild = true, Hazards = true }, { {}, { Touch = true } })
		check.that(said(server, allRunning(server:Find("Server/Services"))), "the server did not start completely")
		for _, client in { ana, beto } do
			local controllers = client:Find("Client/Controllers")
			check.that(said(client, allRunning(controllers)), "a client did not start completely")
			check.equal(world(client).Joined, true)
		end
		play.join(engine, ana, beto)
		play.steerInCircles(ana, 40)
		beto:Touch(200, 300):Move(260, 260)
		engine:Run(20)
		checkQuiet(engine)
	end)

	test("the server creates nothing in the world", function()
		local engine, server, ana = start({ Wild = true, Hazards = true }, { {} })
		play.join(engine, ana)
		check.equal(#play.drawn(server.Game:GetService("Workspace")), 0)
	end)

	test("the player starts at the menu and appears when pressing play", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Ping = 0.1 } })
		local canvas = play.canvas(ana)
		check.equal(canvas.Menu.Visible, true, "menu")
		for _, name in { "Mass", "Shield", "Hints", "Ranking", "Minimap", "Actions", "Summary" } do
			check.equal(canvas[name].Visible, false, `{name} in the menu`)
		end
		check.equal(#serverWorld(server).Cells, 0)

		check.equal(canvas.Reward.Visible, true, "the welcome of somebody who comes for the first time")
		play.dismiss(engine, ana)
		ana:Click(canvas.Menu.Play)
		engine:Run(1)
		check.equal(#serverWorld(server).Cells, 1)
		check.that(play.own(ana), "the player has no cell")
		check.equal(canvas.Menu.Visible, false, "menu")
		for _, name in { "Mass", "Shield", "Hints", "Ranking", "Minimap" } do
			check.equal(canvas[name].Visible, true, `{name} while playing`)
		end
		check.equal(canvas.Mass.Content.Value.Text, "20")
		engine:Run(8)
		check.equal(canvas.Hints.Visible, false, "hint after a while")
		check.equal(canvas.Shield.Visible, false, "protection after a while")
		checkQuiet(engine)
	end)

	test("asking to appear many times gives a single life", function()
		local engine, server, ana = start({}, { {} })
		for _ = 1, 20 do
			world(ana):RequestSpawn()
		end
		engine:Run(1)
		check.equal(#serverWorld(server).Cells, 1)
		check.equal(world(ana).Life, 1)
		checkQuiet(engine)
	end)

	test("the cell follows the cursor at full speed and stops on it", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Ping = 0.08 } })
		play.join(engine, ana)
		local piece = play.colony(server, ana).Pieces[1]
		-- Towards the centre, so that the border is never reached.
		local degrees = math.deg(math.atan2(-piece.Z, -piece.X))
		play.point(ana, degrees)
		engine:Run(0.5) -- it takes a moment to get to its full speed
		local x, z = piece.X, piece.Z
		engine:Run(3)
		local distance = math.sqrt((piece.X - x) ^ 2 + (piece.Z - z) ^ 2)
		check.near(distance, play.TOP_SPEED * 3, 2, "distance in three seconds")
		check.near(math.deg(math.atan2(piece.VZ, piece.VX)), degrees, 2, "direction")

		ana.Mouse = ana.Camera.ViewportSize / 2
		engine:Run(2)
		check.that(math.sqrt(piece.VX ^ 2 + piece.VZ ^ 2) < 1, "the cell did not stop")
		local own = play.own(ana)
		check.near(own.X, piece.X, 0.1, "x on the client")
		check.near(own.Z, piece.Z, 0.1, "z on the client")
		checkQuiet(engine)
	end)

	test("the cell answers on the next frames, whatever the ping", function()
		local engine, _, ana = start({}, { { Ping = 0.4 } })
		play.join(engine, ana)
		local own = play.own(ana)
		check.near(own.VX, 0, 0.01)
		play.point(ana, if own.X > 0 then 180 else 0)
		engine:Run(0.1)
		check.that(math.abs(own.VX) > 10, `speed after a tenth of a second: {own.VX}`)
	end)

	test("nobody crosses the border, on the server or on screen", function()
		local engine, server, ana = start({}, { { Ping = 0.12 } })
		play.join(engine, ana)
		local CellMath = server:Require("Shared/Simulation/CellMath")
		local worst = -math.huge
		ana:OnFrame(function()
			for _, membrane in play.drawn(play.view(ana, "Player1"), "Membrane") do
				local x, z, scale = play.seen(ana, membrane)
				worst = math.max(worst, math.sqrt(x ^ 2 + z ^ 2) + membrane.Size.Y / 2 * scale - 600)
			end
		end)
		for degrees = 0, 270, 90 do
			play.point(ana, degrees)
			engine:Run(20)
		end
		-- The part is not resized for changes of less than two thousandths.
		check.that(worst < 0.1, `{worst} studs outside on screen`)
		local piece = play.colony(server, ana).Pieces[1]
		check.that(piece.Mass > 21, "the cell has not eaten anything")
		local reach = math.sqrt(piece.X ^ 2 + piece.Z ^ 2) + CellMath.radius(piece.Mass)
		check.that(reach <= 600 + 1e-6, "outside on the server")
		check.equal(world(ana).Prediction.Corrections, 0, "corrections")
		checkQuiet(engine)
	end)

	-- Cheating

	test("a cheating client gains nothing and breaks nothing", function()
		local engine, server, ana, cheater = start({ Pellets = 0 }, { {}, { Name = "Cheater" } })
		play.join(engine, ana, cheater)
		local InputCodec = cheater:Require("Shared/Net/InputCodec")
		local remotes = cheater:Find("Shared/Remotes")
		local colony = play.colony(server, cheater)
		local fastest = 0
		server:OnFrame(function()
			for _, piece in colony.Pieces do
				fastest = math.max(fastest, math.sqrt(piece.VX ^ 2 + piece.VZ ^ 2))
			end
		end)
		cheater:OnFrame(function()
			local tick = serverWorld(server).Tick
			for ahead = 0, 9 do
				local packet = InputCodec.encode(tick + ahead * 5, 8, function()
					return { X = 1e9, Z = 1e9, Actions = 255 }
				end)
				remotes.PlayerInput:FireServer(packet)
			end
			local noise = buffer.create(math.floor(engine:Random() * 900))
			for offset = 0, buffer.len(noise) - 1 do
				buffer.writeu8(noise, offset, math.floor(engine:Random() * 256))
			end
			remotes.PlayerInput:FireServer(noise)
			remotes.PlayerInput:FireServer("speed", 1000)
			remotes.PlayerInput:FireServer()
			remotes.RequestSpawn:FireServer({ X = 0, Z = 0, Mass = 1e9 })
			remotes.ClientReady:FireServer("again")
			remotes.SaveChoice:FireServer("Skin", "Royal")
			remotes.SaveChoice:FireServer("Experience", 1e9)
			remotes.SaveChoice:FireServer({ "Paint" }, { "Gold" })
			remotes.SaveChoice:FireServer("Effects", 0 / 0)
			remotes.SaveChoice:FireServer()
			remotes.ChooseMode:FireServer(0 / 0)
			remotes.ChooseMode:FireServer(#server:Require("Shared/Config").Modes + 1)
			remotes.ChooseMode:FireServer({ 2 })
			remotes.ChooseMode:FireServer()
			remotes.Trade:FireServer("BuyItem", "Royal")
			remotes.Trade:FireServer({}, {}, {})
			remotes.DevCommand:FireServer(math.huge)
			remotes.DevCommand:FireServer("Fly")
		end)
		engine:Run(5)
		check.that(fastest <= play.TOP_SPEED + 1e-6, `the cheater reached {fastest} studs per second`)
		check.equal(play.colony(server, cheater), colony, "another life")
		check.equal(#colony.Pieces, 1, "cells")
		check.equal(colony.Pieces[1].Mass, 20, "mass")
		check.equal(play.contender(server, cheater).Outfit.Skin, 1, "skin")
		check.equal(play.contender(server, cheater).Arena, 1, "arena")
		check.equal(#serverWorld(server).Cells, 2)
		checkQuiet(engine)
	end)

	test("a flood of input packets is cut short", function()
		local engine, server, ana = start({}, { {} })
		play.join(engine, ana)
		local InputCodec = ana:Require("Shared/Net/InputCodec")
		local tick = serverWorld(server).Tick + 20
		local used
		server:OnFrame(function()
			if serverWorld(server).Tick == tick then
				used = play.colony(server, ana).Intent.X
			end
		end)
		-- The real client stops sending, so that only these packets arrive.
		ana.Stall = 5
		engine:Run(0.02)
		for index = 1, 200 do
			ana:Find("Shared/Remotes/PlayerInput"):FireServer(InputCodec.encode(tick, 1, function()
				return { X = index, Z = 0, Actions = 0 }
			end))
		end
		engine:Run(1)
		check.between(used, 10, 60, "the last packet that was read, of 200")
	end)

	-- Company

	test("a player who leaves disappears for the others", function()
		local engine, server, ana, beto, carla = start({ Pellets = 0 }, { {}, {}, {} })
		play.join(engine, ana, beto, carla)
		lineUp(engine, server, 100, ana, beto, carla)
		check.equal(play.count(world(ana).Cells), 3)
		check.that(play.view(ana, "Player2"), "the others are not drawn")
		engine:Leave(beto)
		-- Something they sent that is handled when they are already gone.
		server:Find("Shared/Remotes/ClientReady").OnServerEvent:Fire(beto.ServerPlayer)
		engine:Run(1)
		local sessions = server:Require("Server/Services/PlayerService").Sessions
		check.equal(sessions[beto.ServerPlayer], nil, "session of a player who left")
		check.equal(#serverWorld(server).Cells, 2)
		check.equal(play.count(world(ana).Cells), 2)
		check.equal(play.view(ana, "Player2"), nil)

		local dani = engine:Join({ Name = "Dani" })
		play.join(engine, dani)
		play.put(server, dani, { 0, 60, 100 })
		engine:Run(1)
		check.equal(play.count(world(ana).Cells), 3)
		check.that(play.view(ana, "Dani"), "Dani is not drawn")
		checkQuiet(engine)
	end)

	test("someone who arrives late sees how the others play before joining them", function()
		local engine, server, ana, beto = start({}, { {}, {} })
		play.join(engine, ana, beto)
		lineUp(engine, server, 100, ana, beto)
		play.put(server, ana, { -60, 0, 300 })
		local carla = engine:Join({ Name = "Carla", Ping = 0.3 })
		engine:Run(3)
		check.equal(play.count(world(carla).Cells), 2)
		check.equal(play.count(world(carla).OwnCells), 0)
		check.equal(play.canvas(carla).Menu.Watching.Text, "Watching Player1")
		local eye = carla.Camera.CFrame.Position
		check.near(eye.X, -60, 8, "the camera is not over the best one")
		checkQuiet(engine)
	end)

	test("players get different colours, the same on every screen", function()
		local engine, server, ana, beto, carla = start({ Pellets = 0 }, { {}, {}, {} })
		play.join(engine, ana, beto, carla)
		lineUp(engine, server, 100, ana, beto, carla)
		local seen = {}
		for _, client in { ana, beto, carla } do
			local color = play.view(ana, client.Player.Name):FindFirstChild("Body").Color
			check.equal(seen[color:ToHex()], nil, "repeated colour")
			seen[color:ToHex()] = true
			for _, other in { beto, carla } do
				check.equal(play.view(other, client.Player.Name):FindFirstChild("Body").Color, color)
			end
		end
	end)

	-- Touch screens

	test("on a touch screen the cell follows the joystick", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Touch = true, Screen = Vector2.new(844, 390) } })
		play.join(engine, ana)
		local piece = play.colony(server, ana).Pieces[1]
		local button = ana:Touch(400, 200, true)
		button:Move(600, 200)
		engine:Run(0.5)
		check.near(piece.VX, 0, 0.01, "a touch on a button moves the cell")

		local speed = play.TOP_SPEED * (if piece.X > 0 then -1 else 1) -- towards the centre
		local side = math.sign(speed)
		local finger = ana:Touch(200, 300)
		finger:Move(200 + 100 * side, 300)
		engine:Run(1)
		check.near(piece.VX, speed, 0.5, "speed with the finger away")
		local joystick = ana.Player.PlayerGui.Joystick
		check.equal(joystick.Enabled, true, "joystick visible")
		check.near(joystick.Knob.Position.X.Offset, 200 + 100 * side, 0.01, "knob x")
		check.near(joystick.Knob.Position.Y.Offset, 300 + 58, 0.01, "knob y, under the top bar")

		local second = ana:Touch(600, 300)
		second:Move(600, 100)
		engine:Run(0.5)
		check.near(piece.VZ, 0, 0.5, "a second finger changes the direction")
		second:Lift()
		engine:Run(0.5)
		check.near(piece.VX, speed, 0.5, "speed after lifting the second finger")

		finger:Lift()
		engine:Run(1)
		check.near(piece.VX, 0, 0.5, "speed after lifting the finger")
		check.equal(joystick.Enabled, false, "joystick visible")
		checkQuiet(engine)
	end)

	test("half of the joystick is half of the speed, also with several cells", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Touch = true } })
		play.join(engine, ana)
		play.put(server, ana, { 0, 0, 20 })
		engine:Run(1)
		local piece = play.colony(server, ana).Pieces[1]
		local radius = 110 -- the largest one, on a screen of 1080 pixels
		local finger = ana:Touch(300, 500)
		finger:Move(300 + radius * 0.57, 500) -- half of what is left after the dead zone
		engine:Run(1)
		check.near(piece.VX, play.TOP_SPEED / 2, 3)
		finger:Lift()
		engine:Run(1)

		play.put(server, ana, { 0, 0, 100 }, { 40, 30, 100 }, { -40, 30, 100 })
		engine:Run(1)
		finger = ana:Touch(300, 500)
		finger:Move(300, 500 - radius * 2)
		engine:Run(1)
		for _, one in play.colony(server, ana).Pieces do
			check.that(one.VZ < -20, `one of the cells goes at {one.VZ}`)
		end
		checkQuiet(engine)
	end)

	test("a tablet can change between touch and mouse at any moment", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Touch = true } })
		play.join(engine, ana)
		local piece = play.colony(server, ana).Pieces[1]
		local toCenter = if piece.X > 0 then -1 else 1
		check.equal(play.canvas(ana).Actions.Visible, true, "buttons with touch")
		ana:Touch(200, 300):Move(200, 200)
		engine:Run(0.5)
		check.that(piece.VZ < -30, "the joystick does not work")
		ana:SetTouch(false)
		play.point(ana, if toCenter > 0 then 0 else 180)
		engine:Run(1)
		check.near(piece.VX, play.TOP_SPEED * toCenter, 1, "speed with the mouse")
		check.equal(play.canvas(ana).Actions.Visible, false, "buttons with a mouse")
		checkQuiet(engine)
	end)

	-- Development

	test("development keys work in Studio and do not exist in live servers", function()
		local engine, server, ana = start({ Pellets = 0 }, { {} })
		play.join(engine, ana)
		local camera = ana:Require("Client/Controllers/CameraController")
		local altitude = camera.Altitude
		for _ = 1, 6 do
			ana:Press(KeyCode.L)
			engine:Run(0.2)
		end
		engine:Run(3)
		local mass = play.mass(server, ana)
		check.between(mass, 20 * 1.5 ^ 6 - 3, 20 * 1.5 ^ 6, "mass, a little of it already lost")
		check.near(play.own(ana).Mass, mass, 0.1, "mass on the client")
		check.near(tonumber(play.canvas(ana).Mass.Content.Value.Text), mass, 0.6, "mass on screen")
		check.that(camera.Altitude > altitude * 1.3, "the camera did not zoom out")
		for _ = 1, 100 do
			ana:Press(KeyCode.K)
			ana:Press(KeyCode.L)
			ana:Press(KeyCode.L)
		end
		engine:Run(0.5)
		check.that(play.mass(server, ana) < 20 * 1.5 ^ 11, `a flood gave a mass of {play.mass(server, ana)}`)
		engine:Run(1)
		ana:Press(KeyCode.R)
		engine:Run(1)
		check.equal(#serverWorld(server).Cells, 1)
		check.equal(play.mass(server, ana), 20, "mass after appearing again")
		check.near(play.own(ana).X, play.colony(server, ana).Pieces[1].X, 0.1)
		ana:Press(KeyCode.X)
		engine:Run(1)
		local Profiles = ana:Require("Client/Controllers/ProfileController")
		check.that(Profiles.Profile.Experience >= 500, "experience")
		local sparks = Profiles.Profile.Sparks
		ana:Press(KeyCode.G)
		ana:Press(KeyCode.P)
		engine:Run(1)
		check.equal(Profiles.Profile.Sparks, sparks + 5000, "sparks")
		check.equal(Profiles.Profile.Stock.Ticket, 10, "tickets")
		check.equal(ana:Require("Shared/Economy/Pass").tier(Profiles.Profile.Month.Points), 1, "tier of the pass")
		play.world(ana):RequestArena(play.modeOf(ana, "Teams"))
		engine:Run(2)
		local rounds = ana:Require("Client/Controllers/RoundController")
		check.equal(rounds.Round.State, "Playing")
		ana:Press(KeyCode.N)
		engine:Run(0.5)
		check.equal(rounds.Round.State, "Over", "the round goes on")
		checkQuiet(engine)

		local live, liveServer, beto = start({ Studio = false, Pellets = 0 }, { {} })
		play.join(live, beto)
		beto:Press(KeyCode.L)
		beto:Find("Shared/Remotes/DevCommand"):FireServer("Grow")
		live:Run(1)
		check.equal(liveServer:Find("Shared/Remotes"):FindFirstChild("DevCommand"), nil)
		check.equal(play.mass(liveServer, beto), 20)
		checkQuiet(live)
	end)

	test("F3 shows the figures of the game", function()
		local engine, _, ana = start({}, { {} })
		play.join(engine, ana)
		local gui = ana.Player.PlayerGui.Debug
		check.equal(gui.Enabled, false)
		ana:Press(KeyCode.F3)
		engine:Run(0.5)
		check.equal(gui.Enabled, true)
		local text = gui.TextLabel.Text
		for _, words in { "AGAR ARENA", "60 fps", "60 ms ping", "corrections 0" } do
			check.that(string.find(text, words, 1, true), `"{words}" is not in: {text}`)
		end
		ana:Press(KeyCode.F3)
		check.equal(gui.Enabled, false)
		checkQuiet(engine)
	end)
end
