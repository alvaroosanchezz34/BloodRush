--[[
	Food and thrown mass in a real game: what each player sees, over any connection.
]]

local roblox = require("@lune/roblox")

local check = require("../harness/check")
local play = require("../harness/play")

local KeyCode = roblox.Enum.KeyCode
local Vector2 = roblox.Vector2
local checkQuiet, start, world, serverWorld = play.quiet, play.start, play.world, play.serverWorld

return function(test)
	local function foodOf(client: any): any
		return client:Require("Client/Controllers/FoodController")
	end

	-- Number of pellets that are not where the server has them.
	local function differences(server: any, client: any): number
		local actual, seen = serverWorld(server).Food, foodOf(client).Field
		local count = 0
		for pellet = 1, server:Require("Shared/Simulation/Pellets").COUNT do
			local same = seen:Has(pellet) == actual:Has(pellet)
			if same and actual:Has(pellet) then
				same = math.abs(seen.X[pellet] - actual.X[pellet]) < 0.02
					and math.abs(seen.Z[pellet] - actual.Z[pellet]) < 0.02
			end
			count += if same then 0 else 1
		end
		return count
	end

	test("who arrives while there is mass in the air sees where it falls", function()
		local engine, server, ana = start({ Pellets = 0 }, { {} })
		play.join(engine, ana)
		play.put(server, ana, { 0, 0, 900 })
		engine:Run(1)
		play.point(ana, 0)
		local release = ana:Hold(KeyCode.W)
		local guests = {}
		for index = 1, 3 do
			engine:Run(0.43)
			check.that(#serverWorld(server)._flights >= 2, "there is hardly any mass in the air")
			guests[index] = engine:Join({ Ping = 0.02 * index })
		end
		release()
		-- All of it falls before she gets there and eats it again.
		engine:Run(0.8)
		check.equal(play.colony(server, ana).Pellets, 0)
		for index, guest in guests do
			check.equal(differences(server, guest), 0, `differences for guest {index}`)
		end
		checkQuiet(engine)
	end)

	test("everyone ends up with the same food as the server, also who arrives late", function()
		local engine, server, ana, beto = start({}, { { Ping = 0.05 }, { Ping = 0.25, Jitter = 0.08, Loss = 0.1 } })
		play.join(engine, ana, beto)
		play.put(server, ana, { -300, 0, 20 })
		play.put(server, beto, { 300, 0, 400 })
		local stops = { play.hunt(ana), play.hunt(beto) }
		local release = beto:Hold(KeyCode.W)
		engine:Run(2)
		release()
		engine:Run(5)
		local carla = engine:Join({ Ping = 0.3 })
		engine:Run(3)
		beto:Hold(KeyCode.W)()
		engine:Run(8)
		for _, stop in stops do
			stop()
		end
		engine:Run(2)
		check.that(play.mass(server, ana) > 40, `the cell only reached a mass of {play.mass(server, ana)}`)
		for _, client in { ana, beto, carla } do
			check.equal(differences(server, client), 0, `{client.Player.Name}: pellets out of place`)
		end
		checkQuiet(engine)
	end)

	for _, ping in { 0.03, 0.4 } do
		test(`with {ping * 1000} ms of ping the food goes away as soon as it is covered`, function()
			local engine, server, ana = start({}, { { Ping = ping } })
			play.join(engine, ana)
			play.hunt(ana)
			local food = foodOf(ana)
			local found, longest = {}, 0
			local since: { [number]: number } = {}
			ana:OnFrame(function(dt: number)
				local own = play.own(ana)
				local covered = {}
				for index = 1, food.Field:Find(own.X, own.Z, own.Radius - 0.5, found) do
					local pellet = found[index]
					covered[pellet] = (since[pellet] or 0) + dt
					longest = math.max(longest, covered[pellet])
				end
				since = covered
			end)
			engine:Run(20)
			check.that(play.mass(server, ana) > 40, "hardly anything was eaten")
			check.that(longest < 0.08, `a pellet stayed under the cell for {longest} seconds`)
			checkQuiet(engine)
		end)
	end

	test("the food of the others goes away when they reach it on screen", function()
		local engine, server, ana, beto = start({}, { { Ping = 0.15, Jitter = 0.02 }, { Ping = 0.05 } })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 0, 100 })
		play.put(server, beto, { 30, 0, 20 })
		play.hunt(beto)
		-- Always next to the other one, to see everything.
		ana:OnFrame(function()
			local colony, other = play.colony(server, ana), play.colony(server, beto)
			colony.Pieces[1].X, colony.Pieces[1].Z = other.Pieces[1].X + 25, other.Pieces[1].Z
			colony.ShieldTick = 1e9
		end)
		local food = foodOf(ana)
		local bites, soonest, latest = 0, -math.huge, math.huge
		local placed: { [number]: number } = {}
		food.PelletPlaced:Connect(function(pellet: number)
			placed[pellet] = engine.Now
		end)
		food.PelletEaten:Connect(function(pellet: number, x: number, z: number, cell: any)
			local isNew = engine.Now - (placed[pellet] or 0) < 0.3 -- it can appear under the cell
			if cell and not cell.IsOwn and not isNew then
				local dx, dz = x - cell.X, z - cell.Z
				local outside = math.sqrt(dx * dx + dz * dz) - cell.Radius
				bites += 1
				soonest = math.max(soonest, outside)
				latest = math.min(latest, outside)
			end
		end)
		engine:Run(20)
		check.that(bites > 15, `only {bites} bites were seen`)
		check.that(soonest < 2, `a pellet disappeared {soonest} studs before the cell reached it`)
		check.that(latest > -2.4, `a pellet disappeared when it was {-latest} studs inside the cell`)
		checkQuiet(engine)
	end)

	test("eating is smooth and is never taken for a wrong prediction", function()
		local engine, server, ana = start({}, { { Ping = 0.12, Jitter = 0.02 } })
		local history = play.recordServer(server)
		play.join(engine, ana)
		local stop = play.hunt(ana)
		local result = play.measure(ana, history)
		engine:Run(20)
		stop()
		engine:Run(2)
		local _, worst = result.Error()
		local prediction, mass = world(ana).Prediction, play.mass(server, ana)
		check.that(mass > 40, "hardly anything was eaten")
		check.that(worst < 0.5, `the prediction was {worst} studs away`)
		check.that(result.WorstOwnSpeed < 1.02, `the cell moved at {result.WorstOwnSpeed} times its speed`)
		check.equal(prediction.Corrections, 0, "corrections")
		check.equal(prediction.Restarts, 0, "restarts")
		check.near(play.own(ana).Mass, mass, 0.05, "mass on the client")
		check.near(tonumber(play.canvas(ana).Mass.Content.Value.Text), mass, 0.6, "mass on screen")
	end)

	test("the mass lights up for a moment after each bite", function()
		local engine, _, ana = start({}, { {} })
		play.join(engine, ana)
		engine:Run(1)
		local value = play.canvas(ana).Mass.Content.Value
		local normal = value.TextColor3
		play.hunt(ana)
		local shown, grewAt = tonumber(value.Text), -math.huge
		local bites, dark, stuck = 0, 0, 0
		ana:OnFrame(function()
			local current = tonumber(value.Text)
			if current > shown then
				bites += 1
				grewAt = engine.Now
			end
			shown = current
			local seconds, isLit = engine.Now - grewAt, value.TextColor3 ~= normal
			dark += if seconds < 0.2 and not isLit then 1 else 0
			stuck += if seconds > 0.45 and isLit then 1 else 0
		end)
		engine:Run(10)
		check.that(bites > 8, `only {bites} changes of mass`)
		check.equal(dark, 0, "frames without light after a bite")
		check.equal(stuck, 0, "frames with light long after a bite")
	end)

	test("a pellet that the server does not give comes back", function()
		local engine, server, ana = start({}, { { Ping = 0.1 } })
		play.join(engine, ana)
		engine:Run(1)
		local own, food = play.own(ana), foodOf(ana)
		local mass = play.mass(server, ana)
		-- This client believes that there is a pellet under its cell.
		food.Field:Place(1, own.X + 1, own.Z)
		engine:Run(0.1)
		check.equal(food.Field:Has(1), false, "the pellet is still under the cell")
		-- It moves away, to see the pellet again when it comes back.
		play.point(ana, if own.X > 0 then 180 else 0)
		local x = own.X + 1
		local back
		food.PelletPlaced:Connect(function(pellet: number)
			back = back or if pellet == 1 then food.Field.X[1] else nil
		end)
		engine:Run(1.5)
		check.near(back, x, 1, "place where the pellet comes back")
		check.equal(food.Field:Has(1), true)
		check.that(play.mass(server, ana) < mass + 15, "the server gave the pellet")
		checkQuiet(engine)
	end)

	test("a pellet at the edge of a cell does not blink", function()
		local engine, _, ana = start({ Pellets = 0 }, { { Ping = 0.1 } })
		play.join(engine, ana)
		play.stop(ana)
		engine:Run(1)
		-- For this client it is covered and for the server it is not, all the time.
		local own, food = play.own(ana), foodOf(ana)
		local eaten = 0
		food.PelletEaten:Connect(function()
			eaten += 1
		end)
		food.Field:Place(1, own.X + 1, own.Z)
		engine:Run(6)
		check.equal(eaten, 1, "times that it has been eaten")
		check.equal(food.Field:Has(1), true)
		checkQuiet(engine)
	end)

	-- Thrown mass

	test("the mass that a player throws leaves at once and lands where the server says", function()
		for _, ping in { 0.05, 0.35 } do
			local engine, server, ana = start({ Pellets = 0 }, { { Ping = ping, Jitter = 0.02 } })
			play.join(engine, ana)
			play.put(server, ana, { 0, 0, 300 })
			engine:Run(1)
			play.stop(ana)
			play.point(ana, 0, 30) -- so close that the cell does not move
			engine:Run(0.5)
			local food = foodOf(ana)
			local started, landed = {}, {}
			food.FlightStarted:Connect(function(flight: any)
				table.insert(started, { At = engine.Now, Flight = flight })
			end)
			food.PelletPlaced:Connect(function(pellet: number, isThrown: boolean)
				if isThrown then
					table.insert(landed, { At = engine.Now, Pellet = pellet })
				end
			end)
			local pressedAt = engine.Now
			ana:Press(KeyCode.W)
			engine:Run(0.1)
			check.equal(#started, 1, "flights")
			check.that(started[1].At - pressedAt < 0.06, "it does not leave at once")
			engine:Run(1.5)
			check.equal(#started, 1, "flights after the answer of the server")
			check.equal(#landed, 1)
			local field = serverWorld(server).Food
			check.equal(field:Has(landed[1].Pellet), true)
			check.near(food.Field.X[landed[1].Pellet], field.X[landed[1].Pellet], 0.02)
			check.near(landed[1].At - pressedAt, food.FLIGHT_SECONDS, 0.12, "duration of the flight")
			check.equal(#food.Flights, 0)
			checkQuiet(engine)
		end
	end)

	test("the others see the thrown mass come out of the cell and can eat it", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { { Ping = 0.1 }, { Ping = 0.1 } })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 0, 300 })
		play.put(server, beto, { 62, 0, 300 })
		engine:Run(1)
		play.point(ana, 0, 30)
		play.stop(beto)
		engine:Run(0.5)
		local food = foodOf(beto)
		local flights, eaten = {}, {}
		food.FlightStarted:Connect(function(flight: any)
			local cell = world(beto).Cells[flight.CellId]
			table.insert(flights, if cell then math.abs(flight.FromX - cell.X) - cell.Radius else math.huge)
		end)
		food.PelletEaten:Connect(function(_: number, x: number, _: number, cell: any)
			table.insert(eaten, { X = x, Cell = cell })
		end)
		local before = play.mass(server, beto)
		ana:Press(KeyCode.W)
		engine:Run(1.5)
		check.equal(#flights, 1)
		check.near(flights[1], 0, 0.5, "distance to the edge of the cell")
		check.equal(#eaten, 1)
		check.equal(eaten[1].Cell, play.own(beto))
		check.near(play.mass(server, beto), before + 10, 1)
		check.equal(differences(server, ana), 0)
		check.equal(differences(server, beto), 0)
		checkQuiet(engine)
	end)

	test("mass that the server has not thrown goes away", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Ping = 0.1 } })
		play.join(engine, ana)
		play.put(server, ana, { 0, 0, 40 })
		engine:Run(1)
		-- The server takes mass away just before it is thrown: this client does not know it.
		server:Require("Shared/Simulation/Body").setMass(play.colony(server, ana).Pieces[1], 25)
		ana:Press(KeyCode.W)
		engine:Run(0.1)
		local food = foodOf(ana)
		check.equal(#food.Flights, 1, "flights that this client expects")
		engine:Run(2)
		check.equal(#food.Flights, 0)
		check.equal(differences(server, ana), 0)
		checkQuiet(engine)
	end)

	-- Drawing

	-- Parts that draw food at this moment. The rest wait far away from the arena.
	local function drawnFood(client: any): { any }
		local parts = {}
		for _, part in client.Game:GetService("Workspace").Food:GetChildren() do
			if part.CFrame.Position.X < 2000 then
				table.insert(parts, part)
			end
		end
		return parts
	end

	test("exactly the food on screen has a part, in its place and with its look", function()
		local engine, server, ana, phone = start(
			{},
			{ {}, { Screen = Vector2.new(844, 390), Touch = true, Name = "Phone" } }
		)
		play.join(engine, ana, phone)
		local Config = ana:Require("Shared/Config")
		local Pellets = ana:Require("Shared/Simulation/Pellets")
		local placed: { [number]: number } = {}
		for _, client in { ana, phone } do
			foodOf(client).PelletPlaced:Connect(function(pellet: number)
				placed[pellet] = engine.Now
			end)
		end
		local function verify(client: any, moment: string): (number, number)
			local camera, field = client.Camera, foodOf(client).Field
			local eye = camera.CFrame.Position
			local halfHeight = (eye.Y - Config.Arena.FloorY) * math.tan(math.rad(camera.FieldOfView / 2))
			local halfWidth = halfHeight * camera.ViewportSize.X / camera.ViewportSize.Y
			local parts = drawnFood(client)
			local visible = 0
			for pellet = 1, Config.Food.Count do
				local x, z = field.X[pellet], field.Z[pellet]
				local isVisible = math.abs(x - eye.X) < halfWidth and math.abs(z - eye.Z) < halfHeight
				if isVisible and field:Has(pellet) then
					visible += 1
					local kind = Pellets.kind(pellet)
					local count = 0
					for _, part in parts do
						local place = part.CFrame.Position
						if math.abs(place.X - x) < 0.01 and math.abs(place.Z - z) < 0.01 then
							count += 1
							check.near(place.Y, Config.Arena.FloorY, 0.05, "height")
							check.that(table.find(Config.Theme.Food[kind], part.Color), "wrong colour")
							-- The ones that have just appeared are still growing.
							local tolerance = if engine.Now - (placed[pellet] or 0) > 0.4 then 0.01 else 2
							check.near(part.Size.Y / 2, Config.Food.Kinds[kind].Radius, tolerance, "radius")
						end
					end
					check.equal(count, 1, `{moment}: parts of a visible pellet`)
				end
			end
			-- Around the screen there can be up to one bucket (50 studs) more on each side.
			for _, part in parts do
				local place = part.CFrame.Position
				check.that(
					math.abs(place.X - eye.X) < halfWidth + 50.1 and math.abs(place.Z - eye.Z) < halfHeight + 50.1,
					`{moment}: a part far away from the screen`
				)
			end
			-- Besides the food there are the bites, for an instant.
			local shown = client:Require("Client/Controllers/FoodViewController").Shown
			check.between(#parts - shown, 0, if visible > 200 then 40 else 0, `{moment}: bites`)
			return visible, #parts
		end

		engine:Run(2)
		check.that(verify(ana, "at the start") > 10, "there is hardly any food on screen")
		verify(phone, "on a phone")
		local stops = { play.hunt(ana), play.hunt(phone) }
		engine:Run(12)
		for _, stop in stops do
			stop()
		end
		engine:Run(2)
		verify(ana, "after a trip")
		verify(phone, "after a trip on a phone")
		-- The most that somebody can see: eight big cells far from each other.
		local pieces = {}
		for index = 1, 8 do
			local angle = index * math.pi / 4
			pieces[index] = { 200 * math.cos(angle), 200 * math.sin(angle), 1500 }
		end
		play.put(server, ana, table.unpack(pieces))
		engine:Run(4)
		local visible, parts = verify(ana, "with a huge group")
		check.between(visible, 250, 1500, "visible food with a huge group")
		check.that(parts < 1500, `{parts} parts`)
		checkQuiet(engine)
	end)

	test("a long trip only uses the parts created for the start screen", function()
		local engine, _, ana = start({}, { {} })
		local folder = ana.Game:GetService("Workspace").Food
		local before = #folder:GetChildren()
		check.between(before, 200, 900, "parts on the start screen")
		play.join(engine, ana)
		play.steerInCircles(ana, 8)
		engine:Run(60)
		check.equal(#folder:GetChildren(), before, "parts after a minute")
		check.that(#drawnFood(ana) < 150, `{#drawnFood(ana)} parts are being drawn`)
	end)

	test("food lies under every cell; bites and thrown mass are drawn over all of them", function()
		local engine, server, ana, beto = start({}, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 0, 200 })
		play.put(server, beto, { 40, 0, 200 })
		engine:Run(1)
		play.hunt(ana)
		ana:Hold(KeyCode.W)
		local places = ana.Game:GetService("Workspace")
		local onFloor, above = 0, 0
		ana:OnFrame(function()
			local lowest, highest = math.huge, 0
			for _, part in places.Cells:GetDescendants() do
				if part:IsA("BasePart") and part.CFrame.Position.X < 2000 then
					local height = part.CFrame.Position.Y
					lowest, highest = math.min(lowest, height), math.max(highest, height)
				end
			end
			for _, part in drawnFood(ana) do
				local height = part.CFrame.Position.Y
				check.that(height < lowest or height > highest, "food in the middle of a cell")
				onFloor += if height < lowest then 1 else 0
				above += if height > highest then 1 else 0
			end
		end)
		engine:Run(6)
		check.that(onFloor > 0 and above > 20, `{onFloor} on the floor, {above} over the cells`)
		check.equal(table.concat(engine.Errors), "")
	end)

	test("thrown mass has the colour of who threw it", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 0, 300 })
		play.put(server, beto, { 0, 60, 300 })
		engine:Run(1)
		for _, client in { ana, beto } do
			play.point(client, 0, 30)
			client:Press(KeyCode.W)
		end
		engine:Run(2)
		local Theme = ana:Require("Shared/Config").Theme
		local colors = {}
		for _, part in drawnFood(ana) do
			colors[part.Color:ToHex()] = true
			local closest = math.huge
			for _, client in { ana, beto } do
				local color = play.tint(server, ana, client)
				closest = math.min(closest, math.abs(Theme.Thrown:Lerp(color, 0.5).R - part.Color.R))
			end
			check.that(closest < 0.01, "a colour that is of nobody")
		end
		check.equal(play.count(colors), 2, "colours")
		checkQuiet(engine)
	end)
end
