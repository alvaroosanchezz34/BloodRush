--!strict
--[[
	SummaryView
	What is shown when a life ends: who did it, how that life was and what it has earned.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Levels = require(Shared.Progress.Levels)

local Ui = require(script.Parent.Ui)
local say = require(script.Parent.say)

local COLORS = Config.Theme.Ui
local FONTS = Config.Theme.Fonts
local WIDTH, HEIGHT = 580, 384
local FILL_SECONDS = 1.1

-- The figures, in rows of three.
local FIGURES = { "BestMass", "BestPlace", "TimeAlive", "Absorbed", "Pellets", "KingTime" }

export type Summary = {
	Killer: string?, -- nil when nobody knows
	Life: Levels.Life,
	Earned: number,
	Record: boolean,
	Experience: number, -- in total, with what has been earned
	Skins: { number }, -- the ones that it has unlocked
}

export type SummaryView = {
	Frame: Frame,
	PlayAgain: TextButton,
	Menu: TextButton,
	Show: (summary: Summary) -> (),
	Fit: (screen: Vector2) -> (), -- the size of the canvas has changed
}

local SummaryView = {}

local function line(name: string, y: number, height: number, properties: { [string]: any }): TextLabel
	properties.Name = name
	properties.Position = UDim2.fromOffset(20, y)
	properties.Size = UDim2.new(1, -40, 0, height)
	return Ui.text(properties)
end

local function describe(life: Levels.Life): { [string]: string }
	return {
		BestMass = tostring(math.round(life.BestMass)),
		BestPlace = if life.BestPlace > 0 then `#{life.BestPlace}` else "-",
		TimeAlive = Ui.duration(life.Seconds),
		Absorbed = tostring(life.Players + life.Wild),
		Pellets = tostring(life.Pellets),
		KingTime = Ui.duration(life.KingSeconds),
	}
end

function SummaryView.new(parent: Instance): SummaryView
	local scale = Instance.new("UIScale")
	local fitted = 1 -- scale with which it fits in the screen
	local heading = line("Heading", 20, 34, { Font = FONTS.Strong, TextSize = 26 })
	local note = line("Note", 54, 22, { Font = FONTS.Strong, TextSize = 15, TextColor3 = COLORS.Gold })
	local earned = line("Earned", 232, 24, { Font = FONTS.Strong, TextSize = 18, TextColor3 = COLORS.AccentStart })
	local levelText = line("Level", 256, 18, { TextSize = 13, TextColor3 = COLORS.MutedText })
	local bar, fill = Ui.bar({
		Position = UDim2.new(0.5, -150, 0, 280),
		Size = UDim2.fromOffset(300, 7),
	})
	local playAgain = Ui.button("Accent", say("PlayAgain"), {
		Name = "PlayAgain",
		Position = UDim2.new(0.5, 74, 1, -46),
		Size = UDim2.fromOffset(250, 56),
	})
	local menu = Ui.button("Quiet", say("Menu"), {
		Name = "Menu",
		Position = UDim2.new(0.5, -138, 1, -46),
		Size = UDim2.fromOffset(150, 50),
	})
	local children: { any } =
		{ Ui.corner(20), Ui.outline(), scale, heading, note, earned, levelText, bar, playAgain, menu }

	local values: { [string]: TextLabel } = {}
	for index, name in FIGURES do
		local column, row = (index - 1) % 3, math.floor((index - 1) / 3)
		values[name] = Ui.text({
			Name = "Value",
			Size = UDim2.new(1, 0, 0, 28),
			Font = FONTS.Strong,
			TextSize = 24,
		})
		table.insert(
			children,
			Ui.group({
				Name = name,
				Position = UDim2.new(column / 3, 0, 0, 90 + row * 66),
				Size = UDim2.new(1 / 3, 0, 0, 50),
			}, {
				values[name],
				Ui.text({
					Name = "Caption",
					Position = UDim2.fromOffset(0, 28),
					Size = UDim2.new(1, 0, 0, 16),
					TextSize = 13,
					TextColor3 = COLORS.MutedText,
					Text = say(name),
				}),
			})
		)
	end

	return {
		Frame = Ui.panel({
			Name = "Summary",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(WIDTH, HEIGHT),
			BackgroundTransparency = 0.12,
			Parent = parent,
		}, children),
		PlayAgain = playAgain,
		Menu = menu,
		Show = function(summary: Summary)
			heading.Text = if summary.Killer then say("AbsorbedBy", { name = summary.Killer }) else say("LifeOver")
			for name, value in describe(summary.Life) do
				values[name].Text = value
			end
			earned.Text = say("Experience", { amount = summary.Earned })
			local before = Levels.of(summary.Experience - summary.Earned)
			local level, experience, needed = Levels.of(summary.Experience)
			levelText.Text = say("Level", { level = level })
			local notes: { string } = {}
			if summary.Record then
				table.insert(notes, say("NewRecord"))
			end
			if level > before then
				table.insert(notes, say("LevelUp", { level = level }))
			end
			for _, index in summary.Skins do
				table.insert(notes, say("NewSkin", { name = say("Skin" .. Config.Skins[index].Id) }))
			end
			note.Text = table.concat(notes, "   ")
			fill(0)
			fill(experience / needed, FILL_SECONDS)
			Ui.pop(scale, fitted)
		end,
		Fit = function(screen: Vector2)
			fitted = math.min((screen.X - 20) / WIDTH, (screen.Y - 20) / HEIGHT, 1)
			scale.Scale = fitted
		end,
	}
end

return SummaryView
