--[[
	The interface: what each screen says and what each button does. Its layout is checked in
	screens.spec.
]]

local roblox = require("@lune/roblox")

local Engine = require("../harness/Engine")
local check = require("../harness/check")
local play = require("../harness/play")

local KeyCode = roblox.Enum.KeyCode
local Vector2 = roblox.Vector2
local canvas, checkQuiet, start, world = play.canvas, play.quiet, play.start, play.world
local savedData, visible = play.savedData, play.shown

local WINDOWS = { "Shop", "Chests", "Pass", "Missions", "Collection", "Cup", "Settings", "Help" }
-- Somebody who has already received the welcome and the prizes of the first level.
local KNOWN = { Version = 2, Lives = 1, LevelPaid = 1 }

return function(test)
	local function profileOf(client: any): any
		return client:Require("Client/Controllers/ProfileController").Profile
	end

	local function news(client: any): { string }
		local lines = {}
		for _, child in canvas(client):GetChildren() do
			if child.Name == "News" and child.Visible then
				table.insert(lines, child)
			end
		end
		table.sort(lines, function(a: any, b: any)
			return a.Position.Y.Offset < b.Position.Y.Offset
		end)
		local texts = {}
		for index, line in lines do
			texts[index] = line.Text
		end
		return texts
	end

	-- The rows of the ranking that are visible: { place, name, mass, isMe, isKing }.
	local function ranking(client: any): { any }
		local rows = {}
		for index = 1, 11 do
			local row = canvas(client).Ranking[`Row{index}`]
			if row.Visible then
				table.insert(rows, {
					Place = tonumber(row.Place.Text),
					Name = row.Name,
					Text = row:FindFirstChild("Name").Text,
					-- There is no room for it on a phone.
					Mass = if row.Mass.Text ~= "" then play.number(row.Mass.Text) else nil,
					IsMe = row.Mark.Visible,
					IsKing = row.Crown.Visible,
				})
			end
		end
		return rows
	end

	-- Menu ----------------------------------------------------------------------

	test("the menu tells what the player has", function()
		local engine, _, ana, beto = start({
			Data = savedData(1, {
				Version = 2,
				Experience = 60 + 95 + 40,
				Lives = 3,
				LevelPaid = 3,
				Sparks = 12345,
				Stock = { Ticket = 7 },
			}),
		}, { {}, { Locale = "es-es" } })
		local menu = canvas(ana).Menu
		check.equal(menu.LevelChip.Level.Text, "LEVEL 3")
		check.equal(menu.LevelChip.Experience.Text, "40 / 130")
		check.near(menu.LevelChip.LevelBar.Fill.Size.X.Scale, 40 / 130, 1e-6)
		check.equal(menu.Sparks.Amount.Text, "12,345")
		check.equal(menu.Tickets.Amount.Text, "7")
		check.equal(menu.Notice.Text, "")
		check.equal(menu.Version.Text, `v{ana:Require("Shared/Config").Game.Version}`)
		check.equal(menu.Title.Text, "AGAR ARENA")
		check.equal(visible(ana).Reward, nil, "there is nothing to give to somebody who comes back")
		check.equal(canvas(beto).Menu.LevelChip.Level.Text, "NIVEL 1")
		checkQuiet(engine)
	end)

	test("each window opens with its button and closes with its cross", function()
		local engine, _, ana = start({ Data = savedData(1, KNOWN) }, { {} })
		-- Twice: the first time they are built.
		for _ = 1, 2 do
			for _, name in WINDOWS do
				local window = play.open(engine, ana, name)
				local names = visible(ana)
				check.equal(play.count(names), 1, `things on screen with {name}`)
				check.equal(names[name], true)
				ana:Click(window.Close)
				engine:Run(0.6)
				names = visible(ana)
				check.equal(play.count(names), 1, `things on screen after closing {name}`)
				check.equal(names.Menu, true)
			end
		end
		checkQuiet(engine)
	end)

	test("the way to play is chosen in the menu, which tells what it is about", function()
		local data = savedData(1, KNOWN)
		data.Stores.Progress1.player_2 = KNOWN
		local engine, _, ana, beto = start({ Data = data }, { {}, {} })
		local Config = ana:Require("Shared/Config")
		local menu = canvas(ana).Menu
		play.join(engine, beto)
		engine:Run(2)
		check.equal(menu.Classic.Texts.Players.Text, "1 player")
		check.equal(menu.Teams.Texts.Players.Visible, false)
		check.equal(menu.About.Text, "Everybody against everybody, without an end.")
		for index, mode in Config.Modes do
			ana:Click(menu[mode.Id])
			engine:Run(1)
			for other, each in Config.Modes do
				check.equal(
					menu[each.Id].UIStroke.Thickness,
					if other == index then 3 else 1.5,
					`{each.Id} when {mode.Id} is chosen`
				)
			end
			check.equal(world(ana).Ground.Mode, index, "the arena that is behind")
		end
		check.equal(menu.About.Text, "Small, fast and wild: divide much more, but never stop eating.")
		play.join(engine, ana)
		check.equal(world(ana).Ground.Mode, #Config.Modes)
		checkQuiet(engine)
	end)

	test("the settings go up and down within their limits and are kept", function()
		local data = Engine.newData()
		local engine, _, ana = start({ Data = data }, { {} })
		play.dismiss(engine, ana)
		local rows = play.open(engine, ana, "Settings").Content
		check.equal(rows.Music.Value.Text, "50 %")
		for _ = 1, 7 do
			ana:Click(rows.Music.More)
		end
		check.equal(rows.Music.Value.Text, "100 %")
		for _ = 1, 14 do
			ana:Click(rows.Music.Less)
		end
		check.equal(rows.Music.Value.Text, "0 %")
		ana:Click(rows.Effects.Less)
		check.equal(rows.Effects.Value.Text, "70 %")
		check.equal(rows.Names.Switch.Value.Text, "On")
		ana:Click(rows.Names.Switch)
		check.equal(rows.Names.Switch.Value.Text, "Off")
		local texts = {}
		for index = 1, 4 do
			texts[index] = rows.Quality.Value.Text
			ana:Click(rows.Quality.More)
		end
		check.equal(table.concat(texts, " "), "Automatic Low Medium High")
		engine:Run(1)
		engine:Leave(ana)
		engine:Run(2)

		-- The same user in another server.
		local later, _, back = start({ Data = data }, { {} })
		local settings = profileOf(back).Settings
		check.equal(settings.Music, 0)
		check.equal(settings.Effects, 70)
		check.equal(settings.Names, 0)
		check.equal(settings.Quality, 3)
		checkQuiet(engine)
		checkQuiet(later)
	end)

	-- The part of the window of the cup with the records.
	local function openRecords(engine: any, client: any): any
		local content = play.open(engine, client, "Cup").Content
		check.equal(content.Records.Visible, false, "the records, before their tab")
		client:Click(content.RecordsTab)
		check.equal(content.Records.Visible, true, "the records")
		check.equal(content.Week.Visible, false, "the list of the week")
		return content.Records
	end

	test("the records show the best of all the servers and those of the player", function()
		local data = savedData(1, {
			Version = 1,
			Experience = 0,
			BestMass = 812.4,
			Absorbed = 41,
			KingSeconds = 75,
			Lives = 1009,
			LevelPaid = 1,
			Wins = 2,
			TeamWins = 3,
		})
		play.fill(data, "BestMass1", { ["7"] = 5000, ["8"] = 900, ["9"] = 3100 })
		local engine, _, ana = start({ Data = data }, { {} })
		engine:Run(5)
		local records = openRecords(engine, ana)
		local own, worldRows = {}, {}
		for _, row in records:GetChildren() do
			if string.sub(row.Name, 1, 3) == "Row" and row.Visible then
				local list = if row.Position.X.Offset > 300 then own else worldRows
				list[tonumber(string.sub(row.Name, 4))] = row:FindFirstChild("Name").Text .. " " .. row.Value.Text
			end
		end
		check.equal(table.concat(worldRows, ", "), "1.  Name7 5,000, 2.  Name9 3,100, 3.  Name8 900")
		check.equal(
			table.concat(own, ", "),
			"Biggest mass 812, Lives 1,009, Absorbed in total 41, Total time as king 1:15, Rounds won 5, Level 1"
		)
		check.equal(records.Message.Visible, false)

		local empty, _, beto = start({}, { {} })
		empty:Run(5)
		play.dismiss(empty, beto)
		check.equal(openRecords(empty, beto).Message.Text, "Nobody yet. It could be you!")
		checkQuiet(engine)
	end)

	test("when nothing can be saved the menu says so", function()
		local data = Engine.newData()
		data.Published = false
		local engine, _, ana = start({ Data = data }, { { Locale = "es-mx" } })
		engine:Run(15)
		play.dismiss(engine, ana)
		check.equal(canvas(ana).Menu.Notice.Text, "Ahora mismo no se puede guardar tu progreso")
		check.equal(openRecords(engine, ana).Message.Text, "Los récords no están disponibles ahora mismo")
	end)

	test("the keys to play only work once the screen has been there for a moment", function()
		for _, key in { KeyCode.Return, KeyCode.Space } do
			local engine, server, ana = start({ Data = savedData(1, KNOWN) }, { {} })
			engine:Run(1)
			ana:Press(key)
			engine:Run(0.5)
			check.equal(world(ana).Playing, true, "the key does not start the game")
			-- They are absorbed while they keep pressing it.
			play.serverWorld(server):RemoveColony(play.contender(server, ana).Owner)
			for _ = 1, 10 do
				engine:Run(0.1)
				ana:Press(key)
			end
			check.equal(world(ana).Playing, false, "it has started again by accident")
			engine:Run(3)
			ana:Press(key)
			engine:Run(0.5)
			check.equal(world(ana).Playing, true, "the key does not work any more")
			checkQuiet(engine)
		end
	end)

	test("the keys also go on after receiving something, without playing by accident", function()
		local engine, _, ana = start({}, { {} })
		engine:Run(1)
		check.equal(visible(ana).Reward, true, "the welcome")
		-- One key press more than needed, as somebody in a hurry would do.
		for _ = 1, 4 do
			ana:Press(KeyCode.Space)
			engine:Run(0.1)
		end
		check.equal(visible(ana).Reward, nil)
		check.equal(world(ana).Playing, false, "it has started by accident")
		engine:Run(1)
		ana:Press(KeyCode.Space)
		engine:Run(0.5)
		check.equal(world(ana).Playing, true)
		checkQuiet(engine)
	end)

	test("the keys do nothing while a window is open", function()
		local engine, _, ana = start({ Data = savedData(1, KNOWN) }, { {} })
		engine:Run(1)
		play.open(engine, ana, "Settings")
		engine:Run(1)
		ana:Press(KeyCode.Space)
		engine:Run(0.5)
		check.equal(world(ana).Playing, false)
		check.equal(canvas(ana).Settings.Visible, true)
	end)

	-- Playing --------------------------------------------------------------------

	test("the texts are the ones of the language and of the device", function()
		local engine, _, ana, beto, carla = start({}, {
			{ Locale = "es-mx" },
			{ Locale = "fr-fr", Touch = true },
			{ Locale = "es-es", Touch = true },
		})
		check.equal(canvas(ana).Menu.Play.Label.Text, "JUGAR")
		check.equal(canvas(beto).Menu.Play.Label.Text, "PLAY")
		play.join(engine, ana, beto, carla)
		check.equal(canvas(ana).Guide.Text.Text, "Apunta con el ratón para moverte.\nCome las luces para crecer.")
		check.equal(canvas(beto).Guide.Text.Text, "Drag your finger to move.\nEat the lights to grow.")
		check.equal(canvas(carla).Actions.Split.Label.Text, "DIVIDIR")
		check.equal(canvas(carla).Ranking.Title.Text, "CLASIFICACIÓN")
		check.equal(canvas(carla).Shield.Text, "Protección durante 3 s")
	end)

	test("the language of the games goes before that of the menus of Roblox", function()
		local _, _, ana, beto, carla, dora = start({}, {
			{ Locale = "es-es", MenuLocale = "en-us" },
			{ Locale = "en-us", MenuLocale = "es-es" },
			{ Locale = "fr-fr", MenuLocale = "es-es" }, -- there is no French
			{ Locale = "pt-br", MenuLocale = "en-us" },
		})
		check.equal(canvas(ana).Menu.Play.Label.Text, "JUGAR")
		check.equal(canvas(beto).Menu.Play.Label.Text, "PLAY")
		check.equal(canvas(carla).Menu.Play.Label.Text, "JUGAR")
		check.equal(canvas(dora).Menu.Play.Label.Text, "JOGAR")
	end)

	test("Roblox can translate what is in English, but neither the other languages nor any name", function()
		local data = savedData(1, KNOWN)
		play.fillCup(data, 0, { [71] = 900, [72] = 700 })
		play.fillCup(data, -1, { [73] = 1900, [74] = 1700 })
		play.fill(data, "BestMass1", { ["75"] = 5000 })
		local engine, server, ana, beto = start({ Wild = true, Data = data }, {
			{ Name = "Ana", Locale = "fr-fr" }, -- there is no French: it is in English
			{ Name = "Beto", Locale = "es-es" },
		})
		local names = { Name71 = 0, Name72 = 0, Name73 = 0, Name74 = 0, Name75 = 0 }
		for _, contender in world(ana).Contenders do
			names[contender.Name] = 0
		end
		check.that(names.Ana and names.Beto, "somebody is missing")
		-- The labels with the name of somebody and nothing to translate next to it.
		local function look()
			for _, label in ana.Game:GetDescendants() do
				if not label:IsA("TextLabel") then
					continue
				end
				local text = string.gsub(string.gsub(label.Text, "^%d+%.  ", ""), "  ·  .*$", "")
				if names[text] then
					names[text] += 1
					local element = label
					while element.AutoLocalize do
						element = element.Parent
						check.that(element:IsA("GuiBase2d"), `{label:GetFullName()} can be translated: {text}`)
					end
				end
			end
		end
		play.join(engine, beto)
		play.put(server, beto, { 0, 0, 3000 })
		engine:Run(2.5) -- he is the first of the ranking
		play.open(engine, ana, "Cup")
		look()
		ana:Click(canvas(ana).Cup.Content.RecordsTab)
		engine:Run(0.3)
		look()
		ana:Click(canvas(ana).Cup.Close)
		play.open(engine, ana, "Party")
		look()
		ana:Click(canvas(ana).Party.Close)
		play.join(engine, ana)
		play.put(server, ana, { 120, 0, 3000 })
		engine:Run(0.5)
		check.that(play.view(ana, "Beto"):FindFirstChild("NameTag", true), "there is nothing written on his cell")
		look()
		for name, count in names do
			check.that(count > 0 or not string.match(name, "^Name"), `{name} was not seen`)
		end
		check.that(names.Beto >= 3, "he has to be in the ranking, on a cell and in the window")
		check.equal(canvas(ana).Parent.AutoLocalize, true)
		check.equal(canvas(beto).Parent.AutoLocalize, false)
	end)

	test("the protection counts down and goes away with it", function()
		local engine, _, ana = start({}, { {} })
		play.join(engine, ana)
		local shield = canvas(ana).Shield
		local texts = {}
		for _ = 1, 40 do
			if shield.Visible and shield.Text ~= texts[#texts] then
				table.insert(texts, shield.Text)
			end
			engine:Run(0.1)
		end
		check.equal(table.concat(texts, ", "), "Protected for 3 s, Protected for 2 s, Protected for 1 s")
		check.equal(shield.Visible, false)
	end)

	test("the ranking shows the first ones and the place of the player at the end", function()
		local engine, server, ana, phone = start(
			{ Wild = true },
			{ {}, { Touch = true, Screen = Vector2.new(844, 390) } }
		)
		play.join(engine, ana, phone)
		play.put(server, ana, { 500, 0, 21 })
		play.put(server, phone, { -500, 0, 6000 })
		engine:Run(2.5)
		local rows = ranking(ana)
		check.equal(#rows, 11)
		for index = 1, 10 do
			check.equal(rows[index].Place, index)
			check.equal(rows[index].IsKing, index == 1)
			check.that(index == 1 or rows[index].Mass <= rows[index - 1].Mass, "wrong order")
		end
		check.equal(rows[1].Text, "Player2")
		check.near(rows[1].Mass, play.mass(server, phone), 100)
		check.equal(rows[11].Text, "Player1")
		check.equal(rows[11].IsMe, true)
		check.that(rows[11].Place > 10, `place {rows[11].Place}`)
		check.equal(canvas(ana).Ranking.Row11.Dot.Visible, true)
		check.equal(canvas(ana).Ranking.Row1.Dot.Visible, false, "the king has a crown instead of a dot")
		-- Nobody can take a wild cell for a player.
		local colors = ana:Require("Shared/Config").Theme.Ui
		for index = 1, 11 do
			local color = canvas(ana).Ranking[`Row{index}`]:FindFirstChild("Name").TextColor3
			local isPlayer = index == 1 or index == 11
			check.equal(color, if isPlayer then colors.Text else colors.MutedText, `name of row {index}`)
		end

		-- A phone has less room: five places, and nothing else because this player is one of them.
		rows = ranking(phone)
		check.equal(#rows, 5)
		check.equal(rows[1].IsMe, true)
		checkQuiet(engine)
	end)

	test("the minimap shows the player, the king and the whirlpools where they are", function()
		local engine, server, ana, beto = start({ Pellets = 0, Hazards = true }, { {}, {} })
		play.join(engine, ana, beto)
		play.put(server, ana, { 300, -150, 100 }, { 330, -150, 60 })
		play.put(server, beto, { -240, 120, 900 })
		play.stop(ana)
		play.stop(beto)
		engine:Run(3)
		local map = canvas(ana).Minimap
		local width = 2 * play.serverWorld(server).Ground.Rules.Radius
		local function place(frame: any): (number, number)
			return (frame.Position.X.Scale - 0.5) * width, (frame.Position.Y.Scale - 0.5) * width
		end
		local dots = {}
		for _, child in map:GetChildren() do
			if child.Name == "Own" and child.Visible then
				table.insert(dots, child)
			end
		end
		check.equal(#dots, 2, "own cells")
		table.sort(dots, function(a: any, b: any)
			return a.Position.X.Scale < b.Position.X.Scale
		end)
		local pieces = play.colony(server, ana).Pieces
		table.sort(pieces, function(a: any, b: any)
			return a.X < b.X
		end)
		for index, dot in dots do
			local x, z = place(dot)
			check.near(x, pieces[index].X, 3)
			check.near(z, pieces[index].Z, 3)
		end
		check.equal(map.King.Visible, true)
		local king = play.colony(server, beto).Pieces[1]
		local x, z = place(map.King)
		check.near(x, king.X, 25, "x of the king")
		check.near(z, king.Z, 25, "z of the king")
		local eye = ana.Camera.CFrame.Position
		x, z = place(map.Screen)
		check.near(x, eye.X, 3)
		check.near(z, eye.Z, 3)
		local Whirlpools = ana:Require("Shared/Simulation/Whirlpools")
		local ground = world(ana).Ground
		local whirlpools = 0
		for _, child in map:GetChildren() do
			if child.Name == "Whirlpool" and child.Visible then
				whirlpools += 1
				local mapX, mapZ = place(child)
				local closest = math.huge
				for index = 1, Whirlpools.count(ground) do
					local realX, realZ = Whirlpools.place(ground, index, world(ana).DrawTick)
					closest = math.min(closest, math.abs(mapX - realX) + math.abs(mapZ - realZ))
				end
				check.that(closest < 3, `a whirlpool is {closest} studs away`)
			end
		end
		check.equal(whirlpools, Whirlpools.count(ground))
		checkQuiet(engine)
	end)

	test("the news say what matters, three at most, and go away", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, { Name = "Beto" } })
		play.join(engine, ana, beto)
		play.put(server, ana, { 0, 0, 500 })
		play.put(server, beto, { 200, 0, 700 })
		play.stop(ana)
		play.stop(beto)
		engine:Run(1.5)
		check.equal(table.concat(news(ana), " / "), "Beto wears the crown")
		check.equal(table.concat(news(beto), " / "), "The crown is yours. Everybody can see you!")
		engine:Run(5)
		check.equal(#news(ana), 0, "news after a while")

		play.afterRanking(engine, server)
		play.put(server, ana, { 0, 0, 1500 })
		play.put(server, beto, { 100, 0, 400 })
		engine:Run(0.4)
		play.move(server, beto, 10, 0)
		engine:Run(1.6)
		check.equal(#news(beto), 0, "news over the summary")
		check.equal(
			table.concat(news(ana), " / "),
			"You absorbed the king! / You absorbed Beto / The crown is yours. Everybody can see you!"
		)
		local NewsController = ana:Require("Client/Controllers/NewsController")
		for index = 1, 5 do
			NewsController:Say(`Number {index}`)
		end
		engine:Run(0.4)
		check.equal(table.concat(news(ana), " / "), "Number 3 / Number 4 / Number 5")
		engine:Run(5)
		check.equal(#news(ana), 0)
		checkQuiet(engine)
	end)

	-- Buttons of the touch screens ----------------------------------------------

	test("the touch buttons divide once and throw for as long as they are held", function()
		local engine, server, ana = start({ Pellets = 0 }, { { Touch = true, Screen = Vector2.new(844, 390) } })
		play.join(engine, ana)
		play.put(server, ana, { 0, 0, 600 })
		engine:Run(1)
		local buttons = canvas(ana).Actions
		local colony = play.colony(server, ana)
		-- The joystick keeps working with another finger.
		local finger = ana:Touch(200, 250)
		finger:Move(300, 250)
		local lift = ana:HoldButton(buttons.Split)
		check.equal(buttons.Split.UIStroke.Color, ana:Require("Shared/Config").Theme.Ui.AccentStart)
		engine:Run(1)
		check.equal(#colony.Pieces, 2, "cells after holding the button for a second")
		lift()
		check.equal(buttons.Split.UIStroke.Color, ana:Require("Shared/Config").Theme.Ui.Outline)
		engine:Run(0.3)
		check.equal(#colony.Pieces, 2)
		check.that(colony.Pieces[1].VX > 15, "the joystick has stopped working")
		finger:Lift()

		local mass = colony.Mass
		ana:HoldButton(buttons.Throw)() -- the shortest touch
		engine:Run(0.5)
		local cost = mass - colony.Mass
		check.between(cost, 20, 30, "mass thrown by both cells with one touch")
		lift = ana:HoldButton(buttons.Throw)
		engine:Run(1)
		lift()
		engine:Run(0.2)
		check.that(mass - colony.Mass > cost + 100, "holding it does not repeat")
		mass = colony.Mass
		engine:Run(1)
		check.that(mass - colony.Mass < 5, "it goes on after lifting the finger")
		checkQuiet(engine)
	end)

	-- End of a life ---------------------------------------------------------------

	test("a life ends with its summary, and from there it is one touch to play again", function()
		local engine, server, ana, beto = start({ Pellets = 0, Data = savedData(2, KNOWN) }, { { Name = "Ana" }, {} })
		play.join(engine, ana, beto)
		engine:Run(5)
		play.put(server, ana, { 0, 0, 1000 })
		play.put(server, beto, { 200, 0, 300 })
		play.stop(ana)
		engine:Run(1.5)
		play.colony(server, beto).Pellets = 450 -- one of the missions of that day
		play.colony(server, beto).Players = 2
		play.colony(server, beto).KingSeconds = 61
		play.put(server, ana, { 190, 0, 1000 })
		engine:Run(0.2)
		check.equal(visible(beto).Menu, nil, "the menu appears before the summary")
		engine:Run(2.3)

		local summary = canvas(beto).Summary
		check.equal(table.concat({ visible(beto).Summary and "summary", visible(beto).Menu and "menu" }), "summary")
		check.equal(summary.Heading.Text, "Ana absorbed you")
		check.equal(summary.BestMass.Value.Text, "300")
		check.equal(summary.BestPlace.Value.Text, "#2")
		check.equal(summary.Absorbed.Value.Text, "2")
		check.equal(summary.Pellets.Value.Text, "450")
		check.equal(summary.KingTime.Value.Text, "1:01")
		local minutes, seconds = string.match(summary.TimeAlive.Value.Text, "^(%d+):(%d%d)$")
		check.between(tonumber(minutes) * 60 + tonumber(seconds), 6, 9, "time alive")

		-- What it has earned.
		local profile = profileOf(beto)
		local experience = profile.Experience
		check.equal(summary.Experience.Amount.Text, `+{experience}`)
		check.equal(summary.Pass.Amount.Text, `+{profile.Month.Points}`)
		check.equal(profile.Month.Points, experience + 150, "points for the pass, with the mission")
		local perExperience = server:Require("Shared/Config").Economy.SparksPerExperience
		local sparks = math.floor(experience * perExperience) + 40 -- of the life and of the mission
		check.equal(summary.Sparks.Amount.Text, `+{sparks}`)
		check.equal(profile.Sparks, sparks + 40, "with the prize of the level")
		local done = {}
		for _, child in summary:GetChildren() do
			if child.Name == "Mission" and child.Visible then
				table.insert(done, child.Text)
			end
		end
		check.equal(table.concat(done, ", "), "Eat 450 lights: +40 sparks")
		check.equal(summary.Prizes.Visible, true)
		check.equal(summary.Prizes.Picture.Count.Text, "40")
		check.that(experience > 60, "it is not enough for a level")
		check.equal(summary.Level.Text, "LEVEL 2")
		check.equal(summary.Note.Text, "Level 2!   New: Dots")
		local _, rest, needed = server:Require("Shared/Progress/Levels").of(experience)
		check.near(summary.Bar.Fill.Size.X.Scale, rest / needed, 1e-6)

		beto:Click(summary.PlayAgain)
		engine:Run(1)
		check.equal(world(beto).Playing, true)
		check.equal(visible(beto).Summary, nil)

		-- The second life is the best one.
		play.put(server, beto, { 400, 0, 500 })
		engine:Run(1.5)
		play.put(server, ana, { 390, 0, 1000 })
		engine:Run(2)
		check.equal(string.sub(summary.Note.Text, 1, 18), "New personal best!")
		beto:Click(summary.Menu)
		engine:Run(0.6)
		check.equal(visible(beto).Summary, nil)
		check.equal(visible(beto).Menu, true)
		check.equal(canvas(beto).Menu.Watching.Text, "Watching Ana")
		beto:Click(canvas(beto).Menu.Play)
		engine:Run(1)
		check.equal(world(beto).Playing, true)
		checkQuiet(engine)
	end)

	test("losing a life while a window is open or the connection is bad ends in the summary", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, { Ping = 0.4, Jitter = 0.1, Loss = 0.15 } })
		play.join(engine, ana, beto)
		for _ = 1, 4 do
			engine:Run(1)
			play.put(server, ana, { 0, 0, 1000 })
			play.put(server, beto, { 5, 0, 100 })
			engine:Run(4)
			local names = visible(beto)
			check.equal(names.Summary, true)
			check.equal(names.Menu, nil)
			check.equal(names.Mass, nil)
			beto:Click(canvas(beto).Summary.PlayAgain)
			engine:Run(2)
			check.equal(world(beto).Playing, true)
			check.equal(visible(beto).Summary, nil)
		end
		checkQuiet(engine)
	end)
end
