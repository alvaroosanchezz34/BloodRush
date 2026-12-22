--[[
	What players wear besides the skin: hats, trails, bursts and the colours that change with
	time. Each one of them is put on and looked at.
]]

local roblox = require("@lune/roblox")

local Engine = require("../harness/Engine")
local check = require("../harness/check")
local play = require("../harness/play")

local checkQuiet, drawn, seen, start, view = play.quiet, play.drawn, play.seen, play.start, play.view

return function(test)
	local sandbox = Engine.new():Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local tone = sandbox:Require("Client/View/tone")

	local function folder(client: any, name: string): any
		return client.Game:GetService("Workspace"):FindFirstChild(name)
	end

	local function heights(parts: { any }): (number, number)
		local lowest, highest = math.huge, -math.huge
		for _, part in parts do
			lowest = math.min(lowest, part.CFrame.Position.Y)
			highest = math.max(highest, part.CFrame.Position.Y)
		end
		return lowest, highest
	end

	-- The colours of a list of shapes, over a base colour, in any order.
	local function colorsOf(shapes: { any }, base: any): { [string]: number }
		local colors = {}
		for _, shape in shapes do
			local name = tostring(shape.Color or tone(base, shape.Tone))
			colors[name] = (colors[name] or 0) + 1
		end
		return colors
	end

	-- Drawings ------------------------------------------------------------------------

	-- The outline of a shape, as a list of { x, z }.
	local function outline(shape: any): { { number } }
		local points = {}
		if shape.Round then
			for index = 1, 24 do
				local angle = index * math.pi / 12
				table.insert(points, {
					shape.X + shape.Width / 2 * math.cos(angle),
					shape.Z + shape.Width / 2 * math.sin(angle),
				})
			end
			return points
		end
		local sin, cos = math.sin(math.rad(shape.Angle)), math.cos(math.rad(shape.Angle))
		for _, corner in { { -1, -1 }, { 1, -1 }, { 1, 1 }, { -1, 1 } } do
			local x, z = corner[1] * shape.Width / 2, corner[2] * shape.Length / 2
			table.insert(points, { shape.X + x * cos - z * sin, shape.Z + x * sin + z * cos })
		end
		return points
	end

	-- How deep two shapes get into each other: the least that one would have to move.
	local function overlap(a: any, b: any): number
		local one, two = outline(a), outline(b)
		local least = math.huge
		for _, points in { one, two } do
			for index, point in points do
				local following = points[index % #points + 1]
				local x, z = following[2] - point[2], point[1] - following[1]
				local length = math.sqrt(x * x + z * z)
				local function range(list: { { number } }): (number, number)
					local low, high = math.huge, -math.huge
					for _, each in list do
						local along = (each[1] * x + each[2] * z) / length
						low, high = math.min(low, along), math.max(high, along)
					end
					return low, high
				end
				local lowA, highA = range(one)
				local lowB, highB = range(two)
				least = math.min(least, highA - lowB, highB - lowA)
			end
		end
		return least
	end

	test("shapes of different colours never share a height where they meet", function()
		local flickering = {}
		local function look(name: string, shapes: { any })
			for index, a in shapes do
				for other = index + 1, #shapes do
					local b = shapes[other]
					local isSame = a.Tone == b.Tone and a.Color == b.Color
					if a.Layer == b.Layer and not isSame and overlap(a, b) > 0.012 then
						table.insert(flickering, `{name}: {index} and {other} by {overlap(a, b)}`)
					end
				end
			end
		end
		-- The check itself: two discs that meet, and two boxes that do not.
		local function box(x: number, angle: number): any
			return { Round = false, X = x, Z = 0, Width = 1, Length = 1, Angle = angle, Tone = x, Layer = 1 }
		end
		check.that(overlap(box(0, 0), box(0.9, 0)) > 0.09)
		check.that(overlap(box(0, 0), box(1.1, 0)) < 0)
		check.that(overlap(box(0, 0), box(1.1, 45)) > 0.09, "a turned box is wider")
		for _, skin in Config.Skins do
			look(skin.Id, skin.Shapes)
		end
		for _, hat in Config.Hats do
			look(hat.Id, hat.Shapes)
		end
		for name, glyph in Config.Glyphs do
			look(name, glyph)
		end
		check.equal(table.concat(flickering, "\n"), "")
	end)

	-- Hats ------------------------------------------------------------------------------

	test("every hat is on the head of the biggest cell, with its colours, and never hides much", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 70, 500 }) -- the crown would take the place of the hat
		play.put(server, beto, { 0, 0, 300 }, { 40, 0, 60 })
		play.stop(ana)
		play.stop(beto)
		ana:Require("Client/Controllers/ProfileController"):Choose("Quality", 1) -- one part per shape
		engine:Run(1)
		for index, hat in Config.Hats do
			play.wear(server, beto, { Hat = index })
			engine:Run(0.2)
			local container = view(ana, "Player2")
			local parts = drawn(container, "Hat")
			check.equal(#parts, #hat.Shapes, `shapes of {hat.Id}`)
			check.equal(#drawn(folder(ana, "Cells"), "Hat"), #hat.Shapes, `{hat.Id} on the small cell too`)
			local wanted = colorsOf(hat.Shapes, roblox.Color3.new(1, 1, 1))
			for _, part in parts do
				local name = tostring(part.Color)
				wanted[name] = (wanted[name] or 0) - 1
			end
			for name, left in wanted do
				check.equal(left, 0, `{hat.Id}: shapes of {name}`)
			end

			-- On the upper edge: it goes neither down to the name nor far away.
			local membrane = drawn(container, "Membrane")[1]
			local centerX, centerZ, scale = seen(ana, membrane)
			local radius = membrane.Size.Y / 2 * scale
			local _, top = heights({ membrane })
			local isSeen = false
			for _, part in parts do
				local x, z = seen(ana, part)
				check.that(z < centerZ - radius * 0.3, `{hat.Id} covers the middle of the cell`)
				check.that(
					math.abs(x - centerX) < radius * 1.3 and z > centerZ - radius * 2.2,
					`{hat.Id} is too far from the cell`
				)
				-- Ears, for instance, are behind the head.
				isSeen = isSeen or part.CFrame.Position.Y > top or z < centerZ - radius
			end
			check.that(isSeen, `{hat.Id} is under the cell`)
		end
		-- And it can be taken off.
		play.wear(server, beto, { Hat = 0 })
		engine:Run(0.2)
		check.equal(#drawn(folder(ana, "Cells"), "Hat"), 0)
		checkQuiet(engine)
	end)

	test("the king wears the crown instead of the hat, and a tiny cell wears nothing", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.wear(server, beto, { Hat = 1 })
		play.put(server, ana, { 0, 60, 150 })
		play.put(server, beto, { 0, 0, 200 })
		engine:Run(1.5)
		check.that(#drawn(view(ana, "Player2"), "Hat") > 0, "no hat")
		check.equal(#drawn(view(ana, "Player2"), "Crown"), 0)
		play.put(server, beto, { 0, 0, 900 })
		engine:Run(2)
		check.that(#drawn(view(ana, "Player2"), "Crown") > 0, "no crown")
		check.equal(#drawn(view(ana, "Player2"), "Hat"), 0, "both at once")

		-- Somebody huge sees the rest very small.
		play.put(server, beto, { 0, 0, 30 })
		play.put(server, ana, { 0, 200, 9000 })
		engine:Run(3)
		check.that(view(ana, "Player2"), "Beto is not on the screen")
		check.equal(#drawn(view(ana, "Player2"), "Hat"), 0, "a hat that nobody can see")
		checkQuiet(engine)
	end)

	-- Trails ----------------------------------------------------------------------------

	test("every trail falls behind its cell, under all of them, and disappears", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 60, 120 })
		play.put(server, beto, { -200, 0, 200 })
		play.stop(ana)
		play.point(beto, 0) -- to the right
		engine:Run(1)
		local trails = folder(ana, "Trails")
		check.equal(#drawn(trails), 0, "marks without a trail")
		for index, trail in Config.Trails do
			play.wear(server, beto, { Trail = index })
			play.move(server, beto, -60, 0)
			play.move(server, ana, 0, 60)
			engine:Run(1.4)
			local marks = drawn(trails, "Mark")
			local glyph = Config.Glyphs[trail.Glyph]
			check.that(#marks >= 2 * #glyph, `{trail.Id} leaves {#marks} shapes`)
			local own = play.world(ana)
			local cell: any = nil
			for _, each in own.Cells do
				if each.Contender.Name == "Player2" then
					cell = each
				end
			end
			local _, highest = heights(marks)
			local lowest = heights(drawn(folder(ana, "Cells"), "Membrane"))
			check.that(highest < lowest, `{trail.Id} is over a cell`)
			local wanted = {}
			local inks = if #trail.Colors > 0 then trail.Colors else { play.tint(server, ana, beto) }
			for _, ink in inks do
				for name in colorsOf(glyph, ink) do
					wanted[name] = true
				end
			end
			for _, mark in marks do
				local x, z = seen(ana, mark)
				check.that(x < cell.X + cell.Radius * 0.5, `{trail.Id} is in front of the cell`)
				check.that(math.abs(z - cell.Z) < cell.Radius * 1.6, `{trail.Id} is too far to one side`)
				check.that(wanted[tostring(mark.Color)], `{trail.Id} with a colour that is not its own`)
			end
		end
		-- Whoever is still leaves nothing, and what was left goes away.
		play.stop(beto)
		engine:Run(4)
		check.equal(#drawn(trails), 0, "marks that stay")
		-- And neither does somebody who hardly moves.
		play.wear(server, ana, { Trail = 1 })
		local before = play.colony(server, ana).Pieces[1].X
		for _ = 1, 40 do
			local cell = play.colony(server, ana).Pieces[1]
			play.aim(ana, cell.X + cell.Radius * 0.35, cell.Z)
			engine:Run(0.1)
			check.equal(#drawn(trails), 0, "marks of somebody who hardly moves")
		end
		check.between(play.colony(server, ana).Pieces[1].X - before, 5, 15, "studs in four seconds")
		checkQuiet(engine)
	end)

	-- Bursts ----------------------------------------------------------------------------

	test("every burst flies out over the cells when somebody is absorbed, and goes away", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.stop(ana)
		local effects = folder(ana, "Effects")
		play.put(server, ana, { 0, 0, 900 })
		engine:Run(3) -- the crown has its own splash
		for index, burst in Config.Bursts do
			if play.colony(server, beto) == nil then
				play.join(engine, beto)
			end
			play.wear(server, ana, { Burst = index })
			play.put(server, ana, { 0, 0, 900 })
			play.put(server, beto, { 60, 0, 300 })
			play.stop(beto)
			engine:Run(0.8)
			play.move(server, beto, 6, 0)
			engine:Run(0.35)
			check.equal(play.colony(server, beto), nil, "nobody has been absorbed")
			local marks = drawn(effects, "Mark")
			local glyph = Config.Glyphs[burst.Glyph]
			check.that(#marks >= 5 * #glyph, `{burst.Id} has {#marks} shapes`)
			check.equal(#drawn(effects, "Drop"), 0, `{burst.Id} and the usual splash together`)
			local lowest = heights(marks)
			local _, highest = heights(drawn(folder(ana, "Cells"), "Membrane"))
			check.that(lowest > highest, `{burst.Id} is under the cells`)
			-- One ring for each colour, besides the usual one of who absorbs.
			check.that(#drawn(effects, "Ripple") > math.min(#burst.Rings, 1), `rings of {burst.Id}`)
			engine:Run(burst.Seconds * 1.2 + 0.8)
			check.equal(#drawn(effects), 0, `{burst.Id} stays`)
		end
		checkQuiet(engine)
	end)

	-- Paints ----------------------------------------------------------------------------

	test("the paints that change with time do it slowly, and only them", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 60, 300 })
		play.put(server, beto, { 0, 0, 300 })
		engine:Run(1)
		local cycling = 0
		for index, paint in Config.Paints do
			play.wear(server, beto, { Skin = 1, Paint = index })
			engine:Run(0.2)
			local body = drawn(view(ana, "Player2"), "Body")[1]
			local colors, worst, before = {}, 0, nil
			local seconds = if paint.Cycle then paint.CycleSeconds else 0.5
			for _ = 1, math.ceil(seconds / 0.1) do
				engine:Run(0.1)
				local color = body.Color
				colors[tostring(color)] = true
				if before then
					worst = math.max(
						worst,
						math.abs(color.R - before.R) + math.abs(color.G - before.G) + math.abs(color.B - before.B)
					)
				end
				before = color
			end
			if paint.Cycle then
				cycling += 1
				check.that(play.count(colors) >= 6, `{paint.Id} has {play.count(colors)} colours`)
				-- No flashes: they bother, and can be dangerous for some people.
				check.that(worst < 0.5, `{paint.Id} jumps {worst} at once`)
			else
				check.equal(play.count(colors), 1, `colours of {paint.Id}`)
				check.equal(body.Color, paint.Color, paint.Id)
			end
		end
		check.that(cycling > 0, "none of them changes")
		checkQuiet(engine)
	end)

	-- All together ------------------------------------------------------------------------

	test("changing clothes again and again does not leave parts behind", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 60, 300 })
		play.put(server, beto, { -100, 0, 300 })
		play.steerInCircles(beto, 90)
		local function change()
			for index = 1, 24 do
				play.wear(server, beto, {
					Skin = index % #Config.Skins + 1,
					Hat = index % #Config.Hats + 1,
					Trail = index % #Config.Trails + 1,
					Paint = index % #Config.Paints + 1,
				})
				engine:Run(0.25)
			end
		end
		local function count(): number
			local parts = 0
			for _, instance in ana.Game:GetService("Workspace"):GetDescendants() do
				parts += if instance:IsA("BasePart") then 1 else 0
			end
			return parts
		end
		change()
		local first = count()
		change()
		change()
		check.that(count() < first * 1.05, `the parts went from {first} to {count()}`)
		checkQuiet(engine)
	end)

	test("in another arena there is nothing left of what was flying", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.join(engine, ana, beto)
		play.wear(server, ana, { Burst = #Config.Bursts, Trail = 2 })
		play.put(server, ana, { 0, 0, 900 })
		play.put(server, beto, { 0, 70, 300 })
		play.point(ana, 0)
		engine:Run(1.5)
		local piece = play.colony(server, ana).Pieces[1]
		play.move(server, beto, piece.X + 6, piece.Z)
		engine:Run(0.4)
		check.that(#drawn(folder(ana, "Effects"), "Mark") > 0, "no burst")
		check.that(#drawn(folder(ana, "Trails")) > 0, "no trail")
		play.world(ana):RequestArena(2)
		repeat
			engine:Run(1 / 60)
		until play.world(ana).Arena == 2
		engine:Run(1 / 60)
		check.equal(#drawn(folder(ana, "Effects"), "Mark"), 0, "marks of the burst")
		check.equal(#drawn(folder(ana, "Trails")), 0, "marks of the trail")
		checkQuiet(engine)
	end)
end
