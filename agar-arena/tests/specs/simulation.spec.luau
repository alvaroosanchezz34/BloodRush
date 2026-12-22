--[[
	The rules that server and clients share: how cells move, divide, throw mass and join,
	what the whirlpools do to them, what changes from one mode to another and how much a
	player sees.
]]

local Engine = require("../harness/Engine")
local check = require("../harness/check")

return function(test)
	local sandbox = Engine.new({ Hazards = false }):Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local Body = sandbox:Require("Shared/Simulation/Body")
	local CellMath = sandbox:Require("Shared/Simulation/CellMath")
	local Ground = sandbox:Require("Shared/Simulation/Ground")
	local Intent = sandbox:Require("Shared/Simulation/Intent")
	local Sight = sandbox:Require("Shared/Simulation/Sight")

	local CELL = Config.Cell
	local RADIUS = Config.Arena.Radius
	local RATE = Config.Net.TickRate
	local MAX_PIECES = Config.Modes[1].MaxPieces
	local CLASSIC = Ground.new(1)

	-- The position of a mode in Config.Modes.
	local function modeOf(id: string): number
		for index, mode in Config.Modes do
			if mode.Id == id then
				return index
			end
		end
		error(`there is no mode {id}`)
	end

	-- Every cell is { x, z, mass, tick from which it can join }.
	local function body(...: { number }): any
		local group = Body.new()
		for _, place in { ... } do
			Body.add(group, place[1], place[2], place[3], place[4] or 0)
		end
		return group
	end

	-- Advances `ticks` ticks towards (x, z) from tick `from`. The actions are done once. In
	-- the first mode, unless the ground of another one is given.
	local function run(
		group: any,
		from: number,
		ticks: number,
		x: number,
		z: number,
		actions: number?,
		observer: any?,
		ground: any?
	)
		for tick = from + 1, from + ticks do
			local intent = { X = x, Z = z, Actions = if tick == from + 1 then actions or 0 else 0 }
			Body.step(group, tick, intent, ground or CLASSIC, observer)
		end
	end

	local function speed(piece: any): number
		return math.sqrt(piece.VX ^ 2 + piece.VZ ^ 2)
	end
	-- Distance from the centre of the arena to the farthest point of the cell.
	local function reach(piece: any): number
		return math.sqrt(piece.X ^ 2 + piece.Z ^ 2) + piece.Radius
	end
	local function gap(a: any, b: any): number
		return math.sqrt((a.X - b.X) ^ 2 + (a.Z - b.Z) ^ 2)
	end
	local function total(group: any): number
		return (select(3, Body.center(group)))
	end

	-- Moving

	test("bigger cells are slower, down to the minimum speed", function()
		check.near(CellMath.maxSpeed(CELL.StartMass), CELL.BaseSpeed, 1e-9)
		local previous = math.huge
		for mass = CELL.StartMass, CELL.MaxMass, 100 do
			local current = CellMath.maxSpeed(mass)
			check.that(current <= previous and current >= CELL.MinSpeed, `speed at mass {mass}`)
			previous = current
		end
	end)

	test("the area of a cell is proportional to its mass", function()
		check.near((CellMath.radius(400) / CellMath.radius(100)) ^ 2, 4, 1e-9)
		check.near(CellMath.mass(CellMath.radius(750)), 750, 1e-9)
	end)

	test("a cell reaches its top speed quickly and never exceeds it", function()
		local group = body({ 0, 0, 20 })
		local piece = group.Pieces[1]
		for tick = 1, 60 do
			run(group, tick - 1, 1, 500, 0)
			check.that(speed(piece) <= CELL.BaseSpeed + 1e-9, `too fast at tick {tick}`)
			if tick == 10 then
				check.that(speed(piece) > 0.9 * CELL.BaseSpeed, "still slow after a third of a second")
			end
		end
	end)

	test("a cell stops where its player points, without shaking", function()
		for _, mass in { 20, 300, 5000 } do
			local group = body({ -100, 0, mass })
			local piece = group.Pieces[1]
			run(group, 0, 40 * RATE, 100, 0)
			check.that(math.abs(piece.X - 100) <= CELL.Deadzone * piece.Radius + 0.5, `it stopped at {piece.X}`)
			check.near(speed(piece), 0, 0.15, `speed of a cell of {mass}`)
		end
	end)

	test("a place that is close makes the cell go slowly", function()
		local group = body({ 0, 0, 20 })
		local piece = group.Pieces[1]
		local half = (CELL.Deadzone + CELL.FullSpeed) / 2 * piece.Radius
		for tick = 1, 60 do
			run(group, tick - 1, 1, 0, piece.Z + half)
		end
		check.near(piece.VZ, CELL.BaseSpeed / 2, 0.01)
	end)

	test("no cell can leave the arena, whatever its size and direction", function()
		for _, mass in { CELL.StartMass, 500, CELL.MaxMass } do
			for degrees = 0, 350, 10 do
				local group = body({ 0, 0, mass })
				local piece = group.Pieces[1]
				local x, z = math.cos(math.rad(degrees)), math.sin(math.rad(degrees))
				for tick = 1, 2100 do
					Body.step(group, tick, { X = 1200 * x, Z = 1200 * z, Actions = 0 }, CLASSIC)
					check.that(reach(piece) <= RADIUS + 1e-6, `mass {mass} left the arena`)
				end
				check.near(reach(piece), RADIUS, 0.01, `mass {mass} at the border`)
			end
		end
	end)

	test("a cell slides along the border instead of sticking to it", function()
		local group = body({ RADIUS - CellMath.radius(20), 0, 20 })
		run(group, 0, 30, RADIUS + 400, 400)
		local piece = group.Pieces[1]
		check.that(piece.Z > 15, `only advanced {piece.Z} studs along the border`)
		-- It has no speed left against the border, so it comes back as soon as it wants to.
		check.near((piece.VX * piece.X + piece.VZ * piece.Z) / reach(piece), 0, 0.5, "speed outwards")
		run(group, 30, 6, 0, piece.Z)
		check.that(reach(piece) < RADIUS - 3, "it stays at the border")
	end)

	test("a cell that grows next to the border is pushed inside", function()
		local group = body({ RADIUS - CellMath.radius(20), 0, 20 })
		Body.setMass(group.Pieces[1], 2000)
		run(group, 0, 1, RADIUS, 0)
		check.near(reach(group.Pieces[1]), RADIUS, 1e-6)
	end)

	test("a big cell loses mass little by little and a new one never does", function()
		local big, new = body({ 0, 0, CELL.StartMass + 1000 }), body({ 0, 0, CELL.StartMass })
		run(big, 0, 60 * RATE, 0, 0)
		run(new, 0, 60 * RATE, 0, 0)
		local expected = 1000 * math.exp(-CELL.DecayRate * 60)
		check.near(big.Pieces[1].Mass - CELL.StartMass, expected, 0.1, "what is left after a minute")
		check.equal(new.Pieces[1].Mass, CELL.StartMass)
		check.equal(big.Pieces[1].Radius, CellMath.radius(big.Pieces[1].Mass))
	end)

	-- Dividing and joining

	test("a cell divides in two halves and launches one of them forwards", function()
		for _, mass in { 40, 300, 3000 } do
			local group = body({ 0, 0, mass })
			run(group, 0, 1, 0, 500, Intent.SPLIT)
			check.equal(#group.Pieces, 2, "cells")
			check.near(group.Pieces[1].Mass, group.Pieces[2].Mass, 1e-9, "halves")
			check.near(total(group), mass, mass * 1e-4, "total mass")
			check.that(group.Pieces[1].Slot ~= group.Pieces[2].Slot, "both have the same slot")
			run(group, 1, 2 * RATE, 0, 500)
			local stayed, launched = group.Pieces[1], group.Pieces[2]
			local wanted = CellMath.launchDistance(launched.Radius)
			check.between(launched.Z - stayed.Z, 0.55 * wanted, 1.05 * wanted, `distance between halves of {mass}`)
			check.near(launched.X, 0, 1e-6, "it goes straight")
		end
	end)

	test("only what is big enough divides, and never into too many cells", function()
		local small = body({ 0, 0, CELL.Split.MinMass - 0.1 })
		run(small, 0, 1, 0, 500, Intent.SPLIT)
		check.equal(#small.Pieces, 1)

		local group = body({ 0, 0, 5000 })
		local counts = {}
		for tick = 1, 5 do
			run(group, tick - 1, 1, 500, 0, Intent.SPLIT)
			table.insert(counts, #group.Pieces)
		end
		check.equal(table.concat(counts, " "), `2 4 8 {MAX_PIECES} {MAX_PIECES}`)
		local slots = {}
		for _, piece in group.Pieces do
			check.equal(slots[piece.Slot], nil, "a slot used twice")
			slots[piece.Slot] = true
		end
	end)

	test("when there is not room for all, the biggest cells divide", function()
		local places = {}
		for index = 1, MAX_PIECES - 1 do
			places[index] = { index * 60 - 240, 0, 100 + index, 1e6 }
		end
		local group = body(table.unpack(places))
		run(group, 0, 1, 0, 500, Intent.SPLIT)
		check.equal(#group.Pieces, MAX_PIECES)
		local least = math.huge
		for _, piece in group.Pieces do
			least = math.min(least, piece.Mass)
		end
		check.near(least, (100 + MAX_PIECES - 1) / 2, 0.05, "half of the biggest one")
	end)

	test("each half gets the same slot although the masses are not exactly the same", function()
		-- The client may not know yet about something that one of them has just eaten.
		local function slotsWith(mass: number): string
			local group = body({ -100, 0, 200, 1e6 }, { 100, 0, mass, 1e6 })
			run(group, 0, 1, 0, 500, Intent.SPLIT)
			local places = {}
			for _, piece in group.Pieces do
				table.insert(places, `{piece.Slot}:{if piece.X < 0 then "left" else "right"}`)
			end
			table.sort(places)
			return table.concat(places, " ")
		end
		check.equal(slotsWith(199), slotsWith(201))
	end)

	test("when two cells of the same player collide, the lighter one moves more", function()
		local group = body({ 0, 0, 900, 1e6 }, { 20, 0, 100, 1e6 })
		local alone = body({ 0, 0, 900, 1e6 })
		run(group, 0, 5, 0, 0)
		run(alone, 0, 5, 0, 0)
		local heavy = math.abs(group.Pieces[1].X - alone.Pieces[1].X)
		local light = math.abs(group.Pieces[2].X - 20)
		check.that(light > 4 * heavy, `the heavy one has moved {heavy} studs and the light one {light}`)
	end)

	test("the cells of a player do not overlap until they can join, and then they do", function()
		local group = body({ 0, 0, 200 })
		run(group, 0, 1, 300, 5, Intent.SPLIT)
		run(group, 1, 1, 300, 30, Intent.SPLIT)
		check.equal(#group.Pieces, 4)
		local ready = 0
		for _, piece in group.Pieces do
			ready = math.max(ready, piece.MergeTick)
		end
		check.near(ready / RATE, CELL.Merge.Seconds + CELL.Merge.SecondsPerRadius * CellMath.radius(50), 0.6, "seconds")
		for tick = 3, ready - 1 do
			-- Everybody to the same place, so that they keep pressing against each other.
			run(group, tick - 1, 1, 100, 3)
			check.equal(#group.Pieces, 4, `cells at tick {tick}`)
			if tick > 6 * RATE then
				for first = 1, 4 do
					for second = first + 1, 4 do
						local a, b = group.Pieces[first], group.Pieces[second]
						local overlap = a.Radius + b.Radius - gap(a, b)
						check.that(overlap < 0.15 * a.Radius, `two cells overlap {overlap} studs`)
					end
				end
			end
		end
		local joined = {}
		run(group, ready - 1, 5 * RATE, 100, 0, 0, {
			Thrown = function() end,
			Drained = function() end,
			Joined = function(piece: any, into: any)
				table.insert(joined, `{piece.Slot}>{into.Slot}`)
				check.that(piece.Mass <= into.Mass, "the big one joined the small one")
			end,
		})
		check.equal(#group.Pieces, 1, "cells in the end")
		check.equal(#joined, 3, "times that something was said about joining")
		check.near(total(group), CELL.StartMass + 180, 6, "mass in the end")
	end)

	test("a cell that lands on another of the same player moves aside smoothly", function()
		local group = body({ 0, 0, 400, 1e6 }, { 3, 1, 400, 1e6 })
		local a, b = group.Pieces[1], group.Pieces[2]
		for tick = 1, RATE do
			local before = gap(a, b)
			run(group, tick - 1, 1, 0, 900)
			local step = gap(a, b) - before
			check.that(step <= CELL.Merge.PushSpeed / RATE + 0.1, `they separate {step} studs in one tick`)
		end
		check.that(gap(a, b) > 0.95 * (a.Radius + b.Radius), "they still overlap after a second")
	end)

	test("cells that can join get closer even when their player does not help", function()
		local group = body({ -15, 0, 100 }, { 15, 0, 100 })
		run(group, 0, 1, 0, 400)
		local before = gap(group.Pieces[1], group.Pieces[2])
		for tick = 2, 40 do
			-- Each one goes forwards at the same speed.
			run(group, tick - 1, 1, 0, 400)
		end
		check.that(gap(group.Pieces[1], group.Pieces[2]) < before - 6, "they are not getting closer")
	end)

	-- Throwing

	test("throwing costs mass, lands ahead and has a rhythm", function()
		local throws = {}
		local observer = {
			Joined = function() end,
			Drained = function() end,
			Thrown = function(piece: any, fromX: number, fromZ: number, x: number, z: number)
				table.insert(throws, { Slot = piece.Slot, FromX = fromX, FromZ = fromZ, X = x, Z = z })
			end,
		}
		local group = body({ 0, 0, 100 })
		local radius = group.Pieces[1].Radius
		for tick = 1, 9 do
			Body.step(group, tick, { X = 300, Z = 0, Actions = Intent.THROW }, CLASSIC, observer)
		end
		check.equal(#throws, 1 + math.floor(8 / CELL.Throw.CooldownTicks), "throws in 9 ticks")
		check.near(group.Pieces[1].Mass, 100 - #throws * CELL.Throw.Cost, 0.1)
		check.near(throws[1].FromX, radius, 1e-9, "it leaves from the edge")
		check.near(throws[1].X, radius + CELL.Throw.Distance, 1e-9)
		check.near(throws[1].Z, 0, 1e-9)

		-- Every cell that can, at once; and nothing lands outside.
		table.clear(throws)
		local edge = RADIUS - 20
		local several = body({ edge, 0, 60 }, { edge - 60, 0, CELL.Throw.MinMass - 0.1 }, { edge - 120, 0, 60 })
		Body.step(several, 1, { X = RADIUS + 300, Z = 0, Actions = Intent.THROW }, CLASSIC, observer)
		check.equal(#throws, 2, "cells that throw")
		for _, throw in throws do
			check.that(math.sqrt(throw.X ^ 2 + throw.Z ^ 2) <= RADIUS - Config.Food.BorderMargin + 1e-9, "outside")
		end
	end)

	test("nobody becomes smaller than a new cell by throwing or dividing", function()
		local group = body({ 0, 0, 90 })
		for tick = 1, 400 do
			local actions = Intent.THROW + (if tick % 7 == 0 then Intent.SPLIT else 0)
			Body.step(group, tick, { X = 0, Z = 300, Actions = actions }, CLASSIC)
			for _, piece in group.Pieces do
				check.that(piece.Mass >= CELL.StartMass - 1e-9, `a cell of {piece.Mass}`)
			end
		end
	end)

	-- The same on both sides

	test("the same intents always give exactly the same result, in every mode", function()
		for mode, rules in Config.Modes do
			local engine = Engine.new({ Seed = 5 })
			-- Each side has a ground of its own, that starts to close at the same time.
			local here, there = Ground.new(mode), Ground.new(mode)
			here.CloseTick, there.CloseTick = 200, 200
			local client, server = body({ 10, 20, 900 }), body({ 10, 20, 900 })
			local copy = Body.new()
			for tick = 1, 900 do
				local random = engine:Random()
				local intent = {
					X = math.cos(tick / 40) * 400,
					Z = math.sin(tick / 25) * 400,
					Actions = (if random < 0.02 then Intent.SPLIT else 0) + (if random > 0.7 then Intent.THROW else 0),
				}
				Body.step(server, tick, intent, here)
				Body.copy(client, copy) -- the client starts again from a copy all the time
				Body.step(copy, tick, intent, there)
				client, copy = copy, client
			end
			check.equal(#client.Pieces, #server.Pieces, `cells in {rules.Id}`)
			for index, piece in server.Pieces do
				for key, value in piece do
					check.equal(client.Pieces[index][key], value, `{key} in {rules.Id}`)
				end
			end
		end
	end)

	test("a copy has nothing left of what it was before", function()
		local from, to = body({ 1, 2, 30 }), body({ 5, 5, 50 }, { 6, 6, 60 }, { 7, 7, 70 })
		Body.copy(from, to)
		check.equal(#to.Pieces, 1)
		check.equal(to.NextSlot, from.NextSlot)
		check.that(to.Pieces[1] ~= from.Pieces[1], "they share a table")
	end)

	-- The rules of each mode

	test("each mode has its own speed, its own cells, its own wait to join and its own hunger", function()
		for mode, rules in Config.Modes do
			local ground = Ground.new(mode)
			local fast = body({ 0, 0, 200 })
			run(fast, 0, 60, 900, 0, 0, nil, ground)
			check.near(speed(fast.Pieces[1]), CellMath.maxSpeed(200) * rules.Speed, 0.2, `speed in {rules.Id}`)

			local group = body({ 0, 0, 9000 })
			for tick = 1, 6 do
				run(group, tick - 1, 1, 500, 0, Intent.SPLIT, nil, ground)
			end
			check.equal(#group.Pieces, rules.MaxPieces, `cells in {rules.Id}`)

			local pair = body({ 0, 0, 200 })
			run(pair, 0, 1, 300, 0, Intent.SPLIT, nil, ground)
			local seconds = CELL.Merge.Seconds + CELL.Merge.SecondsPerRadius * CellMath.radius(100)
			local waited = (pair.Pieces[1].MergeTick - 1) / RATE
			check.near(waited, seconds * rules.Merge, 0.02, `wait to join in {rules.Id}`)

			local big = body({ 0, 0, CELL.StartMass + 1000 })
			run(big, 0, 10 * RATE, 0, 0, 0, nil, ground)
			local lost = CELL.StartMass + 1000 - big.Pieces[1].Mass
			local rate = CELL.DecayRate * rules.Decay
			check.near(lost, 1000 * (1 - math.exp(-rate * 10)), 0.5, `mass lost in {rules.Id}`)
		end
	end)

	test("each arena ends where its mode says", function()
		for mode, rules in Config.Modes do
			local ground = Ground.new(mode)
			local group = body({ 0, 0, 100 })
			local throws = {}
			run(group, 0, 40 * RATE, 2000, 300, 0, nil, ground)
			check.near(reach(group.Pieces[1]), rules.Radius, 0.01, `border of {rules.Id}`)
			Body.step(group, 40 * RATE + 1, { X = 2000, Z = 300, Actions = Intent.THROW }, ground, {
				Joined = function() end,
				Drained = function() end,
				Thrown = function(_piece: any, _fromX: number, _fromZ: number, x: number, z: number)
					table.insert(throws, math.sqrt(x * x + z * z))
				end,
			})
			check.equal(#throws, 1, `throws in {rules.Id}`)
			check.near(throws[1], rules.Radius - Config.Food.BorderMargin, 1e-6, `it lands inside {rules.Id}`)
		end
	end)

	test("only an arena that has to closes, little by little and until the end that it has", function()
		for mode, rules in Config.Modes do
			local ground = Ground.new(mode)
			check.equal(ground:RadiusAt(1e6), rules.Radius, `{rules.Id} before anybody says that it closes`)
			ground.CloseTick = 1000
			local closing = rules.Round and rules.Round.Closing
			if closing == nil then
				check.equal(ground:RadiusAt(1e6), rules.Radius, `{rules.Id}, that never closes`)
				continue
			end
			check.equal(ground:RadiusAt(1000), rules.Radius, "when it starts")
			local halfway = 1000 + closing.Seconds * RATE / 2
			check.near(ground:RadiusAt(halfway), (rules.Radius + closing.Radius) / 2, 1e-9, "half of the time")
			local last = rules.Radius
			for tick = 1001, 1000 + closing.Seconds * RATE do
				local radius = ground:RadiusAt(tick)
				check.that(radius < last, `it does not close at tick {tick}`)
				last = radius
			end
			check.near(last, closing.Radius, 1e-9, "at the end")
			check.equal(ground:RadiusAt(1e7), closing.Radius, "a long time after")
		end
	end)

	test("a border that closes takes with it whoever is next to it", function()
		local mode = modeOf("LastCell")
		local rules = Config.Modes[mode]
		local ground = Ground.new(mode)
		ground.CloseTick = 0
		local radius = CellMath.radius(400)
		local group = body({ rules.Radius - radius, 0, 400 })
		local still = { X = rules.Radius - radius, Z = 0, Actions = 0 }
		for tick = 1, rules.Round.Closing.Seconds * RATE + 60 do
			Body.step(group, tick, still, ground)
			check.that(reach(group.Pieces[1]) <= ground:RadiusAt(tick) + 1e-6, `outside at tick {tick}`)
		end
		check.near(reach(group.Pieces[1]), rules.Round.Closing.Radius, 1e-6, "where it ends")

		-- What is thrown over it lands inside, also where the client draws it.
		local halfway = math.round(rules.Round.Closing.Seconds * RATE / 2)
		local edge = ground:RadiusAt(halfway)
		local thrower, landed = body({ edge - 20, 0, 400 }), 0
		Body.step(thrower, halfway, { X = 2 * edge, Z = 0, Actions = Intent.THROW }, ground, {
			Joined = function() end,
			Drained = function() end,
			Thrown = function(_piece: any, _fromX: number, _fromZ: number, x: number, z: number)
				landed = math.sqrt(x * x + z * z)
			end,
		})
		check.near(landed, edge - Config.Food.BorderMargin, 1e-6, "where the mass lands")
	end)

	-- Sight

	test("the view grows with the cells, less than the cells themselves", function()
		local function viewOf(...: number): number
			local cells = {}
			for index, mass in { ... } do
				cells[index] = { X = 0, Z = 0, Radius = CellMath.radius(mass) }
			end
			return (select(3, Sight.of(cells)))
		end
		check.near(viewOf(CELL.StartMass), Config.Camera.BaseViewHeight, 1e-9)
		local previousView, previousShare = 0, 0
		for mass = CELL.StartMass, CELL.MaxMass, 100 do
			local radius, view = CellMath.radius(mass), viewOf(mass)
			check.that(view > previousView, "the view shrinks")
			check.that(radius / view > previousShare, "a bigger cell looks smaller")
			previousView, previousShare = view, radius / view
		end
		check.that(previousShare < 0.25, `the biggest cell fills {previousShare} of the screen height`)
		check.that(viewOf(200, 200) > viewOf(400), "dividing does not show more")
		check.equal(viewOf(), Config.Camera.Menu.ViewHeight, "without cells")
		local most = CELL.MaxMass
		check.equal(viewOf(most, most, most, most), Config.Camera.MaxViewHeight, "with as much as possible")
	end)

	test("the centre of the view is closer to the bigger cell", function()
		local x, z = Sight.of({ { X = 0, Z = 0, Radius = 10 }, { X = 100, Z = 50, Radius = 20 } })
		check.near(x, 80, 1e-9)
		check.near(z, 40, 1e-9)
	end)

	test("what touches the screen, or is about to, is in sight", function()
		local height = 90
		local width = height * Config.Camera.ReferenceAspect
		local function sees(x: number, z: number, radius: number, margin: number): boolean
			return Sight.covers(200, -100, height, margin, { X = 200 + x, Z = -100 + z, Radius = radius })
		end
		check.equal(sees(width / 2 + 9, 0, 10, 0), true)
		check.equal(sees(width / 2 + 11, 0, 10, 0), false)
		check.equal(sees(-width / 2 - 11, 0, 10, 5), true)
		check.equal(sees(0, height / 2 + 9, 10, 0), true)
		check.equal(sees(0, -height / 2 - 11, 10, 0), false)
	end)

	-- Crystals

	test("a crystal that is pushed again goes on from where it is", function()
		local Crystals = Engine.new():Sandbox():Require("Shared/Simulation/Crystals")
		local crystals = Crystals.new()
		crystals:Place(1, 10, 0)
		crystals:Push(1, 100, 40, 0)
		check.near((crystals:At(1, 100)), 10, 1e-9)
		local before = crystals:At(1, 105)
		check.between(before, 15, 39, "half-way")
		crystals:Push(1, 105, 70, 0)
		check.near((crystals:At(1, 105)), before, 1e-9, "it jumps")
		check.near((crystals:At(1, 900)), 70, 1e-9, "where it stops")
	end)

	-- Whirlpools

	local whirlpools = Engine.new():Sandbox()
	local Whirlpools = whirlpools:Require("Shared/Simulation/Whirlpools")
	local WhirlBody = whirlpools:Require("Shared/Simulation/Body")
	local WhirlGround = whirlpools:Require("Shared/Simulation/Ground")
	local WATERS = WhirlGround.new(1)
	local WATER = Config.Hazards.Whirlpools

	test("whirlpools move slowly and never leave the arena, whatever its size", function()
		for mode, rules in whirlpools:Require("Shared/Config").Modes do
			local ground = WhirlGround.new(mode)
			check.equal(Whirlpools.count(ground), rules.Whirlpools, `whirlpools of {rules.Id}`)
			for index = 1, Whirlpools.count(ground) do
				local lastX, lastZ = Whirlpools.place(ground, index, 0)
				for tick = 1, 20 * 60 * RATE, 7 do
					local x, z = Whirlpools.place(ground, index, tick)
					check.that(math.sqrt(x * x + z * z) <= rules.Radius, "the eye is outside")
					if tick > 7 then
						local moved = math.sqrt((x - lastX) ^ 2 + (z - lastZ) ^ 2) / 7 * RATE
						check.that(moved < 0.6 * CELL.BaseSpeed, `whirlpool {index} moves at {moved} studs per second`)
					end
					lastX, lastZ = x, z
				end
			end
		end
		check.that(Whirlpools.count(WATERS) > 0, "there are none in the first mode")
	end)

	test("the water pulls more and more towards the eye, and nothing outside", function()
		local x, z = Whirlpools.place(WATERS, 1, 500)
		local flowX, flowZ, drain, taker = Whirlpools.flow(WATERS, 500, x + WATER.Radius + 0.1, z)
		-- Far from the others, that could be near.
		if flowX == 0 then
			check.equal(flowZ, 0)
			check.equal(drain, 0)
			check.equal(taker, 0)
		end
		local lastPull, lastDrain = 0, 0
		for distance = WATER.Radius - 1, 12, -4 do
			flowX, flowZ, drain, taker = Whirlpools.flow(WATERS, 500, x + distance, z)
			check.that(-flowX > lastPull, `the pull does not grow {distance} studs away`)
			check.that(drain > lastDrain, `the drain does not grow {distance} studs away`)
			check.that(flowZ < 0, "it turns the other way")
			check.equal(taker, 1)
			lastPull, lastDrain = -flowX, drain
		end
	end)

	test("asking for another tick in between does not change the water", function()
		local x, z = Whirlpools.place(WATERS, 2, 900)
		local before = table.concat({ Whirlpools.flow(WATERS, 900, x + 20, z - 10) }, " ")
		Whirlpools.flow(WATERS, 40, 0, 0)
		check.equal(table.concat({ Whirlpools.flow(WATERS, 900, x + 20, z - 10) }, " "), before)
	end)

	test("each arena has its own water, also when it is asked for on the same tick", function()
		local dry = WhirlGround.new(modeOf("LastCell"))
		local x, z = Whirlpools.place(WATERS, 1, 700)
		local flowX, flowZ = Whirlpools.flow(WATERS, 700, x + 30, z)
		check.that(flowX ~= 0 and flowZ ~= 0, "nothing pulls where there is a whirlpool")
		check.equal(table.concat({ Whirlpools.flow(dry, 700, x + 30, z) }, " "), "0 0 0 0")
		check.equal((Whirlpools.flow(WATERS, 700, x + 30, z)), flowX, "the other arena has changed it")
	end)

	-- Puts a cell at a distance from a whirlpool and makes it go straight out. Returns
	-- whether it has left after `seconds`, and the mass that is left.
	local function escape(mass: number, distance: number, seconds: number): (boolean, number)
		local group = WhirlBody.new()
		local x, z = Whirlpools.place(WATERS, 1, 0)
		WhirlBody.add(group, x + distance, z, mass, 0)
		local piece = group.Pieces[1]
		for tick = 1, seconds * RATE do
			local eyeX, eyeZ = Whirlpools.place(WATERS, 1, tick)
			local dx, dz = piece.X - eyeX, piece.Z - eyeZ
			WhirlBody.step(group, tick, { X = piece.X + dx * 30, Z = piece.Z + dz * 30, Actions = 0 }, WATERS)
			if math.sqrt(dx * dx + dz * dz) > WATER.Radius then
				return true, piece.Mass
			end
		end
		return false, piece.Mass
	end

	test("small cells escape from a whirlpool and giants do not", function()
		local isOut, mass = escape(CELL.StartMass, 25, 12)
		check.that(isOut, "a new cell is trapped")
		check.equal(mass, CELL.StartMass, "mass of a new cell")
		isOut = escape(3000, 60, 20)
		check.that(isOut, "a giant cannot leave even from the edge")
		isOut, mass = escape(3000, 12, 20)
		check.that(not isOut, "a giant leaves from the centre")
		check.that(mass < 0.75 * 3000, `it still has {mass} of mass after 20 seconds`)
	end)
end
