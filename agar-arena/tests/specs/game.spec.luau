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
	test("server and clients start without errors or warnings", function()
		local engine, server, ana, beto = start({}, { {}, {} })
		checkQuiet(engine)
		check.that(string.find(server.Output[2].Text, "5/5 modules running", 1, true), server.Output[2].Text)
		for _, client in { ana, beto } do
			check.that(string.find(client.Output[1].Text, "9/9 modules running", 1, true), client.Output[1].Text)
			check.equal(world(client).Joined, true)
		end
	end)

	test("the server creates nothing in the world", function()
		local engine, server, ana = start({}, { {} })
		play.join(engine, ana)
		local parts = 0
		for _, instance in server.Game:GetService("Workspace"):GetDescendants() do
			parts += if instance:IsA("BasePart") then 1 else 0
		end
		check.equal(parts, 0)
	end)

	test("the player starts at the menu and appears when pressing play", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Ping = 0.1 } })
		local hud = ana.Player.PlayerGui.Hud.Canvas
		check.equal(hud.Menu.Visible, true, "menu")
		check.equal(hud.Mass.Visible, false, "mass")
		check.equal(#serverWorld(server).Cells, 0)

		ana:Click(hud.Menu.Play)
		engine:Run(1)
		check.equal(#serverWorld(server).Cells, 1)
		check.that(world(ana).Own, "the player has no cell")
		check.equal(hud.Menu.Visible, false, "menu")
		check.equal(hud.Mass.Visible, true, "mass")
		check.equal(hud.Mass.Value.Text, "20")
		check.equal(hud.Hint.Visible, true, "hint")
		engine:Run(7)
		check.equal(hud.Hint.Visible, false, "hint after a while")
		checkQuiet(engine)
	end)

	test("the interface follows the player's language and input device", function()
		local engine, _, ana, beto = start({}, { { Locale = "es-mx" }, { Locale = "fr-fr", Touch = true } })
		check.equal(ana.Player.PlayerGui.Hud.Canvas.Menu.Play.TextLabel.Text, "JUGAR")
		check.equal(beto.Player.PlayerGui.Hud.Canvas.Menu.Play.TextLabel.Text, "PLAY")
		play.join(engine, ana, beto)
		check.equal(ana.Player.PlayerGui.Hud.Canvas.Hint.Text, "Mueve el ratón y come las luces para crecer")
		check.equal(beto.Player.PlayerGui.Hud.Canvas.Hint.Text, "Drag your finger and eat the lights to grow")
	end)

	test("asking to appear many times gives a single cell", function()
		local engine, server, ana = start({}, { {} })
		for _ = 1, 20 do
			world(ana):RequestSpawn()
		end
		engine:Run(1)
		check.equal(#serverWorld(server).Cells, 1)
		checkQuiet(engine)
	end)

	test("the cell follows the cursor at full speed and stops on it", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Ping = 0.08 } })
		play.join(engine, ana)
		local cell = serverWorld(server).Cells[1]
		local x, z = cell.X, cell.Z
		-- Towards the centre, so that the border is never reached.
		local degrees = math.deg(math.atan2(-z, -x))
		play.point(ana, degrees)
		engine:Run(3)
		local distance = math.sqrt((cell.X - x) ^ 2 + (cell.Z - z) ^ 2)
		check.near(distance, 42 * 3, 12, "distance in three seconds")
		check.near(math.deg(math.atan2(cell.VZ, cell.VX)), degrees, 2, "direction")

		ana.Mouse = ana.Camera.ViewportSize / 2
		engine:Run(2)
		check.that(math.sqrt(cell.VX ^ 2 + cell.VZ ^ 2) < 1, "the cell did not stop")
		local own = world(ana).Own
		check.near(own.X, cell.X, 0.1, "x on the client")
		check.near(own.Z, cell.Z, 0.1, "z on the client")
		checkQuiet(engine)
	end)

	test("the cell answers on the next frames, whatever the ping", function()
		local engine, _, ana = start({}, { { Ping = 0.4 } })
		play.join(engine, ana)
		local own = world(ana).Own
		check.near(own.VX, 0, 0.01)
		play.point(ana, if own.X > 0 then 180 else 0)
		engine:Run(0.1)
		check.that(math.abs(own.VX) > 10, `speed after a tenth of a second: {own.VX}`)
	end)

	test("nobody crosses the border, on the server or on screen", function()
		local engine, server, ana = start({}, { { Ping = 0.12 } })
		play.join(engine, ana)
		local CellMath = server:Require("Shared/Simulation/CellMath")
		local own = world(ana).Own
		local membrane =
			ana.Game:GetService("Workspace").Cells:FindFirstChild("Cell Player1"):FindFirstChild("Membrane")
		local worst = -math.huge
		ana:OnFrame(function()
			worst = math.max(worst, math.sqrt(own.X ^ 2 + own.Z ^ 2) + membrane.Size.Y / 2 - 600)
		end)
		for degrees = 0, 270, 90 do
			play.point(ana, degrees)
			engine:Run(20)
		end
		check.that(worst < 0.05, `{worst} studs outside on screen`)
		local cell = serverWorld(server).Cells[1]
		check.that(cell.Mass > 21, "the cell has not eaten anything")
		local reach = math.sqrt(cell.X ^ 2 + cell.Z ^ 2) + CellMath.radius(cell.Mass)
		check.that(reach <= 600 + 1e-6, "outside on the server")
		check.equal(world(ana).Prediction.Corrections, 0, "corrections")
		checkQuiet(engine)
	end)

	test("a cheating client gains nothing and breaks nothing", function()
		local engine, server, ana, cheater = start({ Pellets = 0 }, { {}, { Name = "Cheater" } })
		play.join(engine, ana, cheater)
		local InputCodec = cheater:Require("Shared/Net/InputCodec")
		local remotes = cheater:Find("Shared/Remotes")
		local cell
		for _, candidate in serverWorld(server).Cells do
			if candidate.OwnerId == cheater.Player.UserId then
				cell = candidate
			end
		end
		local fastest = 0
		server:OnFrame(function()
			fastest = math.max(fastest, math.sqrt(cell.VX ^ 2 + cell.VZ ^ 2))
		end)
		cheater:OnFrame(function()
			local tick = serverWorld(server).Tick
			for ahead = 0, 9 do
				local packet = InputCodec.encode(tick + ahead * 5, 8, function()
					return 1, 1
				end)
				remotes.PlayerInput:FireServer(packet)
			end
			remotes.PlayerInput:FireServer(buffer.create(engine:Random() * 900 // 1))
			remotes.PlayerInput:FireServer("speed", 1000)
			remotes.PlayerInput:FireServer()
			remotes.RequestSpawn:FireServer({ X = 0, Z = 0, Mass = 1e9 })
			remotes.ClientReady:FireServer("again")
			remotes.DevCommand:FireServer(math.huge)
			remotes.DevCommand:FireServer("Fly")
		end)
		engine:Run(5)
		check.that(fastest <= 42 + 1e-6, `the cheater reached {fastest} studs per second`)
		check.equal(cell.Mass, 20, "mass")
		check.equal(#serverWorld(server).Cells, 2, "cells")
		checkQuiet(engine)
	end)

	test("a flood of input packets is cut short", function()
		local engine, server, ana = start({}, { {} })
		play.join(engine, ana)
		local InputCodec = ana:Require("Shared/Net/InputCodec")
		local cell = serverWorld(server).Cells[1]
		local tick = serverWorld(server).Tick + 20
		local used = 0
		server:OnFrame(function()
			if serverWorld(server).Tick == tick then
				used = cell.InputX
			end
		end)
		-- The real client stops sending, so that only these packets arrive.
		ana.Stall = 5
		engine:Run(0.02)
		for index = 1, 200 do
			ana:Find("Shared/Remotes/PlayerInput"):FireServer(InputCodec.encode(tick, 1, function()
				return index / 200, 0
			end))
		end
		engine:Run(1)
		check.between(used, 0.05, 0.3, "input accepted last")
	end)

	test("a player who leaves disappears for the others", function()
		local engine, server, ana, beto, carla = start({}, { {}, {}, {} })
		play.join(engine, ana, beto, carla)
		local function drawn(): number
			return #ana.Game:GetService("Workspace").Cells:GetChildren()
		end
		check.equal(drawn(), 3)
		engine:Leave(beto)
		-- Something they sent that is handled when they are already gone.
		server:Find("Shared/Remotes/ClientReady").OnServerEvent:Fire(beto.ServerPlayer)
		engine:Run(1)
		local sessions = server:Require("Server/Services/PlayerService").Sessions
		check.equal(sessions[beto.ServerPlayer], nil, "session of a player who left")
		check.equal(#serverWorld(server).Cells, 2)
		check.equal(drawn(), 2)
		engine:Join({ Name = "Dani" })
		engine:Run(1)
		play.join(engine, engine.Clients[4])
		check.equal(drawn(), 3)
		check.equal(ana.Game:GetService("Workspace").Cells:FindFirstChild("Cell Player2"), nil)
		check.that(ana.Game:GetService("Workspace").Cells:FindFirstChild("Cell Dani"), "Dani is not drawn")
		checkQuiet(engine)
	end)

	test("someone who arrives late sees everyone", function()
		local engine, _, ana, beto = start({}, { {}, {} })
		play.join(engine, ana, beto)
		local carla = engine:Join({ Name = "Carla", Ping = 0.3 })
		engine:Run(2)
		local count = 0
		for _, cell in world(carla).Cells do
			count += 1
			check.equal(cell.IsOwn, false)
		end
		check.equal(count, 2)
		check.equal(world(carla).Own, nil)
	end)

	test("players get different colours, the same on every screen", function()
		local engine, _, ana, beto, carla = start({}, { {}, {}, {} })
		play.join(engine, ana, beto, carla)
		local seen = {}
		for id, cell in world(ana).Cells do
			local color = tostring(cell.Color)
			check.equal(seen[color], nil, "repeated colour")
			seen[color] = true
			check.equal(tostring(world(beto).Cells[id].Color), color)
			check.equal(tostring(world(carla).Cells[id].Color), color)
		end
	end)

	test("on a touch screen the cell follows the joystick", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Touch = true, Screen = Vector2.new(844, 390) } })
		play.join(engine, ana)
		local cell = serverWorld(server).Cells[1]
		local button = ana:Touch(400, 200, true)
		button:Move(600, 200)
		engine:Run(0.5)
		check.near(cell.VX, 0, 0.01, "a touch on a button moves the cell")

		local toCenter = if cell.X > 0 then -1 else 1
		local finger = ana:Touch(200, 300)
		finger:Move(200 + 100 * toCenter, 300)
		engine:Run(1)
		check.near(cell.VX, 42 * toCenter, 0.5, "speed with the finger away")
		local joystick = ana.Player.PlayerGui.Joystick
		check.equal(joystick.Enabled, true, "joystick visible")
		check.near(joystick.Knob.Position.X.Offset, 200 + 100 * toCenter, 0.01, "knob x")
		check.near(joystick.Knob.Position.Y.Offset, 300 + 58, 0.01, "knob y, under the top bar")

		local second = ana:Touch(600, 300)
		second:Move(600, 100)
		engine:Run(0.5)
		check.near(cell.VZ, 0, 0.5, "a second finger changes the direction")
		second:Lift()
		engine:Run(0.5)
		check.near(cell.VX, 42 * toCenter, 0.5, "speed after lifting the second finger")

		finger:Lift()
		engine:Run(1)
		check.near(cell.VX, 0, 0.5, "speed after lifting the finger")
		check.equal(ana.Player.PlayerGui.Joystick.Enabled, false, "joystick visible")
		checkQuiet(engine)
	end)

	test("a tablet can change between touch and mouse at any moment", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Touch = true } })
		play.join(engine, ana)
		local cell = serverWorld(server).Cells[1]
		local toCenter = if cell.X > 0 then -1 else 1
		local finger = ana:Touch(200, 300)
		finger:Move(200, 200)
		engine:Run(0.5)
		check.that(cell.VZ < -30, "the joystick does not work")
		ana:SetTouch(false)
		play.point(ana, if toCenter > 0 then 0 else 180)
		engine:Run(1)
		check.near(cell.VX, 42 * toCenter, 1, "speed with the mouse")
	end)

	test("development keys work in Studio and do not exist in live servers", function()
		local engine, server, ana = start({ Pellets = 0 }, { {} })
		play.join(engine, ana)
		local altitude = ana:Require("Client/Controllers/CameraController").Altitude
		for _ = 1, 6 do
			ana:Press(KeyCode.L)
			engine:Run(0.2)
		end
		engine:Run(3)
		local cell = serverWorld(server).Cells[1]
		check.between(cell.Mass, 20 * 1.5 ^ 6 - 3, 20 * 1.5 ^ 6, "mass, a little of it already lost")
		check.near(world(ana).Prediction.Mass, cell.Mass, 0.1, "mass on the client")
		check.near(tonumber(ana.Player.PlayerGui.Hud.Canvas.Mass.Value.Text), cell.Mass, 0.6, "mass on screen")
		check.that(
			ana:Require("Client/Controllers/CameraController").Altitude > altitude * 1.3,
			"the camera did not zoom out"
		)
		for _ = 1, 100 do
			ana:Press(KeyCode.K)
			ana:Press(KeyCode.L)
			ana:Press(KeyCode.L)
		end
		engine:Run(0.5)
		check.that(cell.Mass < 20 * 1.5 ^ 11, `a flood of commands gave a mass of {cell.Mass}`)
		ana:Press(KeyCode.R)
		engine:Run(2)
		check.equal(#serverWorld(server).Cells, 1)
		check.equal(serverWorld(server).Cells[1].Mass, 20, "mass after appearing again")
		checkQuiet(engine)

		local live, liveServer, beto = start({ Studio = false, Pellets = 0 }, { {} })
		play.join(live, beto)
		beto:Press(KeyCode.L)
		beto:Find("Shared/Remotes/DevCommand"):FireServer("Grow")
		live:Run(1)
		check.equal(liveServer:Find("Shared/Remotes"):FindFirstChild("DevCommand"), nil)
		check.equal(serverWorld(liveServer).Cells[1].Mass, 20)
		checkQuiet(live)
	end)

	test("each disc is drawn exactly where the simulation says", function()
		local engine, _, ana, beto, carla = start({ Pellets = 0 }, { {}, {}, {} })
		play.join(engine, ana, beto, carla)
		for _ = 1, 9 do
			beto:Press(KeyCode.L)
			engine:Run(0.2)
		end
		play.steerInCircles(ana, 80)
		engine:Run(5)

		local camera = ana.Camera
		local eye = camera.CFrame.Position
		local floor = 50
		local count = 0
		for _, cell in world(ana).Cells do
			local container = ana.Game:GetService("Workspace").Cells:FindFirstChild(`Cell {cell.Name}`)
			for _, part in container:GetChildren() do
				if part.Name == "Membrane" then
					count += 1
					-- Projects the disc from the camera onto the floor.
					local place, size = part.CFrame.Position, part.Size
					local scale = (eye.Y - floor) / (eye.Y - place.Y - size.X / 2)
					check.near(eye.X + (place.X - eye.X) * scale, cell.X, 0.02, "x")
					check.near(eye.Z + (place.Z - eye.Z) * scale, cell.Z, 0.02, "z")
					check.near(size.Y / 2 * scale, cell.Radius, cell.Radius * 0.004, "radius")
					local tag = part:FindFirstChild("NameTag")
					if tag then
						check.equal(tag.TextLabel.Text, cell.Name)
						check.between(-tag.StudsOffset.Y / (size.Y / 2), 1.1, 1.2, "distance to the name")
					end
				end
			end
		end
		check.equal(count, 9, "membrane discs")
		checkQuiet(engine)
	end)

	test("names are readable on every screen", function()
		local engine, _, phone, desktop, big = start({}, {
			{ Screen = Vector2.new(844, 390), Touch = true },
			{ Screen = Vector2.new(1920, 1080) },
			{ Screen = Vector2.new(3840, 2160) },
		})
		play.join(engine, phone, desktop, big)
		for client, expected in { [phone] = 12, [desktop] = 19, [big] = 28 } do
			local tags = 0
			for _, instance in client.Game:GetService("Workspace").Cells:GetDescendants() do
				if instance.ClassName == "BillboardGui" then
					tags += 1
					check.equal(instance.TextLabel.TextSize, expected, "text size")
					check.that(instance.Size.Y.Offset > expected, "the name is cut")
				end
			end
			check.equal(tags, 3)
		end
	end)

	test("bigger cells are drawn over smaller ones and nothing shares a height", function()
		local engine, _, ana, beto, carla = start({}, { {}, {}, {} })
		play.join(engine, ana, beto, carla)
		beto:Press(KeyCode.L)
		carla:Press(KeyCode.L)
		engine:Run(0.3)
		carla:Press(KeyCode.L)
		engine:Run(3)
		local folder = ana.Game:GetService("Workspace").Cells
		local previousTop = 0
		for _, name in { "Player1", "Player2", "Player3" } do
			local lowest, highest = math.huge, 0
			local heights = {}
			for _, part in folder:FindFirstChild(`Cell {name}`):GetChildren() do
				if part.Name ~= "Halo" then
					local height = part.CFrame.Position.Y
					local other = heights[string.format("%.3f", height)]
					check.that(other == nil or other == part.Name, `{part.Name} and {other} share a height`)
					heights[string.format("%.3f", height)] = part.Name
					lowest, highest = math.min(lowest, height), math.max(highest, height)
				end
			end
			check.that(lowest > previousTop, `{name} is not above the smaller cells`)
			previousTop = highest
		end
	end)

	test("cells of the same size keep their drawing order", function()
		local engine, _, ana = start({ Pellets = 0 }, { {}, {}, {}, {}, {}, {}, {}, {} })
		play.join(engine, table.unpack(engine.Clients))
		local folder = ana.Game:GetService("Workspace").Cells
		local heights, frames, swaps = {}, 0, 0
		ana:OnFrame(function()
			frames += 1
			for _, container in folder:GetChildren() do
				local height = container:FindFirstChild("Body").CFrame.Position.Y
				local before = heights[container.Name] or height
				swaps += if math.abs(height - before) > 0.001 then 1 else 0
				heights[container.Name] = height
			end
		end)
		engine:Run(1)
		check.that(frames > 30, "nothing was measured")
		check.equal(swaps, 0, "changes of height while nobody changes size")
	end)
end
