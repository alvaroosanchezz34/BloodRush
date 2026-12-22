--[[
	Crystals, whirlpools, splashes and the levels of quality: what is drawn besides the
	cells, and how many parts all of it takes.
]]

local roblox = require("@lune/roblox")

local check = require("../harness/check")
local play = require("../harness/play")

local Vector2 = roblox.Vector2
local checkQuiet, start, world = play.quiet, play.start, play.world
local drawn, seen, view = play.drawn, play.seen, play.view

return function(test)
	local function folder(client: any, name: string): any
		return client.Game:GetService("Workspace"):FindFirstChild(name)
	end

	local function top(parts: { any }): number
		local highest = -math.huge
		for _, part in parts do
			highest = math.max(highest, part.CFrame.Position.Y)
		end
		return highest
	end

	local function bottom(parts: { any }): number
		local lowest = math.huge
		for _, part in parts do
			lowest = math.min(lowest, part.CFrame.Position.Y)
		end
		return lowest
	end

	-- The parts of the crystals that are drawn, by the name of each layer.
	local function crystalParts(client: any): { [string]: { any } }
		local layers = {}
		for _, name in { "CrystalHalo", "CrystalSpikes", "CrystalOuter", "CrystalInner", "CrystalHeart" } do
			layers[name] = drawn(folder(client, "Cells"), name)
		end
		return layers
	end

	-- Puts the first crystal at (0, 0) and takes the rest away from there, on both sides.
	local function onlyOneCrystal(server: any, ...: any)
		local places = {}
		for _, client in { ... } do
			table.insert(places, client:Require("Client/Controllers/EventController").Crystals)
		end
		table.insert(places, play.serverWorld(server).Crystals)
		for _, crystals in places do
			for index = 1, crystals.COUNT do
				crystals:Place(index, if index == 1 then 0 else 2000 + index * 100, 0)
			end
		end
	end

	-- Without whirlpools, which would move everything.
	local CALM = {
		Pellets = 0,
		Hazards = true,
		Changes = { { "Modes", "Whirlpools = %d+", "Whirlpools = 0" } },
	}

	-- Crystals ---------------------------------------------------------------------

	test("a crystal is drawn where it is, over the small cells and under the big ones", function()
		local engine, server, ana, beto, carla = start(CALM, { {}, {}, {} })
		play.join(engine, ana, beto, carla)
		onlyOneCrystal(server, ana, beto, carla)
		for _, client in { ana, beto, carla } do
			play.stop(client)
		end
		play.put(server, ana, { 0, 45, 60 })
		play.put(server, beto, { 5, 2, 60 })
		play.put(server, carla, { -60, 0, 700 })
		engine:Run(1)
		play.move(server, beto, 5, 2) -- they have moved a little until they have known where they are
		engine:Run(1)
		local layers = crystalParts(ana)
		for name, count in { CrystalSpikes = 3, CrystalOuter = 3, CrystalInner = 3, CrystalHeart = 1 } do
			check.equal(#layers[name], count, name)
		end
		local shapes = {}
		for name, parts in layers do
			for _, part in parts do
				local x, z = seen(ana, part)
				check.near(x, 0, 0.05, `x of {name}`)
				check.near(z, 0, 0.05, `z of {name}`)
				if name ~= "CrystalHalo" then
					table.insert(shapes, part)
				end
			end
		end
		local _, _, scale = seen(ana, layers.CrystalSpikes[1])
		local tips = layers.CrystalSpikes[1].Size
		check.near(math.sqrt(tips.X ^ 2 + tips.Z ^ 2) / 2 * scale, 11.5 * 1.12, 0.3, "reach of its points")

		-- Somebody else can hide under it...
		check.that(top(drawn(view(ana, "Player2"), "Gloss")) < bottom(shapes), "the hidden cell can be seen")
		check.that(bottom(drawn(view(ana, "Player3"), "Membrane")) > top(shapes), "the big cell is under it")
		-- ...but the player who is hiding has to see their own cell.
		local own = crystalParts(beto)
		check.that(bottom(drawn(view(beto, "Player2"), "Membrane")) > top(own.CrystalHeart), "cannot see themselves")
		checkQuiet(engine)
	end)

	test("a crystal glows red for who would be shattered by it", function()
		local engine, server, ana, beto = start(CALM, { {}, {} })
		play.join(engine, ana, beto)
		onlyOneCrystal(server, ana, beto)
		play.put(server, ana, { 0, 40, 600 })
		play.put(server, beto, { 40, 0, 40 })
		play.stop(ana)
		play.stop(beto)
		engine:Run(2)
		local Theme = ana:Require("Shared/Config").Theme
		local danger, calm = crystalParts(ana).CrystalHalo[1], crystalParts(beto).CrystalHalo[1]
		check.near(danger.Color.R, Theme.Ui.Danger.R, 0.02)
		check.near(danger.Color.G, Theme.Ui.Danger.G, 0.02)
		check.near(calm.Color.R, Theme.Crystal.Outer.R, 0.02)
		check.that(danger.Transparency < calm.Transparency, "the warning is hardly visible")
		checkQuiet(engine)
	end)

	test("a broken crystal disappears with a splash and grows again somewhere else", function()
		local engine, server, ana = start(CALM, { {} })
		play.join(engine, ana)
		onlyOneCrystal(server, ana)
		play.put(server, ana, { 60, 0, 900 })
		play.stop(ana)
		engine:Run(1)
		check.equal(#crystalParts(ana).CrystalOuter, 3)
		local altitude = ana:Require("Client/Controllers/CameraController")
		play.aim(ana, -100, 0)
		local shaken, drops, ripples = 0, 0, 0
		ana:OnFrame(function()
			shaken = math.max(shaken, altitude._shake)
			drops = math.max(drops, #drawn(folder(ana, "Effects"), "Drop"))
			ripples = math.max(ripples, #drawn(folder(ana, "Effects"), "Ripple"))
		end)
		engine:Run(3)
		check.equal(play.serverWorld(server).Crystals:IsStanding(1), false, "it is not broken")
		check.equal(#crystalParts(ana).CrystalOuter, 0, "it is still drawn")
		check.that(shaken > 1, "the camera has not moved")
		check.that(drops > 10 and ripples > 0, `{drops} drops and {ripples} ripples`)
		check.that(#play.colony(server, ana).Pieces > 1, "the cell is in one piece")

		-- It comes back in another place, which is where the player goes to see it.
		engine:Run(14)
		local crystals = play.serverWorld(server).Crystals
		check.equal(crystals:IsStanding(1), true)
		local x, z = crystals:At(1, play.serverWorld(server).Tick)
		play.put(server, ana, { x, z + math.sign(-z) * 40, 60 })
		engine:Run(2)
		local outer = crystalParts(ana).CrystalOuter
		check.equal(#outer, 3)
		local drawnX, drawnZ = seen(ana, outer[1])
		check.near(drawnX, x, 0.1)
		check.near(drawnZ, z, 0.1)
		checkQuiet(engine)
	end)

	test("a crystal that is pushed slides on the screen of everybody", function()
		local engine, server, ana, beto = start(CALM, { {}, { Ping = 0.2 } })
		play.join(engine, ana, beto)
		onlyOneCrystal(server, ana, beto)
		play.put(server, ana, { -48, 0, 300 })
		play.put(server, beto, { 0, 50, 60 })
		play.stop(beto)
		engine:Run(1.5)
		play.aim(ana, 100, 0)
		local places = {}
		beto:OnFrame(function()
			table.insert(places, (seen(beto, crystalParts(beto).CrystalHeart[1])))
		end)
		ana:Press(roblox.Enum.KeyCode.W)
		engine:Run(2.5)
		check.near(places[1], 0, 0.1)
		check.near(places[#places], 26, 0.2, "where it stops")
		for _, client in { ana, beto } do
			local food = client:Require("Client/Controllers/FoodController").Field
			for pellet = 1, client:Require("Shared/Simulation/Pellets").COUNT do
				check.equal(food:Has(pellet), false, "the mass that has hit it is still there")
			end
		end
		for index = 2, #places do
			local step = places[index] - places[index - 1]
			check.between(step, -0.01, 3, "movement in one frame")
		end
		checkQuiet(engine)
	end)

	-- Whirlpools -----------------------------------------------------------------------

	test("whirlpools are on the floor, where they pull, and only drawn when they are on screen", function()
		local engine, server, ana = start({ Hazards = true }, { {} })
		play.join(engine, ana)
		local Whirlpools = ana:Require("Shared/Simulation/Whirlpools")
		local ground = world(ana).Ground
		local x, z = Whirlpools.place(ground, 1, play.serverWorld(server).Tick)
		play.put(server, ana, { x * 0.86, z * 0.86, 60 })
		engine:Run(1)
		local parts = drawn(folder(ana, "Whirlpools"))
		check.that(#parts > 40, `only {#parts} parts of the whirlpool`)
		local arena, highest = 0, top(parts)
		for _, part in drawn(folder(ana, "Arena")) do
			if part.Name ~= "Border" then
				arena = math.max(arena, part.CFrame.Position.Y)
			end
		end
		check.that(bottom(parts) > arena, "part of it is under the floor")
		check.that(highest < bottom(drawn(folder(ana, "Food"))), "it covers the food")
		check.that(highest < bottom(drawn(folder(ana, "Arena"), "Border")), "it covers the border")
		x, z = Whirlpools.place(ground, 1, world(ana).DrawTick)
		local eyeX, eyeZ = seen(ana, drawn(folder(ana, "Whirlpools"), "Eye")[1])
		check.near(eyeX, x, 0.2)
		check.near(eyeZ, z, 0.2)
		for _, part in parts do
			local partX, partZ = seen(ana, part)
			check.that(math.sqrt((partX - x) ^ 2 + (partZ - z) ^ 2) < 80, "a part of it is far away")
		end

		play.put(server, ana, { -x * 1.2, -z * 1.2, 60 })
		engine:Run(3)
		local closest = math.huge
		for index = 1, Whirlpools.count(ground) do
			local otherX, otherZ = Whirlpools.place(ground, index, world(ana).DrawTick)
			closest = math.min(closest, math.sqrt((otherX + x * 1.2) ^ 2 + (otherZ + z * 1.2) ^ 2))
		end
		if closest > 250 then
			check.equal(#drawn(folder(ana, "Whirlpools")), 0, "parts of a whirlpool that is far away")
		end
		checkQuiet(engine)
	end)

	-- Effects --------------------------------------------------------------------------

	test("an absorption splashes with the colour of the prey, and all of it goes away", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 0, 600 })
		play.put(server, beto, { 60, 0, 200 })
		play.stop(ana)
		play.stop(beto)
		engine:Run(3) -- the crown has its own splash
		check.equal(#drawn(folder(ana, "Effects")), 0, "effects without any reason")
		play.move(server, beto, 5, 0)
		engine:Run(0.3)
		local drops = drawn(folder(ana, "Effects"), "Drop")
		check.between(#drops, 8, 30, "drops")
		for _, drop in drops do
			check.equal(drop.Color, play.tint(server, ana, beto))
		end
		check.that(#drawn(folder(ana, "Effects"), "Ripple") > 0, "without ripple")
		engine:Run(1.2)
		check.equal(#drawn(folder(ana, "Effects")), 0, "effects that stay")
		checkQuiet(engine)
	end)

	test("what happens out of the screen has no effects", function()
		local engine, server, ana, beto, carla = start({ Pellets = 0 }, { {}, {}, {} })
		play.join(engine, ana, beto, carla)
		play.put(server, ana, { -400, 0, 100 })
		play.put(server, beto, { 300, 0, 600 })
		play.put(server, carla, { 360, 0, 200 })
		engine:Run(1)
		local most = 0
		ana:OnFrame(function()
			most = math.max(most, #drawn(folder(ana, "Effects")))
		end)
		play.move(server, carla, 310, 0)
		engine:Run(1)
		check.equal(play.colony(server, carla), nil, "nobody has been absorbed")
		check.equal(most, 0)
	end)

	-- Quality -----------------------------------------------------------------------------

	test("each level of quality draws less than the next one, but never less information", function()
		local engine, server, ana, beto = start({ Hazards = true }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 0, 1500 }, { 80, 60, 700 }, { -80, 60, 100 })
		play.put(server, beto, { -90, -40, 700 }, { 60, -60, 90 }, { 100, -60, 25 })
		play.stop(ana)
		play.stop(beto)
		local profile = ana:Require("Client/Controllers/ProfileController")
		local bloom = ana.Game:GetService("Lighting"):FindFirstChildOfClass("BloomEffect")
		local before, dropsBefore = 0, 0
		for level = 1, 3 do
			profile:Choose("Quality", level)
			engine:Run(1)
			local others = #drawn(folder(ana, "Effects"), "Drop") -- a crystal can be near
			ana:Require("Client/Controllers/EffectsController"):Splash(0, 0, 10, roblox.Color3.new(1, 1, 1), 40)
			engine:Run(0.05)
			local drops = #drawn(folder(ana, "Effects"), "Drop") - others
			check.that(drops > dropsBefore, `level {level} throws {drops} drops and the one before {dropsBefore}`)
			dropsBefore = drops
			local cells = #drawn(folder(ana, "Cells"))
			check.that(cells > before, `level {level} draws {cells} parts and the one before {before}`)
			before = cells
			check.equal(#drawn(folder(ana, "Cells"), "Body") >= 6, true, "cells are missing")
			check.equal(bloom.Enabled, level > 1, "bloom")
		end
		checkQuiet(engine)
	end)

	test("the automatic quality goes down on a slow device and is patient to come back", function()
		local engine, _, ana = start({}, { {} })
		engine:Run(1)
		local quality = ana:Require("Client/Controllers/QualityController")
		local function runAt(fps: number, seconds: number)
			for _ = 1, math.floor(fps * seconds) do
				quality:Update(1 / fps)
			end
		end
		runAt(60, 10)
		check.equal(quality.Level, 3, "on a fast device")
		runAt(30, 2)
		check.equal(quality.Level, 3, "after a short hitch")
		runAt(30, 3)
		check.equal(quality.Level, 2)
		runAt(30, 10)
		check.equal(quality.Level, 1)
		runAt(60, 30)
		check.equal(quality.Level, 1, "it comes back too soon")
		runAt(60, 100)
		check.equal(quality.Level, 2)
		-- A pause, for example while the game is in the background, says nothing.
		for _ = 1, 20 do
			quality:Update(2)
		end
		check.equal(quality.Level, 2, "after some pauses")
		ana:Require("Client/Controllers/ProfileController"):Choose("Quality", 3)
		runAt(30, 20)
		check.equal(quality.Level, 3, "the level that the player has chosen")
	end)

	-- Number of parts -----------------------------------------------------------------------

	test("the busiest view takes a moderate number of parts, and playing on does not add more", function()
		local engine, server, ana, beto = start({ Wild = true, Hazards = true }, { {}, {} })
		play.join(engine, ana, beto)
		local pieces = {}
		for index = 1, 8 do
			local angle = index * math.pi / 4
			pieces[index] = { 170 * math.cos(angle), 170 * math.sin(angle), 900 }
		end
		local places = table.clone(pieces)
		for index, place in places do
			places[index] = { place[1] * 0.6, place[2] * 0.6, 300 }
		end
		local serverColony = play.colony(server, ana)
		play.put(server, ana, table.unpack(pieces))
		play.put(server, beto, table.unpack(places))
		serverColony.ShieldTick = 1e9
		play.colony(server, beto).ShieldTick = 1e9
		engine:Run(4)
		local workspace = ana.Game:GetService("Workspace")
		local visible = #drawn(workspace)
		check.between(visible, 800, 2600, "parts on screen")
		engine:Run(10)
		local created = 0
		for _, instance in workspace:GetDescendants() do
			created += if instance:IsA("BasePart") then 1 else 0
		end
		check.that(created < 3600, `{created} parts exist`)
		engine:Run(15)
		local later = 0
		for _, instance in workspace:GetDescendants() do
			later += if instance:IsA("BasePart") then 1 else 0
		end
		check.that(later < created * 1.15, `the parts went from {created} to {later} in a quarter of a minute`)
		checkQuiet(engine)
	end)

	test("on a phone with low quality there is much less to draw", function()
		local engine, server, phone = start(
			{ Hazards = true },
			{ { Screen = Vector2.new(844, 390), Touch = true, Name = "Phone" } }
		)
		play.join(engine, phone)
		phone:Require("Client/Controllers/ProfileController"):Choose("Quality", 1)
		play.put(server, phone, { 0, 0, 300 })
		engine:Run(3)
		local parts = 0
		for _, part in drawn(phone.Game:GetService("Workspace")) do
			local x, z = seen(phone, part)
			local eye = phone.Camera.CFrame.Position
			parts += if part.Name ~= "Border" and math.abs(x - eye.X) < 200 and math.abs(z - eye.Z) < 150 then 1 else 0
		end
		check.that(parts < 700, `{parts} parts near the screen`)
		checkQuiet(engine)
	end)
end
