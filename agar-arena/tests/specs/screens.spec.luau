--[[
	The layout of the interface: everything has to fit on any device and in every language.
]]

local roblox = require("@lune/roblox")

local check = require("../harness/check")
local layout = require("../harness/layout")
local play = require("../harness/play")

local Vector2 = roblox.Vector2
local canvas, checkQuiet, start = play.canvas, play.quiet, play.start

local WINDOWS = { "Skins", "Records", "Settings", "Help" }

local SCREENS = {
	{ Name = "small phone", Size = Vector2.new(568, 320), Touch = true },
	{ Name = "phone", Size = Vector2.new(667, 375), Touch = true },
	{ Name = "phone with a notch", Size = Vector2.new(844, 390), Touch = true, Notch = Vector2.new(94, 21) },
	{ Name = "tablet", Size = Vector2.new(1024, 768), Touch = true },
	{ Name = "small window", Size = Vector2.new(800, 600), Touch = false },
	{ Name = "laptop", Size = Vector2.new(1366, 768), Touch = false },
	{ Name = "desktop", Size = Vector2.new(1920, 1080), Touch = false },
	{ Name = "ultrawide", Size = Vector2.new(3440, 1440), Touch = false },
}

return function(test)
	-- Opens every screen of the interface on a device. Calls `look` with each one.
	local function eachScreen(screen: any, locale: string, look: (client: any, name: string) -> ())
		local engine, server, ana, beto = start({ Wild = true, Hazards = true }, {
			{
				Screen = screen.Size,
				Touch = screen.Touch,
				Notch = screen.Notch,
				Locale = locale,
				Name = "WWWWWWWWWWWWWWWWWWWW", -- the longest name that Roblox allows
			},
			{},
		})
		look(ana, "menu")
		for _, name in WINDOWS do
			ana:Click(canvas(ana).Menu[name])
			engine:Run(0.6)
			look(ana, name)
			ana:Click(canvas(ana)[name].Close)
			engine:Run(0.6)
		end
		play.join(engine, ana, beto)
		play.put(server, ana, { 500, 0, 20 })
		play.put(server, beto, { -400, 0, 8888 })
		engine:Run(1.5)
		local NewsController = ana:Require("Client/Controllers/NewsController")
		for _ = 1, 3 do
			NewsController:Say(ana:Require("Client/View/say")("YouAreKing"))
		end
		engine:Run(0.5)
		look(ana, "game")
		play.put(server, beto, { 505, 0, 8888 })
		engine:Run(3)
		look(ana, "summary")
		checkQuiet(engine)
	end

	for _, screen in SCREENS do
		test(`everything fits on a {screen.Name}`, function()
			eachScreen(screen, "es-es", function(client: any, name: string)
				local gui = client.Player.PlayerGui.Hud
				local boxes = layout.of(gui)
				local size = gui.AbsoluteSize
				local where = `{name} on a {screen.Name}`
				for _, box in boxes do
					local instance = box.Instance
					local isScrolled = instance:FindFirstAncestorOfClass("ScrollingFrame") ~= nil
					if not isScrolled then
						check.that(
							box.Left > -1 and box.Top > -1 and box.Right < size.X + 1 and box.Bottom < size.Y + 1,
							string.format(
								"%s: %s is out of the screen (%.0f %.0f %.0f %.0f)",
								where,
								instance:GetFullName(),
								box.Left,
								box.Top,
								box.Right,
								box.Bottom
							)
						)
					end
					if instance:IsA("GuiButton") then
						local smallest = math.min(box.Right - box.Left, box.Bottom - box.Top)
						check.that(smallest >= 26, `{where}: {instance.Name} is only {smallest} pixels big`)
					end
					if instance:IsA("TextLabel") and instance.Text ~= "" then
						local pixels = instance.TextSize * box.Scale
						check.that(pixels >= 8, `{where}: "{instance.Text}" has letters of {pixels} pixels`)
					end
				end

				-- Things that have to be read or pressed at the same time do not overlap.
				local separate = {}
				local function keep(instance: any)
					if instance.Visible then
						table.insert(separate, layout.find(boxes, instance))
					end
				end
				local root = canvas(client)
				if name == "game" then
					for _, child in { root.Mass, root.Ranking, root.Minimap, root.Shield } do
						keep(child)
					end
					if screen.Touch then
						keep(root.Actions.Split)
						keep(root.Actions.Throw)
					end
				elseif name == "menu" then
					for _, child in root.Menu:GetChildren() do
						if child:IsA("TextButton") or child.Name == "LevelBar" or child.Name == "Watching" then
							keep(child)
						end
					end
				elseif name == "summary" then
					for _, child in root.Summary:GetChildren() do
						if child:IsA("GuiObject") then
							keep(child)
						end
					end
				end
				for index, box in separate do
					for other = index + 1, #separate do
						check.that(
							not layout.overlap(box, separate[other]),
							`{where}: {box.Instance.Name} is over {separate[other].Instance.Name}`
						)
					end
				end
			end)
		end)
	end

	test("every text fits in its place, in every language", function()
		-- Average width of a letter of each font, compared with its size. Measured on the
		-- same fonts with texts like these; it is an estimate with some margin.
		local WIDTHS = { GothamBlack = 0.74, GothamBold = 0.64, GothamMedium = 0.6 }
		for _, locale in { "en-us", "es-es" } do
			for _, screen in { SCREENS[3], SCREENS[7] } do
				eachScreen(screen, locale, function(client: any, name: string)
					local boxes = layout.of(client.Player.PlayerGui.Hud)
					for _, box in boxes do
						local label = box.Instance
						if label:IsA("TextLabel") and label.TextTruncate.Name == "None" then
							local letters = utf8.len(label.Text) or 0
							local length = letters * label.TextSize * WIDTHS[label.Font.Name]
							local width = (box.Right - box.Left) / box.Scale
							local lines = 1
							if label.TextWrapped then
								-- Lines are cut between words, so part of each one is lost.
								lines = math.floor((box.Bottom - box.Top) / box.Scale / label.TextSize / 1.15)
								width *= 0.92
							end
							check.that(
								length <= width * lines + 1,
								`{name}, {locale}: "{label.Text}" needs {length} pixels and has {width * lines}`
							)
						end
					end
				end)
			end
		end
	end)
end
