--!strict
--[[
	SummaryView
	What is shown when a life or a round ends: how it was, what it has earned and what has
	been completed with it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Goods = require(Shared.Config.Goods)
local Levels = require(Shared.Progress.Levels)

local Pictures = require(script.Parent.Pictures)
local Showcase = require(script.Parent.Showcase)
local Ui = require(script.Parent.Ui)
local say = require(script.Parent.say)

local COLORS = Config.Theme.Ui
local FONTS = Config.Theme.Fonts
local WIDTH, HEIGHT = 620, 412
local FILL_SECONDS = 1.1
local FIGURES_TOP, FIGURE_HEIGHT = 80, 58
local GAINS_TOP = 204
local GAIN_WIDTH, GAIN_HEIGHT, GAIN_GAP = 128, 32, 10
-- What a life can give, with its icon. Experience has none.
local GAINS = { "Experience", "Sparks", "Pass", "Cup" }
local EXTRAS_TOP = 282
local LINES = 3 -- of missions

-- The figures, in rows of three.
local FIGURES = { "BestMass", "BestPlace", "TimeAlive", "Absorbed", "Pellets", "KingTime" }

export type Summary = {
	Title: string,
	IsVictory: boolean,
	Notes: { string }, -- what is worth celebrating
	Life: Levels.Life,
	Earned: number, -- experience
	Sparks: number,
	Points: number, -- for the pass
	Cup: number, -- points that it has added to the ones of this week
	Experience: number, -- in total, with what has been earned
	Missions: { string }, -- the ones that it has finished
	Prizes: { Goods.Good }, -- for the levels reached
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
		BestMass = Ui.number(life.BestMass),
		BestPlace = if life.BestPlace > 0 then `#{life.BestPlace}` else "-",
		TimeAlive = Ui.duration(life.Seconds),
		Absorbed = tostring(life.Players + life.Wild),
		Pellets = Ui.number(life.Pellets),
		KingTime = Ui.duration(life.KingSeconds),
	}
end

-- One of the things that it has earned.
local function newGain(name: string): (Frame, TextLabel)
	local holder: any
	if name ~= "Experience" then
		holder = Ui.group({ Size = UDim2.fromOffset(20, 20) })
		Pictures.icon(holder, name)
	else
		holder = Ui.text({
			Size = UDim2.fromOffset(24, 20),
			Font = FONTS.Display,
			TextSize = 14,
			TextColor3 = COLORS.AccentStart,
			Text = "XP",
		})
	end
	holder.Name = "Icon"
	holder.AnchorPoint = Vector2.new(0, 0.5)
	holder.Position = UDim2.new(0, 14, 0.5, 0)
	local amount = Ui.text({
		Name = "Amount",
		Position = UDim2.fromOffset(38, 0),
		Size = UDim2.new(1, -48, 1, 0),
		Font = FONTS.Strong,
		TextSize = 16,
	})
	return Ui.panel({
		Name = name,
		Size = UDim2.fromOffset(GAIN_WIDTH, GAIN_HEIGHT),
		BackgroundColor3 = COLORS.Outline,
		BackgroundTransparency = 0.8,
	}, { Ui.pill(), holder, amount }),
		amount
end

function SummaryView.new(parent: Instance): SummaryView
	local scale = Instance.new("UIScale")
	local fitted = 1 -- scale with which it fits in the screen
	local heading = line("Heading", 16, 36, { Font = FONTS.Strong, TextSize = 24 })
	local note = line("Note", 51, 20, { Font = FONTS.Strong, TextSize = 14, TextColor3 = COLORS.Gold })
	local levelText = line("Level", 242, 18, { TextSize = 13, TextColor3 = COLORS.MutedText })
	local bar, fill = Ui.bar({
		Position = UDim2.new(0.5, -150, 0, 264),
		Size = UDim2.fromOffset(300, 7),
	})
	local playAgain = Ui.button("Accent", say("PlayAgain"), {
		Name = "PlayAgain",
		SelectionOrder = -1,
		Position = UDim2.new(0.5, 74, 1, -42),
		Size = UDim2.fromOffset(250, 54),
	})
	local menu = Ui.button("Quiet", say("Menu"), {
		Name = "Menu",
		Position = UDim2.new(0.5, -138, 1, -42),
		Size = UDim2.fromOffset(150, 48),
	})
	local prizes = Showcase.new({ Name = "Prizes", Size = UDim2.fromOffset(150, 48) })
	local children: { any } =
		{ Ui.corner(20), Ui.outline(), scale, heading, note, levelText, bar, playAgain, menu, prizes.Frame }

	local gains: { { Frame: Frame, Amount: TextLabel } } = {}
	for index, name in GAINS do
		local frame, amount = newGain(name)
		gains[index] = { Frame = frame, Amount = amount }
		table.insert(children, frame)
	end
	local missions: { TextLabel } = {}
	for index = 1, LINES do
		missions[index] = Ui.text({
			Name = "Mission",
			TextSize = 13,
			TextColor3 = COLORS.Positive,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		table.insert(children, missions[index])
	end
	local values: { [string]: TextLabel } = {}
	for index, name in FIGURES do
		local column, row = (index - 1) % 3, math.floor((index - 1) / 3)
		values[name] = Ui.text({
			Name = "Value",
			Size = UDim2.new(1, 0, 0, 26),
			Font = FONTS.Strong,
			TextSize = 23,
		})
		table.insert(
			children,
			Ui.group({
				Name = name,
				Position = UDim2.new(column / 3, 0, 0, FIGURES_TOP + row * FIGURE_HEIGHT),
				Size = UDim2.new(1 / 3, 0, 0, 48),
			}, {
				values[name],
				Ui.text({
					Name = "Caption",
					Position = UDim2.fromOffset(0, 27),
					Size = UDim2.new(1, 0, 0, 16),
					TextSize = 13,
					TextColor3 = COLORS.MutedText,
					Text = say(name),
				}),
			})
		)
	end

	-- In the order of GAINS. A life that does not add anything to the cup does not show it.
	local function showGains(amounts: { number })
		local count = if amounts[#GAINS] > 0 then #GAINS else #GAINS - 1
		local left = (WIDTH - count * GAIN_WIDTH - (count - 1) * GAIN_GAP) / 2
		for index, gain in gains do
			gain.Frame.Visible = index <= count
			gain.Frame.Position = UDim2.fromOffset(left + (index - 1) * (GAIN_WIDTH + GAIN_GAP), GAINS_TOP)
			gain.Amount.Text = `+{Ui.number(amounts[index])}`
		end
	end

	-- Missions and prizes share a line: each one is in the middle when the other is missing.
	local function showExtras(done: { string }, goods: { Goods.Good })
		local hasPrizes = #goods > 0
		local width = if hasPrizes then WIDTH - 230 else WIDTH - 40
		for index, label in missions do
			label.Visible = done[index] ~= nil
			label.Text = done[index] or ""
			label.Position = UDim2.fromOffset(20, EXTRAS_TOP + (index - 1) * 18)
			label.Size = UDim2.fromOffset(width, 18)
		end
		if #done > LINES then
			missions[LINES].Text = say("AndMore", { count = #done - LINES + 1 })
		end
		prizes.Frame.Visible = hasPrizes
		if hasPrizes then
			local x = if #done > 0 then WIDTH - 190 else (WIDTH - 150) / 2
			prizes.Frame.Position = UDim2.fromOffset(x, EXTRAS_TOP + 2)
			prizes.Draw(goods, 1)
		end
	end

	return {
		Frame = Ui.panel({
			Name = "Summary",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(WIDTH, HEIGHT),
			BackgroundTransparency = 0.12,
			Visible = false,
			Parent = parent,
		}, children),
		PlayAgain = playAgain,
		Menu = menu,
		Show = function(summary: Summary)
			heading.Text = summary.Title
			heading.TextColor3 = if summary.IsVictory then COLORS.Gold else COLORS.Text
			note.Text = table.concat(summary.Notes, "   ")
			for name, value in describe(summary.Life) do
				values[name].Text = value
			end
			showGains({ summary.Earned, summary.Sparks, summary.Points, summary.Cup })
			local level, experience, needed = Levels.of(summary.Experience)
			levelText.Text = say("Level", { level = level })
			showExtras(summary.Missions, summary.Prizes)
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
