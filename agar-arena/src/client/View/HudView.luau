--!strict
--[[
	HudView
	Builds the interface: the start screen (title and play button) and what is shown while
	playing (mass and a short hint). Only layout and style; HudController decides what is
	visible and what it says.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)

local create = require(script.Parent.create)

local THEME = Config.Theme
local UI = THEME.Ui
local FONTS = THEME.Fonts

-- The layout is designed for this screen size and scaled to the real one.
local DESIGN_SIZE = Vector2.new(1280, 720)
local MIN_SCALE = 0.8
local MAX_SCALE = 1.6

local HudView = {}

export type HudView = {
	Backdrop: Frame,
	Menu: Frame,
	Play: TextButton,
	Mass: Frame,
	MassValue: TextLabel,
	Hint: TextLabel,
	SetScreenSize: (size: Vector2) -> (),
}

local function accentGradient(): Instance
	return create("UIGradient", {
		Color = ColorSequence.new(UI.AccentStart, UI.AccentEnd),
		Rotation = 15,
	})
end

local function pill(): Instance
	return create("UICorner", { CornerRadius = UDim.new(1, 0) })
end

-- Sizes are fixed: letting Roblox size texts by their content is unreliable inside a
-- scaled canvas. A text longer than its label is still drawn complete.
local function text(properties: { [string]: any }, children: { any }?): TextLabel
	local label = create("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundTransparency = 1,
		TextColor3 = UI.Text,
	}, children)
	for name, value in properties do
		label[name] = value
	end
	return label
end

-- Grows under the cursor and shrinks while pressed.
local function animateButton(button: TextButton)
	local scale = create("UIScale", { Parent = button })
	local info = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	local function animateOn(event: RBXScriptSignal, value: number)
		event:Connect(function()
			TweenService:Create(scale, info, { Scale = value }):Play()
		end)
	end
	animateOn(button.MouseEnter, 1.06)
	animateOn(button.MouseLeave, 1)
	animateOn(button.MouseButton1Down, 0.96)
	animateOn(button.MouseButton1Up, 1.06)
end

local function buildPlayButton(strings: { [string]: string }): TextButton
	-- The gradient of a button also tints its text, so the text is a separate label.
	local button = create("TextButton", {
		Name = "Play",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0.5, 80),
		Size = UDim2.fromOffset(240, 64),
		BackgroundColor3 = Color3.new(1, 1, 1),
		AutoButtonColor = false,
		Text = "",
	}, {
		pill(),
		accentGradient(),
		text({
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1, 1),
			Font = FONTS.Strong,
			TextSize = 24,
			TextColor3 = UI.AccentText,
			Text = strings.Play,
		}),
	})
	animateButton(button)
	return button
end

local function buildMenu(strings: { [string]: string }, play: TextButton): Frame
	return create(
		"Frame",
		{
			Name = "Menu",
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
		},
		{
			text({
				Name = "Title",
				Position = UDim2.new(0.5, 0, 0.5, -64),
				Size = UDim2.fromOffset(560, 100), -- as wide as the text, for the gradient
				Font = FONTS.Display,
				TextSize = 88,
				TextColor3 = Color3.new(1, 1, 1),
				Text = Config.Game.Title,
			}, { accentGradient() }),
			text({
				Name = "Tagline",
				Position = UDim2.new(0.5, 0, 0.5, -6),
				Size = UDim2.fromOffset(560, 30),
				Font = FONTS.Body,
				TextSize = 21,
				TextColor3 = UI.MutedText,
				Text = strings.Tagline,
			}),
			play,
			text({
				Name = "Version",
				Position = UDim2.new(0.5, 0, 1, -26),
				Size = UDim2.fromOffset(200, 20),
				Font = FONTS.Body,
				TextSize = 13,
				TextColor3 = UI.MutedText,
				TextTransparency = 0.4,
				Text = `v{Config.Game.Version}`,
			}),
		} :: { any }
	)
end

local function buildMass(strings: { [string]: string }, value: TextLabel): Frame
	return create("Frame", {
		Name = "Mass",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -22),
		Size = UDim2.fromOffset(164, 44),
		BackgroundColor3 = UI.Panel,
		BackgroundTransparency = UI.PanelTransparency,
	}, {
		pill(),
		create("UIStroke", { Color = UI.Outline, Thickness = 1.5, Transparency = 0.4 }),
		text({
			Name = "Caption",
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.new(1, -48, 1, 0),
			Font = FONTS.Body,
			TextSize = 13,
			TextColor3 = UI.MutedText,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = strings.Mass,
		}),
		value,
	})
end

function HudView.new(parent: Instance, strings: { [string]: string }): HudView
	local backdrop = create("Frame", {
		Name = "Backdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = THEME.Arena.Void,
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
	})
	create("ScreenGui", {
		Name = "Backdrop",
		ScreenInsets = Enum.ScreenInsets.None,
		ResetOnSpawn = false,
		DisplayOrder = 1,
	}, { backdrop }).Parent =
		parent

	local play = buildPlayButton(strings)
	local menu = buildMenu(strings, play)
	local massValue = text({
		Name = "Value",
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -48, 1, 0),
		Font = FONTS.Strong,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local mass = buildMass(strings, massValue)
	local hint = text({
		Name = "Hint",
		Position = UDim2.new(0.5, 0, 1, -94),
		Size = UDim2.fromOffset(560, 28),
		Font = FONTS.Body,
		TextSize = 18,
	}, {
		create("UIStroke", { Color = THEME.Arena.Void, Thickness = 1.5, Transparency = 0.5 }),
	})

	-- The canvas is enlarged by the inverse of the scale, so it always fills the screen.
	local scale = create("UIScale", {})
	local canvas = create("Frame", {
		Name = "Canvas",
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
	}, { scale, menu, mass, hint })
	create("ScreenGui", {
		Name = "Hud",
		-- Clear of notches, but centred on the whole screen.
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		ResetOnSpawn = false,
		DisplayOrder = 2,
	}, { canvas }).Parent =
		parent

	return {
		Backdrop = backdrop,
		Menu = menu,
		Play = play,
		Mass = mass,
		MassValue = massValue,
		Hint = hint,
		SetScreenSize = function(size: Vector2)
			local fit = math.min(size.X / DESIGN_SIZE.X, size.Y / DESIGN_SIZE.Y)
			scale.Scale = math.clamp(fit, MIN_SCALE, MAX_SCALE)
			canvas.Size = UDim2.fromScale(1 / scale.Scale, 1 / scale.Scale)
		end,
	}
end

return HudView
