--!strict
--[[
	MenuView
	The start screen: the title, the button to play, the level of the player and the
	buttons that open the windows. Only layout and style; MenuController does the rest.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Ui = require(script.Parent.Ui)
local say = require(script.Parent.say)

local COLORS = Config.Theme.Ui
local FONTS = Config.Theme.Fonts
local WINDOWS = { "Skins", "Records", "Settings", "Help" }
local TAB_WIDTH, TAB_GAP = 156, 12

export type MenuView = {
	Frame: Frame,
	Play: TextButton,
	Tabs: { [string]: TextButton }, -- by the name of the window that they open
	Watching: TextLabel,
	Notice: TextLabel,
	SetLevel: (level: number, experience: number, needed: number) -> (),
}

local MenuView = {}

local function centered(y: number, properties: { [string]: any }): { [string]: any }
	properties.AnchorPoint = Vector2.new(0.5, 0.5)
	properties.Position = UDim2.new(0.5, 0, 0.5, y)
	return properties
end

function MenuView.new(parent: Instance): MenuView
	local play = Ui.button("Accent", say("Play"), {
		Name = "Play",
		Position = UDim2.new(0.5, 0, 0.5, 12),
		Size = UDim2.fromOffset(248, 64),
	})
	local bar, fill = Ui.bar({
		Name = "LevelBar",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 86),
		Size = UDim2.fromOffset(248, 7),
	})
	local levelText = Ui.text(centered(70, {
		Name = "Level",
		Size = UDim2.fromOffset(248, 20),
		Font = FONTS.Strong,
		TextSize = 13,
		TextXAlignment = Enum.TextXAlignment.Left,
	}))
	local experienceText = Ui.text(centered(70, {
		Name = "Experience",
		Size = UDim2.fromOffset(248, 20),
		TextSize = 13,
		TextColor3 = COLORS.MutedText,
		TextXAlignment = Enum.TextXAlignment.Right,
	}))
	local notice = Ui.text(centered(178, {
		Name = "Notice",
		Size = UDim2.fromOffset(560, 20),
		TextSize = 13,
		TextColor3 = COLORS.MutedText,
		Text = "",
	}))
	local watching = Ui.text({
		Name = "Watching",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 14),
		Size = UDim2.fromOffset(500, 20),
		TextSize = 14,
		TextColor3 = COLORS.MutedText,
		Text = "",
	})

	local children: { any } = {
		-- As wide as the text, for the gradient.
		Ui.text(
			centered(-114, {
				Name = "Title",
				Size = UDim2.fromOffset(660, 100),
				Font = FONTS.Display,
				TextSize = 88,
				TextColor3 = Color3.new(1, 1, 1),
				Text = Config.Game.Title,
			}),
			{ Ui.gradient() }
		),
		Ui.text(centered(-56, {
			Name = "Tagline",
			Size = UDim2.fromOffset(560, 30),
			TextSize = 20,
			TextColor3 = COLORS.MutedText,
			Text = say("Tagline"),
		})),
		play,
		levelText,
		experienceText,
		bar,
		notice,
		watching,
		Ui.text({
			Name = "Version",
			AnchorPoint = Vector2.one,
			Position = UDim2.new(1, -18, 1, -16),
			Size = UDim2.fromOffset(100, 20),
			TextSize = 12,
			TextColor3 = COLORS.MutedText,
			TextTransparency = 0.4,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = `v{Config.Game.Version}`,
		}),
	}
	local tabs: { [string]: TextButton } = {}
	for index, name in WINDOWS do
		local x = (index - (#WINDOWS + 1) / 2) * (TAB_WIDTH + TAB_GAP)
		tabs[name] = Ui.button("Quiet", say(name), {
			Name = name,
			Position = UDim2.new(0.5, x, 0.5, 136),
			Size = UDim2.fromOffset(TAB_WIDTH, 42),
		})
		table.insert(children, tabs[name])
	end

	return {
		Frame = Ui.group({ Name = "Menu", Size = UDim2.fromScale(1, 1), Parent = parent }, children),
		Play = play,
		Tabs = tabs,
		Watching = watching,
		Notice = notice,
		SetLevel = function(level: number, experience: number, needed: number)
			levelText.Text = say("Level", { level = level })
			experienceText.Text = `{math.floor(experience)} / {needed}`
			fill(experience / needed)
		end,
	}
end

return MenuView
