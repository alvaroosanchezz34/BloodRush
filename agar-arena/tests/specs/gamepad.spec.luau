--[[
	Playing with a gamepad: the sticks and the buttons during a match, and an interface where
	everything can be reached without a mouse, on any screen.
]]

local roblox = require("@lune/roblox")

local check = require("../harness/check")
local layout = require("../harness/layout")
local play = require("../harness/play")
local screens = require("../harness/screens")

local KeyCode = roblox.Enum.KeyCode
local Vector2 = roblox.Vector2
local canvas, checkQuiet, start, world = play.canvas, play.quiet, play.start, play.world

local DIRECTIONS = {
	DPadUp = Vector2.new(0, -1),
	DPadDown = Vector2.new(0, 1),
	DPadLeft = Vector2.new(-1, 0),
	DPadRight = Vector2.new(1, 0),
}
local KNOWN = { Version = 2, Lives = 50, LevelPaid = 1, Experience = 10 }

return function(test)
	local function focusOf(client: any): any
		return client:Require("Client/Controllers/FocusController")
	end

	-- The name of what is chosen, with that of what it is in when it is not enough.
	local function chosen(client: any): string
		local element = focusOf(client).Chosen
		return if element then element.Name else "nothing"
	end

	local function known(more: any?): any
		local progress = table.clone(KNOWN)
		for name, value in more or {} do
			progress[name] = value
		end
		return play.savedData(1, progress)
	end

	-- Lets a list get to where it is going, without the rest of the game.
	local function settle(client: any)
		local scroll = client:Require("Client/View/Scroll")
		for _ = 1, 44 do
			scroll.update(1 / 60)
		end
	end

	-- During a match -------------------------------------------------------------

	test("the left stick moves the cells, as fast as it says", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Gamepad = true } })
		play.join(engine, ana)
		-- Up is the top of the screen.
		for _, case in { { 1, 0, 1, 0 }, { 0, 1, 0, -1 }, { -0.7, -0.7, -0.7, 0.7 } } do
			play.put(server, ana, { 0, 0, 20 })
			ana:MoveStick(1, case[1], case[2])
			engine:Run(1)
			local before = play.own(ana)
			local x, z = before.X, before.Z
			engine:Run(1)
			local after = play.own(ana)
			local speed = math.sqrt(case[3] ^ 2 + case[4] ^ 2)
			check.near(after.X - x, play.TOP_SPEED * case[3] / speed, 1, `x with the stick at {case[1]} {case[2]}`)
			check.near(after.Z - z, play.TOP_SPEED * case[4] / speed, 1, `z with the stick at {case[1]} {case[2]}`)
		end
		-- Half way it is slower, and near the centre it stops: no stick rests exactly there.
		play.put(server, ana, { 0, 0, 20 })
		ana:MoveStick(1, 0.5, 0)
		engine:Run(1)
		local x = play.own(ana).X
		engine:Run(1)
		check.between(play.own(ana).X - x, 0.3 * play.TOP_SPEED, 0.6 * play.TOP_SPEED, "speed with half of the stick")
		ana:MoveStick(1, 0.15, -0.05)
		engine:Run(1)
		x = play.own(ana).X
		engine:Run(1)
		check.near(play.own(ana).X, x, 0.1, "at rest")
		-- What the interface uses does nothing here.
		check.equal(chosen(ana), "nothing")
		for name in DIRECTIONS do
			ana:PressPad(name)
		end
		engine:Run(0.5)
		check.equal(world(ana).Playing, true)
		check.near(play.own(ana).X, x, 0.1, "nobody presses the cross any more")
		checkQuiet(engine)
	end)

	test("with a remote control, which has no stick, the cross does everything", function()
		local engine, server, ana = start({ Pellets = 0, Data = known() }, { { Gamepad = true } })
		ana:SetDevice("MicroGamepad")
		engine:Run(0.5)
		check.equal(chosen(ana), "Play")
		ana:PressPad("DPadDown")
		engine:Run(0.1)
		check.that(chosen(ana) ~= "Play", "the cross does not move in the menu")
		focusOf(ana):_goTo(canvas(ana).Menu.Play)
		ana:PressPad("ButtonA")
		engine:Run(1)
		check.that(world(ana).Playing, "it is not possible to play")
		for name, way in DIRECTIONS do
			play.put(server, ana, { 0, 0, 20 })
			local release = ana:HoldPad(name)
			engine:Run(1)
			local before = play.own(ana)
			local x, z = before.X, before.Z
			engine:Run(1)
			check.near(play.own(ana).X - x, way.X * play.TOP_SPEED, 1, `x with {name}`)
			check.near(play.own(ana).Z - z, way.Y * play.TOP_SPEED, 1, `z with {name}`)
			release()
		end
		-- Two of them, a diagonal: not faster than the others.
		play.put(server, ana, { 0, 0, 20 })
		local right, up = ana:HoldPad("DPadRight"), ana:HoldPad("DPadUp")
		engine:Run(1)
		local x, z = play.own(ana).X, play.own(ana).Z
		engine:Run(1)
		check.near(play.own(ana).X - x, play.TOP_SPEED / math.sqrt(2), 1, "x in a diagonal")
		check.near(play.own(ana).Z - z, -play.TOP_SPEED / math.sqrt(2), 1, "z in a diagonal")
		-- The stick, if there is one, goes first.
		ana:MoveStick(1, -1, 0)
		engine:Run(1)
		x = play.own(ana).X
		engine:Run(1)
		check.near(play.own(ana).X - x, -play.TOP_SPEED, 1, "with the stick")
		ana:MoveStick(1, 0, 0)
		right()
		up()
		engine:Run(1)
		x = play.own(ana).X
		engine:Run(1)
		check.near(play.own(ana).X, x, 0.1, "after releasing it")
		checkQuiet(engine)
	end)

	test("a gamepad that is turned off leaves nothing pressed", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Gamepad = true } })
		play.join(engine, ana)
		play.put(server, ana, { 0, 0, 1000 })
		play.aim(ana, 0, 0)
		ana:HoldPad("ButtonX") -- and nobody releases it
		ana:HoldPad("DPadRight")
		engine:Run(0.5)
		check.that(play.mass(server, ana) < 990, "it is not throwing mass")
		ana:SetDevice("KeyboardAndMouse")
		engine:Run(3) -- they run over what they had thrown
		local mass = play.mass(server, ana)
		play.put(server, ana, { 0, 0, 1000 })
		engine:Run(3)
		check.that(play.mass(server, ana) > 985, `it goes on throwing mass: {mass}`)
		-- Neither when it comes back.
		ana:SetDevice("Gamepad")
		engine:Run(1)
		local x = play.own(ana).X
		engine:Run(1)
		check.near(play.own(ana).X, x, 0.1, "the cross")
		checkQuiet(engine)
	end)

	test("the buttons divide and throw mass, also the ones behind", function()
		for _, buttons in { { "ButtonA", "ButtonX" }, { "ButtonR2", "ButtonL2" } } do
			local engine, server, ana = start({ Pellets = 0 }, { { Gamepad = true } })
			play.join(engine, ana)
			play.put(server, ana, { 0, 0, 400 })
			ana:MoveStick(1, 1, 0)
			engine:Run(0.3)
			ana:PressPad(buttons[1])
			engine:Run(0.5)
			check.equal(#play.colony(server, ana).Pieces, 2, `cells after {buttons[1]}`)
			local before = play.mass(server, ana)
			ana:PressPad(buttons[2])
			engine:Run(0.5)
			local once = before - play.mass(server, ana)
			check.that(once > 0, `{buttons[2]} has thrown nothing`)
			-- While it is held, more and more.
			local release = ana:HoldPad(buttons[2])
			engine:Run(1)
			release()
			engine:Run(0.3)
			local after = play.mass(server, ana)
			check.that(before - once - after > 2.5 * once, "holding it throws a single time")
			-- They run over what they have thrown, so the only thing that is sure is this.
			engine:Run(1)
			check.that(play.mass(server, ana) > after - 2, "after releasing it")
			checkQuiet(engine)
		end
	end)

	test("with the menu of Roblox open the cells stop, and nothing stays pressed", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Gamepad = true } })
		play.join(engine, ana)
		play.put(server, ana, { 0, 0, 1000 })
		ana:MoveStick(1, 1, 0)
		local release = ana:HoldPad("ButtonX")
		engine:Run(0.5)
		ana:SetRobloxMenu(true)
		engine:Run(1)
		local x, mass = play.own(ana).X, play.mass(server, ana)
		ana:PressPad("ButtonA")
		ana:MoveStick(1, 0, 1)
		engine:Run(1)
		check.near(play.own(ana).X, x, 0.1, "they are moving")
		check.near(play.mass(server, ana), mass, 5, "they are throwing mass")
		check.equal(#play.colony(server, ana).Pieces, 1, "they have divided")
		-- The button is released while the game does not hear anything.
		release()
		ana:MoveStick(1, 0, 0)
		ana:SetRobloxMenu(false)
		engine:Run(1)
		check.near(play.mass(server, ana), mass, 8, "a button that nobody presses")
		ana:PressPad("ButtonA")
		engine:Run(0.5)
		check.equal(#play.colony(server, ana).Pieces, 2, "after closing it")
		checkQuiet(engine)
	end)

	test("the player is told about the keys of what they use", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, {
			{ Name = "Ana" },
			{ Name = "Beto", Gamepad = true },
		})
		play.join(engine, ana, beto)
		play.put(server, ana, { -300, 0, 20 })
		play.put(server, beto, { 300, 0, 20 })
		local function invite(from: any, to: number, asked: any): any
			from:Require("Client/Controllers/PartyController"):Invite(to)
			engine:Run(0.4)
			local banner = canvas(asked).Invitation
			check.that(banner.Visible, "there is no invitation")
			return banner
		end
		local function keysOf(banner: any): string
			local texts = {}
			for _, child in banner:GetChildren() do
				if child.Name == "KeyView" and child.Visible then
					table.insert(texts, if child.Picture.Visible then child.Picture.Image else child.Cap.Key.Text)
				end
			end
			return table.concat(texts, " ")
		end
		-- The keyboard of these tests is a German one, where the Y is where others have the Z.
		local banner = invite(beto, 1, ana)
		check.equal(keysOf(banner), "Z")
		ana:SetTouch(true)
		check.equal(keysOf(banner), "", "with a touch screen there is nothing to press")
		local wide = banner.From.Size.X.Offset
		ana:SetDevice("Gamepad")
		check.that(banner.From.Size.X.Offset < wide, "the name leaves no room for the buttons")
		check.equal(
			keysOf(banner),
			"rbxasset://textures/ui/Controls/ButtonY.png rbxasset://textures/ui/Controls/ButtonB.png"
		)
		-- Roblox does not know every gamepad.
		ana.HasKeyImages = false
		ana:SetTouch(true)
		ana:SetDevice("Gamepad")
		check.equal(keysOf(banner), "Y B")
		checkQuiet(engine)
	end)

	test("an invitation is answered with two buttons, also in the middle of a match", function()
		local engine, server, ana, beto = start({}, { { Name = "Ana" }, { Name = "Beto", Gamepad = true } })
		play.dismiss(engine, ana)
		play.dismiss(engine, beto)
		local party = beto:Require("Client/Controllers/PartyController")
		local function invite()
			ana:Require("Client/Controllers/PartyController"):Invite(2)
			engine:Run(0.4)
			check.that(canvas(beto).Invitation.Visible, "there is no invitation")
		end
		-- In a window, the button to go back answers first.
		play.open(engine, beto, "Help")
		invite()
		beto:PressPad("ButtonB")
		engine:Run(0.5)
		check.equal(canvas(beto).Invitation.Visible, false)
		check.equal(#party.Members, 0, "after saying no")
		check.equal(canvas(beto).Help.Visible, true)
		beto:PressPad("ButtonB")
		engine:Run(0.5)
		check.equal(canvas(beto).Help.Visible, false)

		play.join(engine, ana, beto)
		play.put(server, ana, { -300, 0, 100 })
		play.put(server, beto, { 300, 0, 100 })
		-- Nobody is asked again at once by the same player.
		engine:Run(beto:Require("Shared/Config").Party.QuietSeconds + 5)
		invite()
		beto:PressPad("ButtonY")
		engine:Run(0.5)
		check.equal(#party.Members, 2, "after saying yes")
		check.that(world(beto).Playing, "Beto is not playing any more")
		beto:PressPad("ButtonB")
		beto:PressPad("ButtonY")
		engine:Run(0.5)
		check.equal(#party.Members, 2, "those buttons do something else")
		checkQuiet(engine)
	end)

	-- The interface --------------------------------------------------------------

	test("the menu begins with the button to play, and each window goes back to its own", function()
		local engine, server, ana = start({ Data = known() }, { { Gamepad = true } })
		engine:Run(0.5)
		check.equal(chosen(ana), "Play")
		check.that(focusOf(ana).Chosen:FindFirstChild("Focus"), "nothing marks it")
		local menu = canvas(ana).Menu
		-- To the window of the settings, by walking.
		local focus = focusOf(ana)
		focus:_goTo(menu.Settings)
		ana:PressPad("ButtonA")
		engine:Run(0.6)
		check.equal(canvas(ana).Settings.Visible, true)
		check.that(focus.Chosen:IsDescendantOf(canvas(ana).Settings), "what is chosen is behind the window")
		check.that(chosen(ana) ~= "Close", "a window begins with its cross")
		check.equal(menu.Settings:FindFirstChild("Focus"), nil, "two marks")
		-- Everything that is behind is out of reach.
		for _ = 1, 40 do
			for name in DIRECTIONS do
				ana:PressPad(name)
				check.that(focus.Chosen:IsDescendantOf(canvas(ana).Settings), `{name} goes out of the window`)
			end
		end
		ana:PressPad("ButtonB")
		engine:Run(0.6)
		check.equal(canvas(ana).Settings.Visible, false)
		check.equal(chosen(ana), "Settings", "where the player was")
		ana:PressPad("ButtonB")
		engine:Run(0.6)
		check.equal(canvas(ana).Menu.Visible, true, "there is nowhere else to go back to")

		-- The mouse takes the mark away; the gamepad brings it back.
		ana:SetTouch(false)
		engine:Run(0.1)
		check.equal(chosen(ana), "nothing")
		check.equal(menu.Settings:FindFirstChild("Focus"), nil)
		ana:SetDevice("Gamepad")
		engine:Run(1)
		check.equal(chosen(ana), "Play")
		ana:PressPad("ButtonA")
		engine:Run(1)
		check.that(world(ana).Playing, "the button to play")
		check.equal(chosen(ana), "nothing", "while playing")
		check.equal(#play.colony(server, ana).Pieces, 1, "the press that began the match has divided")
		checkQuiet(engine)
	end)

	test("after a life nothing is pressed by accident", function()
		local engine, server, ana, beto = start({ Data = known() }, { { Gamepad = true }, {} })
		engine:Run(0.5)
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 0, 40 })
		play.put(server, beto, { 2, 0, 4000 })
		-- Somebody who presses as fast as they can.
		local summary = canvas(ana).Summary
		local function hammer(seconds: number)
			for _ = 1, seconds * 10 do
				ana:PressPad("ButtonA")
				engine:Run(0.1)
			end
		end
		while not summary.Visible do
			hammer(0.1)
		end
		hammer(0.7)
		check.equal(summary.Visible, true, "the summary is skipped")
		engine:Run(0.5)
		check.equal(chosen(ana), "PlayAgain")
		ana:PressPad("ButtonB")
		engine:Run(0.6)
		check.equal(canvas(ana).Menu.Visible, true, "back to the menu")
		check.equal(chosen(ana), "Play")
		checkQuiet(engine)
	end)

	test("what is received is opened, seen and left with one button", function()
		local data = known({ Stock = { GoldChest = 2 }, Sparks = 5000 })
		local engine, _, ana = start({ Data = data }, { { Gamepad = true } })
		engine:Run(0.5)
		local reward = canvas(ana).Reward
		play.open(engine, ana, "Chests")
		local opened = ana:Require("Client/Controllers/ProfileController")
		for round, button in { "ButtonA", "ButtonB" } do
			opened:Request("OpenChest", "GoldChest")
			engine:Run(0.8)
			check.equal(reward.Visible, true)
			local presses = 0
			while reward.Visible do
				ana:PressPad(button)
				engine:Run(0.5)
				presses += 1
				check.that(presses < 6, `{button} does not leave the reward`)
			end
			check.that(presses >= 2, "it was not possible to see it")
			check.that(focusOf(ana).Chosen:IsDescendantOf(canvas(ana).Chests), `what is chosen after reward {round}`)
		end
		checkQuiet(engine)
	end)

	test("the buttons over the triggers change the part of a window", function()
		local engine, _, ana = start({ Data = known() }, { { Gamepad = true } })
		engine:Run(0.5)
		local collection = play.open(engine, ana, "Collection")
		local kinds = { "Skin", "Paint", "Hat", "Trail", "Burst" }
		local function check_(index: number, how: string)
			check.equal(chosen(ana), kinds[index], how)
			check.near(collection.Content[kinds[index]].BackgroundTransparency, 0.35, 1e-6, `{how}: what is shown`)
		end
		for index = 2, 6 do
			ana:PressPad("ButtonR1")
			engine:Run(0.1)
			check_((index - 1) % 5 + 1, "forwards")
		end
		ana:PressPad("ButtonL1")
		engine:Run(0.1)
		check_(5, "backwards")
		ana:PressPad("ButtonB")
		engine:Run(0.6)
		ana:PressPad("ButtonR1")
		engine:Run(0.3)
		check.equal(canvas(ana).Menu.Visible, true, "the menu has no parts")
		checkQuiet(engine)
	end)

	test("a direction that is held goes on, first slowly", function()
		local engine, _, ana = start({ Data = known() }, { { Gamepad = true } })
		engine:Run(0.5)
		play.open(engine, ana, "Pass")
		local focus = focusOf(ana)
		local moves = 0
		local move = focus._move
		focus._move = function(self: any, direction: any)
			moves += 1
			move(self, direction)
		end
		local REPEAT = ana:Require("Shared/Config").Input.Repeat
		for _, hold in
			{
				function(): () -> ()
					return ana:HoldPad("DPadRight")
				end,
				function(): () -> ()
					ana:MoveStick(1, 0.9, 0.2)
					return function()
						ana:MoveStick(1, 0, 0)
					end
				end,
			}
		do
			moves = 0
			local release = hold()
			engine:Run(REPEAT.FirstSeconds - 0.08)
			check.equal(moves, 1, "at first")
			engine:Run(0.08 + 4.5 * REPEAT.Seconds)
			check.between(moves, 5, 7, "after a while")
			release()
			engine:Run(0.1)
			moves = 0
			engine:Run(1)
			check.equal(moves, 0, "after letting it go")
		end
		-- Not every push of the stick is meant to choose something.
		ana:MoveStick(1, 0.4, 0)
		engine:Run(1)
		check.equal(moves, 0, "a small push")
		checkQuiet(engine)
	end)

	test("what is chosen is never left out of view when its list moves", function()
		local engine, _, ana = start({ Data = known() }, { { Gamepad = true } })
		engine:Run(0.5)
		local shop = play.open(engine, ana, "Shop")
		local focus = focusOf(ana)
		local list = shop:FindFirstChildWhichIsA("ScrollingFrame", true)
		while not focus.Chosen:IsDescendantOf(list) do
			ana:PressPad("DPadDown")
			engine:Run(0.1)
		end
		local others = {}
		for _, push in { -1, 1 } do
			ana:MoveStick(2, 0, push)
			for _ = 1, 90 do
				engine:Run(1 / 60)
				others[focus.Chosen] = true
				check.that(focus.Chosen:IsDescendantOf(list), `{chosen(ana)} is out of the list`)
				local frame, box = layout.box(list), layout.box(focus.Chosen)
				check.between((box.Top + box.Bottom) / 2, frame.Top - 1, frame.Bottom + 1, chosen(ana))
			end
			ana:MoveStick(2, 0, 0)
			engine:Run(0.2)
		end
		check.that(play.count(others) > 1, `only {play.count(others)} have been chosen`)
		checkQuiet(engine)
	end)

	test("the navigation of Roblox is off, not to have two", function()
		local _, _, ana = start({}, { {} })
		local service = ana.Game:GetService("GuiService")
		check.equal(service.GuiNavigationEnabled, false)
		check.equal(service.AutoSelectGuiEnabled, false)
	end)

	test("the right stick moves what does not fit, and what is chosen goes with it", function()
		for _, inScreenPixels in { true, false } do
			layout.CanvasInScreenPixels = inScreenPixels
			local engine, _, ana = start({ Data = known() }, {
				{ Gamepad = true, Screen = Vector2.new(1920, 1080) },
			})
			engine:Run(0.5)
			local collection = play.open(engine, ana, "Collection").Content
			local grid = collection.Grid
			ana:MoveStick(2, 0, -1)
			engine:Run(1)
			ana:MoveStick(2, 0, 0)
			engine:Run(0.2)
			check.between(layout.scrolled(grid), 700, 1000, "pixels in a second")
			local focus = focusOf(ana)
			check.that(focus.Chosen:IsDescendantOf(collection), "what is chosen")
			if focus.Chosen:IsDescendantOf(grid) then
				check.that(layout.isInView(grid, focus.Chosen), "it is out of view")
			end
			-- To the end and beyond.
			ana:MoveStick(2, 0, -1)
			engine:Run(3)
			ana:MoveStick(2, 0, 0)
			local last = -math.huge
			for _, tile in grid:GetChildren() do
				if tile:IsA("TextButton") and tile.Visible then
					last = math.max(last, layout.box(tile).Bottom)
				end
			end
			check.near(last, layout.box(grid).Bottom, 12, "the last row is not at the end")
			-- And in a window where there is only something to read.
			ana:PressPad("ButtonB")
			engine:Run(0.6)
			checkQuiet(engine)
		end
		layout.CanvasInScreenPixels = true
	end)

	test("only what is chosen is bigger", function()
		local engine, _, ana = start({ Data = known() }, { { Gamepad = true } })
		engine:Run(0.5)
		local focus = focusOf(ana)
		for name in DIRECTIONS do
			for _ = 1, 3 do
				ana:PressPad(name)
				engine:Run(0.05)
			end
		end
		engine:Run(0.5)
		local big = {}
		for _, descendant in canvas(ana).Menu:GetDescendants() do
			if descendant:IsA("UIScale") and descendant.Scale > 1.01 then
				table.insert(big, descendant.Parent.Name)
			end
		end
		check.equal(table.concat(big, " "), focus.Chosen.Name)
		checkQuiet(engine)
	end)

	test("in a window with only a text, moving goes through it", function()
		local engine, _, ana = start({ Data = known() }, {
			{ Gamepad = true, Screen = Vector2.new(740, 360) },
		})
		engine:Run(0.5)
		local content = play.open(engine, ana, "Help").Content
		check.equal(chosen(ana), "Close")
		for _ = 1, 3 do
			ana:PressPad("DPadDown")
			engine:Run(0.1)
		end
		check.that(layout.scrolled(content) > 100, "the text has not moved")
		for _ = 1, 3 do
			ana:PressPad("DPadUp")
			engine:Run(0.1)
		end
		check.near(layout.scrolled(content), 0, 1, "the text has not come back")
		checkQuiet(engine)
	end)

	test("a code can be written: one button begins, accepts and leaves", function()
		local engine, _, ana = start({ Data = known() }, { { Gamepad = true } })
		engine:Run(0.5)
		local shop = play.open(engine, ana, "Shop")
		local box = shop:FindFirstChildWhichIsA("TextBox", true)
		local focus = focusOf(ana)
		focus:_goTo(box)
		engine:Run(0.8)
		ana:PressPad("ButtonA")
		check.equal(ana.Writing, box, "what is being written in")
		-- Nothing moves meanwhile.
		ana:PressPad("DPadUp")
		ana:MoveStick(1, 0, 1)
		engine:Run(1)
		ana:MoveStick(1, 0, 0)
		check.equal(focus.Chosen, box)
		ana:PressPad("ButtonB")
		engine:Run(0.2)
		check.equal(ana.Writing, nil, "after leaving it")
		check.equal(shop.Visible, true, "leaving the box also closes the window")
		ana:PressPad("ButtonA")
		check.equal(ana.Writing, box)
		box.Text = "ARENA"
		ana:PressPad("ButtonA")
		engine:Run(1)
		check.equal(canvas(ana).Reward.Visible, true, "the code has not been sent")
		checkQuiet(engine)
	end)

	test("every cosmetic can be reached in the collection, and a second press wears it", function()
		for _, inScreenPixels in { true, false } do
			layout.CanvasInScreenPixels = inScreenPixels
			local engine, _, ana = start({ Data = known({ Owned = { Fox = true } }) }, {
				{ Gamepad = true, Screen = Vector2.new(1600, 900) },
			})
			engine:Run(0.5)
			local content = play.open(engine, ana, "Collection").Content
			local focus, profile = focusOf(ana), ana:Require("Client/Controllers/ProfileController")
			local Items = ana:Require("Shared/Progress/Items")
			for _, kind in Items.KINDS do
				ana:Click(content[kind])
				focus:_goTo(content[kind])
				settle(ana)
				local reached = {}
				local function step(name: string): boolean
					local before = focus.Chosen
					focus:_move(DIRECTIONS[name])
					settle(ana)
					local tile = focus.Chosen
					if tile == before or not tile:IsDescendantOf(content.Grid) then
						return false
					end
					check.that(layout.isInView(content.Grid, tile), `{tile.Name} is chosen out of view`)
					reached[tile.Name] = true
					return true
				end
				check.that(step("DPadDown"), `there is no way down from {kind}`)
				-- Row by row, from the first column, which has something else on its left.
				local function column(): number
					return focus.Chosen.Position.X.Offset
				end
				local function row(): number
					return focus.Chosen.Position.Y.Offset
				end
				local first = math.huge
				for _, tile in content.Grid:GetChildren() do
					if tile:IsA("TextButton") then
						first = math.min(first, tile.Position.X.Offset)
					end
				end
				local current
				repeat
					current = row()
					while column() > first do
						check.that(step("DPadLeft"), `{focus.Chosen.Name} has nothing on its left`)
					end
					-- After the last one, which can be in the middle of a row, comes the row over it.
					while step("DPadRight") and row() == current do
						continue
					end
				until not step("DPadDown") or row() <= current
				for _, item in Items.All do
					check.that(item.Kind ~= kind or reached[item.Id], `{item.Id} cannot be reached`)
				end
			end

			-- One press shows it and another one puts it on; what is not owned is not bought.
			ana:Click(content.Skin)
			engine:Run(0.3)
			local function choose(id: string)
				local tile = content.Grid:FindFirstChild(id)
				focus:_goTo(tile)
				settle(ana)
				ana:PressPad("ButtonA")
				engine:Run(0.4)
			end
			choose("Fox")
			check.equal(profile.Profile.Look.Skin ~= "Fox", true, "the first press")
			choose("Fox")
			check.equal(profile.Profile.Look.Skin, "Fox", "the second press")
			choose("Fox")
			check.equal(profile.Profile.Look.Skin, "Fox", "a third one")
			checkQuiet(engine)
		end
		layout.CanvasInScreenPixels = true
	end)

	-- Everything that can be pressed in the screen where the player is, from any of them.
	local function explore(client: any, where: string)
		local focus = focusOf(client)
		local reward = client:Require("Client/Controllers/RewardController"):Root()
		local root = reward or client:Require("Client/Controllers/MenuController"):Root()
		local Ui = client:Require("Client/View/Ui")
		local wanted, count = {}, 0
		for element in Ui.Presses do
			if element ~= root and element:IsDescendantOf(root) and Ui.isShown(element, root) then
				wanted[element] = true
				count += 1
			end
		end
		if count == 0 then
			return
		end
		local first = focus.Chosen
		check.that(first and wanted[first], `{where}: nothing is chosen`)
		local isGrid = root.Name == "Collection" -- its buttons are reused, see the test before this
		local found, pending, back = { [first] = true }, { first }, {}
		while #pending > 0 do
			local from = table.remove(pending) :: any
			for name, direction in DIRECTIONS do
				if isGrid then
					local grid = root.Content.Grid
					grid.CanvasPosition = Vector2.zero
					settle(client)
				end
				focus:_goTo(from)
				settle(client)
				focus:_move(direction)
				settle(client)
				local to = focus.Chosen
				check.that(to and wanted[to], `{where}: {name} from {from.Name} goes to {to and to:GetFullName()}`)
				local list = to:FindFirstAncestorOfClass("ScrollingFrame")
				while list do
					check.that(layout.isInView(list, to), `{where}: {to:GetFullName()} is chosen out of view`)
					list = list:FindFirstAncestorOfClass("ScrollingFrame")
				end
				back[to] = back[to] or {}
				table.insert(back[to], from)
				if not found[to] then
					found[to] = true
					table.insert(pending, to)
				end
			end
		end
		for element in wanted do
			check.that(found[element], `{where}: {element:GetFullName()} cannot be reached from {first.Name}`)
		end
		-- And there is a way back from all of them.
		local returns, waiting = { [first] = true }, { first }
		while #waiting > 0 do
			for _, from in back[table.remove(waiting)] or {} do
				if not returns[from] then
					returns[from] = true
					table.insert(waiting, from)
				end
			end
		end
		for element in found do
			check.that(returns[element], `{where}: there is no way back from {element:GetFullName()}`)
		end
		focus:_goTo(first)
		settle(client)
	end

	for index, screen in
		{
			{ Name = "television", Size = Vector2.new(1920, 1080), Gamepad = true },
			{ Name = "phone", Size = Vector2.new(740, 360), Gamepad = true },
			{ Name = "small window", Size = Vector2.new(800, 600), Gamepad = true },
		}
	do
		test(`every button can be reached on a {screen.Name}`, function()
			layout.CanvasInScreenPixels = index % 2 == 1
			screens.visit(screen, "es-es", function(client: any, name: string)
				-- The parts of the collection are all the same, and there is a test only for them.
				if not string.find(name, "^Collection, ") then
					explore(client, name)
				end
			end)
			layout.CanvasInScreenPixels = true
		end)
	end

	test("the lists open at the place that matters, with any size of screen", function()
		for _, inScreenPixels in { true, false } do
			layout.CanvasInScreenPixels = inScreenPixels
			for _, size in { Vector2.new(1920, 1080), Vector2.new(740, 360) } do
				local data = known({
					Month = { Period = 2027 * 12, Points = 21 * 1000, Claimed = {} },
				})
				local points = {}
				for user = 11, 80 do
					points[user] = 9000 - user
				end
				points[1] = 8950
				play.fillCup(data, 0, points)
				local engine, _, ana = start({ Data = data }, { { Screen = size, Gamepad = true } })
				engine:Run(3)
				local row = play.open(engine, ana, "Cup").Content.Week.List
				engine:Run(0.8)
				local own = nil
				for _, each in row:GetChildren() do
					if each.Name == "Row40" then
						own = each
					end
				end
				check.that(own, "there are no rows")
				check.that(layout.isInView(row, own), `the row of the player on {size.X} x {size.Y}`)
				checkQuiet(engine)
			end
		end
		layout.CanvasInScreenPixels = true
	end)

	test("a list does not open beyond its end", function()
		local data = known({ Month = { Period = 2027 * 12, Points = 1e6, Claimed = {} } })
		local engine, _, ana = start({ Data = data }, { {} })
		engine:Run(3)
		local list = play.open(engine, ana, "Pass").Content.Tiers
		engine:Run(0.8)
		local last = -math.huge
		for _, each in list:GetChildren() do
			if each:IsA("GuiObject") and each.Visible then
				last = math.max(last, layout.box(each).Right)
			end
		end
		check.near(last, layout.box(list).Right, 12, "the last tier")
		checkQuiet(engine)
	end)

	test("keyboard and touch keep working as always", function()
		local engine, _, ana = start({ Data = known() }, { {} })
		engine:Run(1)
		check.equal(chosen(ana), "nothing")
		ana:Press(KeyCode.Return)
		engine:Run(1)
		check.that(world(ana).Playing, "the key to play")
		checkQuiet(engine)
	end)

	test("on a television everything is bigger and away from the edges, and there is no chat", function()
		for _, size in { Vector2.new(1920, 1080), Vector2.new(3840, 2160) } do
			local engine, _, ana, beto = start({ Data = known() }, {
				{ Screen = size, Television = true, Gamepad = true },
				{ Screen = size, Gamepad = true },
			})
			engine:Run(1)
			local far = ana:Require("Client/Controllers/ScreenController").Size
			check.near(far.X, 1280 / 1.2, 1, "width of the canvas")
			check.near(far.Y, 720 / 1.2, 1, "height of the canvas")
			check.that(beto:Require("Client/Controllers/ScreenController").Size.X > 1.19 * far.X, "it is not bigger")
			check.equal(ana.CoreGui.Chat, false)
			check.equal(beto.CoreGui.Chat, nil, "nothing is said about it to anybody else")
			local function look(where: string)
				local margin = 0.03 * size
				for _, box in layout.of(ana.Player.PlayerGui.Hud) do
					local isInside = box.Left >= margin.X - 1
						and box.Top >= margin.Y - 1
						and box.Right <= size.X - margin.X + 1
						and box.Bottom <= size.Y - margin.Y + 1
					check.that(isInside, `{where}: {box.Instance:GetFullName()} is too near an edge`)
				end
			end
			look("menu")
			play.join(engine, ana)
			engine:Run(1)
			look("playing")
			-- With a keyboard they can write.
			ana:SetDevice("KeyboardAndMouse")
			engine:Run(0.1)
			check.equal(ana.CoreGui.Chat, true)
			checkQuiet(engine)
		end
	end)
end
