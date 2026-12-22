--[[
	Eating in a real game: what each player sees, over any connection.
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
		for pellet = 1, #actual.X do
			local same = seen.X[pellet] == actual.X[pellet] and seen.Z[pellet] == actual.Z[pellet]
			count += if same and seen:Has(pellet) then 0 else 1
		end
		return count
	end

	test("everyone ends up with the same food as the server, also who arrives late", function()
		local engine, server, ana, beto = start({}, { { Ping = 0.05 }, { Ping = 0.25, Jitter = 0.08, Loss = 0.1 } })
		play.join(engine, ana, beto)
		local stopAna, stopBeto = play.hunt(ana), play.hunt(beto)
		engine:Run(8)
		local carla = engine:Join({ Ping = 0.3 })
		engine:Run(12)
		stopAna()
		stopBeto()
		engine:Run(2)
		for _, cell in serverWorld(server).Cells do
			check.that(cell.Mass > 40, `the cell only reached a mass of {cell.Mass}`)
		end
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
			local own, food = world(ana).Own, foodOf(ana)
			local found, longest = {}, 0
			local since: { [number]: number } = {}
			ana:OnFrame(function(dt: number)
				local covered = {}
				for index = 1, food.Field:Find(own.X, own.Z, own.Radius - 0.5, found) do
					local pellet = found[index]
					covered[pellet] = (since[pellet] or 0) + dt
					longest = math.max(longest, covered[pellet])
				end
				since = covered
			end)
			engine:Run(20)
			check.that(serverWorld(server).Cells[1].Mass > 40, "hardly anything was eaten")
			check.that(longest < 0.08, `a pellet stayed under the cell for {longest} seconds`)
			checkQuiet(engine)
		end)
	end

	test("the food of the others goes away when they reach it on screen", function()
		local engine, _, ana, beto = start({}, { { Ping = 0.15, Jitter = 0.02 }, { Ping = 0.05 } })
		play.join(engine, ana, beto)
		play.hunt(beto)
		local food = foodOf(ana)
		local bites, soonest, latest = 0, -math.huge, math.huge
		local placed: { [number]: number } = {}
		food.PelletPlaced:Connect(function(pellet: number)
			placed[pellet] = engine.Now
		end)
		food.PelletEaten:Connect(function(pellet: number, cell: any)
			local isNew = engine.Now - (placed[pellet] or 0) < 0.3 -- it can appear under the cell
			if cell and not cell.IsOwn and not isNew then
				local dx, dz = food.Field.X[pellet] - cell.X, food.Field.Z[pellet] - cell.Z
				local outside = math.sqrt(dx * dx + dz * dz) - cell.Radius
				bites += 1
				soonest = math.max(soonest, outside)
				latest = math.min(latest, outside)
			end
		end)
		engine:Run(20)
		check.that(bites > 15, `only {bites} bites were seen`)
		check.that(soonest < 2, `a pellet disappeared {soonest} studs before the cell reached it`)
		check.that(latest > -2.2, `a pellet disappeared when it was {-latest} studs inside the cell`)
		checkQuiet(engine)
	end)

	test("eating is smooth and is never taken for a wrong prediction", function()
		local engine, server, ana = start({}, { { Ping = 0.12, Jitter = 0.02 } })
		local history = play.recordServer(server)
		play.join(engine, ana)
		local stop = play.hunt(ana)
		local result = play.measure(ana, history, 42)
		engine:Run(20)
		stop()
		engine:Run(2)
		local _, worst = result.Error()
		local prediction, cell = world(ana).Prediction, serverWorld(server).Cells[1]
		check.that(cell.Mass > 40, "hardly anything was eaten")
		check.that(worst < 0.5, `the prediction was {worst} studs away`)
		check.that(result.WorstOwnSpeed < 1.02, `the cell moved at {result.WorstOwnSpeed} times its speed`)
		check.equal(prediction.Corrections, 0, "corrections")
		check.equal(prediction.Restarts, 0, "restarts")
		check.near(prediction.Mass, cell.Mass, 0.05, "mass on the client")
		check.near(tonumber(ana.Player.PlayerGui.Hud.Canvas.Mass.Value.Text), cell.Mass, 0.6, "mass on screen")
	end)

	test("the mass lights up for a moment after each bite", function()
		local engine, _, ana = start({}, { {} })
		play.join(engine, ana)
		engine:Run(1)
		local value = ana.Player.PlayerGui.Hud.Canvas.Mass.Value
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
		local own, food = world(ana).Own, foodOf(ana)
		local mass = serverWorld(server).Cells[1].Mass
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
		check.equal(back, x, "place where the pellet comes back")
		check.equal(food.Field:Has(1), true)
		check.that(serverWorld(server).Cells[1].Mass < mass + 15, "the server gave the pellet")
		checkQuiet(engine)
	end)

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
		local engine, _, ana, phone = start(
			{},
			{ {}, { Screen = Vector2.new(844, 390), Touch = true, Name = "Phone" } }
		)
		play.join(engine, ana, phone)
		local Config = ana:Require("Shared/Config")
		local Pellets = ana:Require("Shared/Simulation/Pellets")
		local function verify(client: any, moment: string)
			local camera, field = client.Camera, foodOf(client).Field
			local eye = camera.CFrame.Position
			local halfHeight = (eye.Y - Config.Arena.FloorY) * math.tan(math.rad(camera.FieldOfView / 2))
			local halfWidth = halfHeight * camera.ViewportSize.X / camera.ViewportSize.Y
			local parts = drawnFood(client)
			local visible = 0
			for pellet = 1, #field.X do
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
							check.near(part.Size.Y / 2, Config.Food.Kinds[kind].Radius, 0.01, "radius")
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
			check.equal(#parts, client:Require("Client/Controllers/FoodViewController").Shown, "count shown")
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
		for _ = 1, 16 do
			ana:Press(KeyCode.L)
			engine:Run(0.15)
		end
		engine:Run(4)
		local visible, parts = verify(ana, "with the biggest cell")
		check.between(visible, 150, 800, "visible food with the biggest cell")
		check.that(parts < 900, `{parts} parts`)
		checkQuiet(engine)
	end)

	test("a long trip only uses the parts created for the start screen", function()
		local engine, _, ana = start({}, { {} })
		local folder = ana.Game:GetService("Workspace").Food
		local before = #folder:GetChildren()
		check.between(before, 200, 600, "parts on the start screen")
		play.join(engine, ana)
		play.steerInCircles(ana, 8)
		engine:Run(60)
		check.equal(#folder:GetChildren(), before, "parts after a minute")
		check.that(#drawnFood(ana) < 150, `{#drawnFood(ana)} parts are being drawn`)
	end)

	test("food lies under every cell and bites are drawn over all of them", function()
		local engine, _, ana, beto = start({}, { {}, {} })
		play.join(engine, ana, beto)
		play.hunt(ana)
		local places = ana.Game:GetService("Workspace")
		local onFloor, bites = 0, 0
		ana:OnFrame(function()
			local lowest, highest = math.huge, 0
			for _, part in places.Cells:GetDescendants() do
				if part:IsA("BasePart") then
					local height = part.CFrame.Position.Y
					lowest, highest = math.min(lowest, height), math.max(highest, height)
				end
			end
			for _, part in drawnFood(ana) do
				local height = part.CFrame.Position.Y
				check.that(height < lowest or height > highest, "food in the middle of a cell")
				onFloor += if height < lowest then 1 else 0
				bites += if height > highest then 1 else 0
			end
		end)
		engine:Run(8)
		check.that(onFloor > 0 and bites > 20, `{onFloor} on the floor, {bites} being eaten`)
		check.equal(table.concat(engine.Errors), "")
	end)
end
