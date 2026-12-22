--!strict
--[[
	SkinsWindow
	All the skins, the locked ones with what has to be done to get them, and the colours.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Choices = require(Shared.Progress.Choices)

local Pictures = require(script.Parent.Pictures)
local Ui = require(script.Parent.Ui)
local WindowView = require(script.Parent.WindowView)
local say = require(script.Parent.say)

local COLORS = Config.Theme.Ui
local CELLS = Config.Theme.Cells
local FONTS = Config.Theme.Fonts
local LOCKED_COLOR = Color3.fromRGB(72, 80, 118)

local COLUMNS = 8
local CARD_WIDTH, CARD_HEIGHT, CARD_GAP = 84, 108, 10
local PICTURE_SIZE = 58
local SWATCH_SIZE, SWATCH_GAP = 40, 13
local WIDTH = COLUMNS * (CARD_WIDTH + CARD_GAP) - CARD_GAP + 52
local COLORS_TOP = math.ceil(#Config.Skins / COLUMNS) * (CARD_HEIGHT + CARD_GAP) + 6
local HEIGHT = COLORS_TOP + 30 + SWATCH_SIZE + 6

type Card = {
	Picture: Frame,
	Outline: UIStroke,
	Caption: TextLabel,
	DrawnColor: Color3?, -- with which the picture is drawn now
}

export type SkinsWindow = {
	Window: WindowView.WindowView,
	-- `ownColor` is the colour that the player has when they have not chosen any.
	Show: (profile: Choices.Profile, ownColor: Color3) -> (),
}

local SkinsWindow = {}

-- What a skin asks for, for example "Level 10".
local function requirement(skin: any): string
	local kind, value = skin.Unlock.Kind, skin.Unlock.Value
	return say("Unlock" .. kind, { value = if kind == "KingSeconds" then math.ceil(value / 60) else value })
end

function SkinsWindow.new(parent: Instance, choose: (name: string, value: any) -> ()): SkinsWindow
	local window = WindowView.new(parent, "Skins", WIDTH, HEIGHT)
	local cards: { Card } = {}
	for index, skin in Config.Skins do
		local column, row = (index - 1) % COLUMNS, math.floor((index - 1) / COLUMNS)
		local picture = Ui.group({
			Name = "Picture",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 12),
			Size = UDim2.fromOffset(PICTURE_SIZE, PICTURE_SIZE),
		})
		local caption = Ui.text({
			Name = "Caption",
			Position = UDim2.new(0, 2, 1, -28),
			Size = UDim2.new(1, -4, 0, 18),
			Font = FONTS.Strong,
			TextSize = 12,
			TextTruncate = Enum.TextTruncate.AtEnd,
		})
		local outline = Ui.outline()
		local button = Ui.plainButton({
			Name = skin.Id,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(
				2 + column * (CARD_WIDTH + CARD_GAP) + CARD_WIDTH / 2,
				2 + row * (CARD_HEIGHT + CARD_GAP) + CARD_HEIGHT / 2
			),
			Size = UDim2.fromOffset(CARD_WIDTH, CARD_HEIGHT),
			BackgroundColor3 = COLORS.Outline,
			BackgroundTransparency = 0.82,
			Parent = window.Content,
		}, { Ui.corner(12), outline, picture, caption })
		button.Activated:Connect(function()
			choose("Skin", skin.Id)
		end)
		cards[index] = { Picture = picture, Outline = outline, Caption = caption, DrawnColor = nil }
	end

	Ui.text({
		Name = "ColorTitle",
		Position = UDim2.fromOffset(2, COLORS_TOP),
		Size = UDim2.fromOffset(300, 20),
		Font = FONTS.Strong,
		TextSize = 14,
		TextColor3 = COLORS.MutedText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = say("Color"),
		Parent = window.Content,
	})
	-- The first one, 0, lets the server choose.
	local swatches: { [number]: UIStroke } = {}
	local count = #CELLS
	for color = 0, count do
		local outline = Ui.outline(0)
		local button = Ui.plainButton({
			Name = `Color{color}`,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(
				4 + color * (SWATCH_SIZE + SWATCH_GAP) + SWATCH_SIZE / 2,
				COLORS_TOP + 28 + SWATCH_SIZE / 2
			),
			Size = UDim2.fromOffset(SWATCH_SIZE, SWATCH_SIZE),
			BackgroundColor3 = if color == 0 then COLORS.Panel else CELLS[color],
			BackgroundTransparency = 0,
			Parent = window.Content,
		}, { Ui.pill(), outline })
		if color == 0 then
			Ui.text({ Size = UDim2.fromScale(1, 1), Font = FONTS.Strong, TextSize = 13, Text = "AUTO", Parent = button })
			button.Size = UDim2.fromOffset(SWATCH_SIZE + 14, SWATCH_SIZE)
			button.Position -= UDim2.fromOffset(-5, 0)
		else
			button.Position += UDim2.fromOffset(16, 0)
		end
		button.Activated:Connect(function()
			choose("Color", color)
		end)
		swatches[color] = outline
	end

	return {
		Window = window,
		Show = function(profile: Choices.Profile, ownColor: Color3)
			local color = if profile.Color ~= 0 then CELLS[profile.Color] else ownColor
			for index, card in cards do
				local skin = Config.Skins[index]
				local unlocked = Choices.isUnlocked(index, profile)
				local wanted = if unlocked then color else LOCKED_COLOR
				if card.DrawnColor ~= wanted then
					card.DrawnColor = wanted
					card.Picture:ClearAllChildren()
					Pictures.cell(card.Picture, index, wanted)
				end
				local chosen = profile.Skin == skin.Id
				card.Outline.Color = if chosen then COLORS.AccentStart else COLORS.Outline
				card.Outline.Thickness = if chosen then 3 else 1.5
				card.Caption.Text = if unlocked then say("Skin" .. skin.Id) else requirement(skin)
				card.Caption.TextColor3 = if unlocked then COLORS.Text else COLORS.MutedText
			end
			for index, outline in swatches do
				local chosen = profile.Color == index
				outline.Color = if chosen then COLORS.Text else COLORS.Outline
				outline.Thickness = if chosen then 3 else 1.5
			end
		end,
	}
end

return SkinsWindow
