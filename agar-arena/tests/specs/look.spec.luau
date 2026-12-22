--[[
	How cells are drawn: in the right place, in the right order, with the skin, the crown
	and the protection that they have.
]]

local roblox = require("@lune/roblox")

local check = require("../harness/check")
local play = require("../harness/play")

local KeyCode = roblox.Enum.KeyCode
local Vector2 = roblox.Vector2
local checkQuiet, start, world = play.quiet, play.start, play.world
local drawn, seen, view = play.drawn, play.seen, play.view

return function(test)
	-- Height of the parts of a container that match the names, from the lowest to the highest.
	local function heights(parts: { any }): (number, number)
		local lowest, highest = math.huge, -math.huge
		for _, part in parts do
			lowest = math.min(lowest, part.CFrame.Position.Y)
			highest = math.max(highest, part.CFrame.Position.Y)
		end
		return lowest, highest
	end

	-- The parts of a cell except its halo, which lies on the floor.
	local function solid(container: any): { any }
		local parts = {}
		for _, part in drawn(container) do
			if part.Name ~= "Halo" then
				table.insert(parts, part)
			end
		end
		return parts
	end

	-- Places --------------------------------------------------------------------

	test("each disc is seen exactly where the simulation says, whatever its height", function()
		local engine, server, ana, beto, carla = start({ Pellets = 0 }, { {}, {}, {} })
		play.join(engine, ana, beto, carla)
		play.put(server, ana, { -50, 0, 400 })
		play.put(server, beto, { 60, 60, 2000 })
		play.put(server, carla, { 40, -70, 150 })
		play.steerInCircles(ana, 80)
		engine:Run(3)
		local style = ana:Require("Shared/Config").Theme.CellStyle
		local count = 0
		for _, cell in world(ana).Cells do
			local container = view(ana, cell.Contender.Name)
			for name, share in { Membrane = 1, Body = style.Body, Halo = style.Halo } do
				for _, part in drawn(container, name) do
					count += 1
					local x, z, scale = seen(ana, part)
					check.near(x, cell.X, 0.03, `x of {name}`)
					check.near(z, cell.Z, 0.03, `z of {name}`)
					check.near(part.Size.Y / 2 * scale, cell.Radius * share, cell.Radius * 0.004, `radius of {name}`)
				end
			end
			local tag = container:FindFirstChild("Membrane"):FindFirstChild("NameTag")
			check.equal(tag.TextLabel.Text, cell.Contender.Name)
			check.near(-tag.StudsOffset.Y / cell.Radius, style.NameOffset, 0.01, "distance to the name")
		end
		check.that(count >= 18, `only {count} parts: big discs need several`)
		checkQuiet(engine)
	end)

	test("names and masses are readable on every screen", function()
		local engine, server, phone, desktop, big = start({ Pellets = 0 }, {
			{ Screen = Vector2.new(844, 390), Touch = true },
			{ Screen = Vector2.new(1920, 1080) },
			{ Screen = Vector2.new(3840, 2160) },
		})
		play.join(engine, phone, desktop, big)
		play.put(server, phone, { 0, 0, 200 })
		play.put(server, desktop, { 50, 0, 150 })
		play.put(server, big, { -50, 0, 150 })
		engine:Run(1)
		for client, expected in { [phone] = 12, [desktop] = 19, [big] = 28 } do
			for _, name in { "Player1", "Player2", "Player3" } do
				local tag = view(client, name):FindFirstChild("Membrane"):FindFirstChild("NameTag")
				check.equal(tag.Enabled, true)
				local labels = tag:GetChildren()
				check.equal(labels[1].Text, name)
				check.equal(labels[1].TextSize, expected, "size of the name")
				check.near(tonumber(labels[2].Text), if name == "Player1" then 200 else 150, 1)
				local lowest = labels[2].Position.Y.Offset + labels[2].Size.Y.Offset
				check.that(tag.Size.Y.Offset >= lowest, "the mass is cut")
			end
		end
	end)

	test("the name of a wild cell is grey and that of a player is not", function()
		local engine, server, ana, beto = start({ Pellets = 0, Wild = true }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 0, 3000 })
		play.put(server, beto, { 90, 0, 300 })
		engine:Run(2)
		local world = play.world(ana)
		local colors = ana:Require("Shared/Config").Theme.Ui
		local wildNames, playerNames = 0, 0
		for _, container in ana.Game:GetService("Workspace").Cells:GetChildren() do
			local tag = container:FindFirstChild("NameTag", true)
			if tag and tag.Enabled then
				local isPlayer = string.find(container.Name, "Player") ~= nil
				local color = tag:GetChildren()[1].TextColor3
				check.equal(color, if isPlayer then colors.Text else colors.MutedText, container.Name)
				playerNames += if isPlayer then 1 else 0
				wildNames += if isPlayer then 0 else 1
			end
		end
		check.equal(playerNames, 2)
		check.that(wildNames > 0, "there is no wild cell on screen")
		check.that(play.count(world.Contenders) > 2, "there are no wild cells")
	end)

	test("names and masses are only where they are wanted", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { { Screen = Vector2.new(844, 390) }, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 0, 2000 })
		play.put(server, beto, { 75, 0, 20 }, { 75, 40, 300 })
		engine:Run(3)
		local function tags(client: any, name: string): { any }
			local list = {}
			for _, container in client.Game:GetService("Workspace").Cells:GetChildren() do
				local tag = container.Name == `Cell {name}` and container:FindFirstChild("NameTag", true)
				if tag and tag.Enabled then
					table.insert(list, tag)
				end
			end
			return list
		end
		check.equal(#tags(ana, "Player2"), 1, "the tiny cell has no name")
		local profile = ana:Require("Client/Controllers/ProfileController")
		profile:Choose("Names", 0)
		engine:Run(0.1)
		local labels = tags(ana, "Player2")[1]:GetChildren()
		check.equal(labels[1].Visible, false)
		check.equal(labels[2].Visible, true)
		check.equal(labels[2].Position.Y.Offset, 0, "the mass takes the place of the name")
		profile:Choose("Masses", 0)
		engine:Run(0.1)
		check.equal(#tags(ana, "Player2"), 0)
		-- Behind the menu they would only be a nuisance.
		play.serverWorld(server):RemoveColony(play.contender(server, beto).Owner)
		engine:Run(3)
		check.equal(play.canvas(beto).Menu.Visible, true)
		check.that(view(beto, "Player1"), "the arena is not behind the menu")
		check.equal(#tags(beto, "Player1"), 0)
		checkQuiet(engine)
	end)

	-- Order ----------------------------------------------------------------------

	test("bigger cells are drawn over smaller ones and nothing shares a height", function()
		local engine, server, ana, beto, carla = start({ Pellets = 0 }, { {}, {}, {} })
		play.join(engine, ana, beto, carla)
		for index, client in { ana, beto, carla } do
			play.wear(server, client, { Skin = 13 - index, Hat = index })
			play.put(server, client, { index * 100 - 200, 0, 100 * 3 ^ index })
		end
		play.serverWorld(server).Colonies[play.contender(server, beto).Owner].ShieldTick = 1e9
		engine:Run(3)
		local previousTop = 0
		for _, name in { "Player1", "Player2", "Player3" } do
			local parts = solid(view(ana, name))
			local levels = {}
			for _, part in parts do
				local level = string.format("%.3f", part.CFrame.Position.Y)
				check.that(
					levels[level] == nil or levels[level] == part.Name,
					`{part.Name} and {levels[level]} share a height`
				)
				levels[level] = part.Name
			end
			check.that(play.count(levels) >= 5, "layers are missing")
			local lowest, highest = heights(parts)
			check.that(lowest > previousTop, `{name} is not above the smaller cells`)
			previousTop = highest
			for _, halo in drawn(view(ana, name), "Halo") do
				check.that(halo.CFrame.Position.Y < select(1, heights(solid(view(ana, "Player1")))))
			end
		end
		checkQuiet(engine)
	end)

	test("cells of the same size keep their drawing order, whoever comes and goes", function()
		local engine, server, ana, beto, carla = start({ Pellets = 0 }, { {}, {}, {} })
		play.join(engine, ana, beto, carla)
		local places = {}
		for index = 1, 6 do
			-- Not exactly the same: they get smaller at slightly different moments, and when
			-- two of them look equal it is their number what decides.
			places[index] = { index * 40 - 140, 60, 100 - index / 100 }
		end
		play.put(server, ana, { 0, 0, 100 })
		play.put(server, beto, table.unpack(places))
		play.stop(ana)
		play.stop(beto)
		engine:Run(2)
		local folder = ana.Game:GetService("Workspace").Cells
		local before, pairsSeen, swaps = {}, 0, 0
		ana:OnFrame(function()
			local now = {}
			for _, container in folder:GetChildren() do
				local body = drawn(container, "Body")[1]
				if body and container.Name ~= "Cell Player3" then
					now[body] = body.CFrame.Position.Y
				end
			end
			for body, height in now do
				for other, otherHeight in now do
					if other ~= body and before[body] and before[other] then
						pairsSeen += 1
						swaps += if (height > otherHeight) ~= (before[body] > before[other]) then 1 else 0
					end
				end
			end
			before = now
		end)
		for turn = 1, 10 do
			play.put(server, carla, { if turn % 2 == 0 then 400 else 60, -30, 100 })
			-- And of two that are almost equal, now one and now the other is a bit bigger.
			for _ = 1, 2 do
				for index, piece in play.colony(server, beto).Pieces do
					piece.Mass += if (turn + index) % 2 == 0 then 0.6 else -0.6
				end
				engine:Run(0.2)
			end
		end
		check.that(pairsSeen > 2000, "nothing was measured")
		check.equal(swaps, 0, "swaps while nobody changes size")
	end)

	test("only a new life grows from nothing", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 0, 200 })
		local arena, owner = play.serverWorld(server), play.contender(server, beto).Owner
		arena:RemoveColony(owner)
		engine:Run(1)
		-- The first size with which each cell of Beto is seen, as a part of its real one.
		local folder, first = ana.Game:GetService("Workspace").Cells, {}
		ana:OnFrame(function()
			for _, cell in play.world(ana).Cells do
				if cell.Owner ~= play.world(ana).Me.Owner and first[cell.Id] == nil then
					for _, container in folder:GetChildren() do
						local part = if container.Name == "Cell Player2" then drawn(container, "Membrane")[1] else nil
						if part then
							local _, _, scale = seen(ana, part)
							table.insert(first, part.Size.Y / 2 * scale / cell.Radius)
							first[cell.Id] = true
							break
						end
					end
				end
			end
		end)
		arena:AddColony(owner, 20)
		play.move(server, beto, 30, 0)
		engine:Run(1)
		play.put(server, beto, { 300, 0, 100 })
		engine:Run(0.5)
		check.equal(play.count(play.world(ana).Cells), 1, "Beto is still on the screen")
		play.move(server, beto, 30, 0)
		engine:Run(0.5)
		check.equal(#first, 2, "times that Beto has appeared")
		check.that(first[1] < 0.5, `a new life is seen for the first time with {first[1]} of its size`)
		check.near(first[2], 1, 0.03, "size of one that was somewhere else")
	end)

	test("cells that come and go use the same parts again", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 0, 100 })
		play.stop(ana)
		engine:Run(1)
		local folder = ana.Game:GetService("Workspace").Cells
		local alone = #drawn(folder, "Body")
		local function count(): number
			local containers = 0
			for _, child in folder:GetChildren() do
				containers += if child:IsA("Folder") then 1 else 0
			end
			return containers
		end
		for turn = 1, 16 do
			play.put(server, beto, { if turn % 2 == 0 then 400 else 50, -20, 100 }, { 450, 0, 100 })
			engine:Run(0.6)
			check.equal(#drawn(folder, "Body") > alone, turn % 2 == 1, `Beto on the screen in turn {turn}`)
		end
		check.between(count(), 2, 4, "sets of parts for two or three cells")
	end)

	-- Skins ------------------------------------------------------------------------

	-- How far a part goes from a place, at its farthest point, as it is seen.
	local function reachOf(client: any, part: any, round: boolean, centerX: number, centerZ: number): number
		local x, z, scale = seen(client, part)
		if round then
			return part.Size.Y / 2 * scale + math.sqrt((x - centerX) ^ 2 + (z - centerZ) ^ 2)
		end
		local reach = 0
		for _, corner in { Vector2.new(1, 1), Vector2.new(1, -1) } do
			local offset = part.CFrame:VectorToWorldSpace(
				roblox.Vector3.new(part.Size.X / 2 * corner.X, 0, part.Size.Z / 2 * corner.Y)
			)
			for _, side in { 1, -1 } do
				local cornerX = x + offset.X * side * scale - centerX
				local cornerZ = z + offset.Z * side * scale - centerZ
				reach = math.max(reach, math.sqrt(cornerX ^ 2 + cornerZ ^ 2))
			end
		end
		return reach
	end

	test("every skin is drawn inside its cell, with its shapes and its colours", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 60, 300 })
		play.put(server, beto, { 0, 0, 300 })
		-- Moving at full speed, which makes some shapes lean.
		play.steerInCircles(beto, 150)
		ana:Require("Client/Controllers/ProfileController"):Choose("Quality", 1) -- one part per shape
		engine:Run(1)
		local Config = ana:Require("Shared/Config")
		local tone = ana:Require("Client/View/tone")
		for index, skin in Config.Skins do
			local paint = index % 12 + 1 -- those that do not change with time
			play.wear(server, beto, { Skin = index, Paint = paint })
			engine:Run(0.25)
			local container = view(ana, "Player2")
			local color = skin.Body or Config.Paints[paint].Color
			local body = drawn(container, "Body")[1]
			check.equal(body.Color, color, `colour of {skin.Id}`)
			local parts = drawn(container, "Pattern")
			check.equal(#parts, #skin.Shapes, `shapes of {skin.Id}`)
			local membrane = drawn(container, "Membrane")[1]
			local centerX, centerZ, scale = seen(ana, membrane)
			local limit = membrane.Size.Y / 2 * scale
			for order, part in parts do
				local shape = skin.Shapes[order]
				check.equal(part.Color, shape.Color or tone(color, shape.Tone), `colour in {skin.Id}`)
				local reach = reachOf(ana, part, shape.Round, centerX, centerZ)
				check.that(reach <= limit * 1.01, `{skin.Id}: a shape goes {reach / limit} times the radius away`)
			end
			check.equal(#drawn(container, "Core"), if skin.Core then 1 else 0, `nucleus of {skin.Id}`)
		end
		play.wear(server, beto, { Skin = 1 })
		engine:Run(0.2)
		check.equal(#drawn(view(ana, "Player2"), "Pattern"), 0)
		checkQuiet(engine)
	end)

	test("small cells are drawn with fewer layers", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.wear(server, beto, { Skin = 8, Hat = 1 })
		-- From very far, and then from close by.
		play.put(server, ana, { 0, 0, 6000 }, { 200, 0, 6000 })
		play.put(server, beto, { 100, 100, 20 })
		engine:Run(4)
		local names = {}
		for _, part in drawn(view(ana, "Player2")) do
			names[part.Name] = true
		end
		check.equal(names.Pattern, nil)
		check.equal(names.Gloss, nil)
		check.equal(names.Hat, nil)
		check.equal(names.Membrane and names.Body, true)
		play.put(server, ana, { 100, 70, 20 })
		play.put(server, beto, { 100, 100, 20 })
		engine:Run(4)
		local Config = ana:Require("Shared/Config")
		check.equal(#drawn(view(ana, "Player2"), "Pattern"), #Config.Skins[8].Shapes)
		check.that(#drawn(view(ana, "Player2"), "Hat") > 0, "without hat")
		check.that(#drawn(view(ana, "Player2"), "Gloss") > 0, "without shine")
		checkQuiet(engine)
	end)

	test("the nucleus leans to where the cell is heading", function()
		local engine, _, ana = start({ Pellets = 0 }, { {} })
		play.join(engine, ana)
		play.point(ana, if play.own(ana).X > 0 then 180 else 0)
		engine:Run(1)
		local own = play.own(ana)
		local x = seen(ana, drawn(view(ana, "Player1"), "Core")[1])
		check.near((x - own.X) / own.Radius * math.sign(own.VX), 0.24, 0.05)
	end)

	-- Crown and protection ---------------------------------------------------------

	test("only the biggest cell of the king wears the crown, over its head", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 60, 500 })
		play.put(server, beto, { -70, 0, 400 }, { 30, 0, 700 })
		engine:Run(3)
		local function crowned(client: any): { any }
			local list = {}
			for _, container in client.Game:GetService("Workspace").Cells:GetChildren() do
				if container:IsA("Folder") and #drawn(container, "Crown") > 0 then
					table.insert(list, container)
				end
			end
			return list
		end
		for _, client in { ana, beto } do
			local list = crowned(client)
			check.equal(#list, 1, "crowns on screen")
			check.equal(list[1], view(client, "Player2"), "who wears it")
			local radius = play.serverWorld(server).Cells[1].Radius
			local membrane = drawn(list[1], "Membrane")[1]
			local cellX, cellZ = seen(client, membrane)
			local _, top = heights(drawn(list[1], "Gloss"))
			for _, part in drawn(list[1], "Crown") do
				local x, z = seen(client, part)
				check.that(math.abs(x - cellX) < radius * 0.8, "the crown is to one side")
				check.between((cellZ - z) / radius, 0.8, 1.5, "height of the crown")
				check.that(part.CFrame.Position.Y > top, "the crown is under the cell")
			end
		end

		play.put(server, ana, { 0, 60, 1500 })
		engine:Run(2.5)
		check.equal(#crowned(beto), 1)
		check.equal(crowned(beto)[1], view(beto, "Player1"), "the crown has not changed hands")
		checkQuiet(engine)
	end)

	test("the crown of a huge king does not hide who runs away from it", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 40, 9000 })
		play.put(server, beto, { 0, -70, 100 })
		engine:Run(2.5)
		local small = ana:Require("Shared/Simulation/CellMath").radius(100)
		for _, client in { ana, beto } do
			local king
			for _, cell in world(client).Cells do
				king = if cell.Contender.Name == "Player1" then cell else king
			end
			local crown = drawn(view(client, "Player1"), "Crown")
			check.that(#crown > 0, "the king has no crown")
			for _, part in crown do
				local _, z, scale = seen(client, part)
				local top = z - math.max(part.Size.Y, part.Size.Z) / 2 * scale
				check.that(king.Z - king.Radius - top < 2 * small, "a small cell fits behind the crown")
			end
		end
		checkQuiet(engine)
	end)

	test("a protected cell has a ring that everybody can see", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana)
		play.put(server, ana, { 0, 0, 60 })
		engine:Run(4)
		check.equal(#drawn(view(ana, "Player1"), "Shield"), 0)
		play.join(engine, beto)
		play.move(server, beto, 25, 20)
		engine:Run(0.5)
		for _, client in { ana, beto } do
			local ring = drawn(view(client, "Player2"), "Shield")[1]
			local membrane = drawn(view(client, "Player2"), "Membrane")[1]
			check.that(ring, "without ring")
			check.between(ring.Size.Y / membrane.Size.Y, 1.1, 1.22, "size of the ring")
			check.that(ring.CFrame.Position.Y < membrane.CFrame.Position.Y, "the ring covers the cell")
		end
		engine:Run(3.5)
		for _, client in { ana, beto } do
			check.equal(#drawn(view(client, "Player2"), "Shield"), 0, "ring after the protection")
		end
		checkQuiet(engine)
	end)

	-- Movements -----------------------------------------------------------------------

	test("a new cell comes out of the one that divides, on every screen", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { { Ping = 0.15 }, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 0, 200 })
		play.put(server, beto, { 60, 0, 400 })
		engine:Run(1)
		local worst, count = -math.huge, 0
		for _, client in { ana, beto } do
			local controller = world(client)
			controller.CellAdded:Connect(function(cell: any)
				local closest = math.huge
				for _, other in controller.Cells do
					if other ~= cell and other.Owner == cell.Owner then
						local distance = math.sqrt((other.X - cell.X) ^ 2 + (other.Z - cell.Z) ^ 2)
						closest = math.min(closest, distance - math.max(other.Radius, cell.Radius))
					end
				end
				count += 1
				worst = math.max(worst, closest)
			end)
		end
		play.point(beto, 90)
		engine:Run(0.1)
		beto:Press(KeyCode.Space)
		engine:Run(0.5)
		beto:Press(KeyCode.Space)
		engine:Run(1)
		check.equal(count, 6, "new cells on both screens")
		check.that(worst < 0, `a cell appeared {worst} studs outside the one that divided`)
		checkQuiet(engine)
	end)

	test("an absorbed cell shrinks into the one that absorbs it", function()
		local engine, server, ana, beto, carla = start({ Pellets = 0 }, { {}, {}, {} })
		play.join(engine, ana, beto, carla)
		play.put(server, ana, { 0, 50, 100 })
		play.put(server, beto, { 0, 0, 900 })
		play.put(server, carla, { 60, 0, 200 })
		engine:Run(1)
		for _, client in { ana, beto, carla } do
			play.stop(client)
		end
		local container = view(ana, "Player3")
		local membrane = container:FindFirstChild("Membrane")
		local sizes, last = {}, nil
		ana:OnFrame(function()
			if #drawn(container, "Membrane") > 0 then
				table.insert(sizes, membrane.Size.Y)
				last = seen(ana, membrane)
			end
		end)
		local eater = play.colony(server, beto).Pieces[1]
		play.move(server, carla, eater.X + 20, eater.Z)
		engine:Run(1)
		check.equal(#drawn(container), 0, "it is still there")
		for index = #sizes - 5, #sizes do
			check.that(sizes[index] < sizes[index - 1], "it does not shrink")
		end
		check.that(sizes[#sizes] < sizes[1] * 0.3, "it disappears all of a sudden")
		check.near(last, 0, 10, "where it disappears")
		checkQuiet(engine)
	end)

	test("the camera follows a group without jumps and keeps all of it on screen", function()
		local engine, server, ana = start({ Pellets = 0 }, { {} })
		play.join(engine, ana)
		play.put(server, ana, { 0, 0, 800 })
		engine:Run(3)
		local before = ana.Camera.CFrame.Position
		local fastest, outside = 0, 0
		ana:OnFrame(function(dt: number)
			local eye = ana.Camera.CFrame.Position
			fastest = math.max(fastest, (Vector2.new(eye.X, eye.Z) - Vector2.new(before.X, before.Z)).Magnitude / dt)
			before = eye
			local halfHeight = (eye.Y - 50) * math.tan(math.rad(ana.Camera.FieldOfView / 2))
			local halfWidth = halfHeight * 16 / 9
			for _, cell in world(ana).OwnCells do
				outside = math.max(
					outside,
					math.abs(cell.X - eye.X) + cell.Radius - halfWidth,
					math.abs(cell.Z - eye.Z) + cell.Radius - halfHeight
				)
			end
		end)
		play.point(ana, 90)
		for _ = 1, 3 do
			ana:Press(KeyCode.Space)
			engine:Run(1.5)
		end
		engine:Run(3)
		check.that(fastest < 110, `the camera went at {fastest} studs per second`)
		check.equal(outside, 0, "studs of the group out of the screen")
		checkQuiet(engine)
	end)
end
