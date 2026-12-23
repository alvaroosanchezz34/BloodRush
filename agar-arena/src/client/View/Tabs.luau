--!strict
--[[
	Tabs
	A row of buttons of which one is chosen: the parts of a window. With a gamepad they can
	also be changed from anywhere in it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local KeyView = require(script.Parent.KeyView)
local Ui = require(script.Parent.Ui)

local COLORS = Config.Theme.Ui
local FONTS = Config.Theme.Fonts
local KEY_SIZE = 20

export type Tabs = {
	Buttons: { TextButton },
	Notes: { TextLabel }, -- a second line in each one, empty at first
	Dots: { Frame }, -- hidden at first
	Set: (index: number) -> (), -- marks the chosen one
	Turn: (step: number) -> TextButton, -- chooses the one that is that far. Returns its button
}

local Tabs = {
	All = {} :: { Tabs },
}

-- `names` are for the instances and `texts` for the player. The row goes from x to
-- x + width.
function Tabs.new(
	parent: Instance,
	names: { string },
	texts: { string },
	x: number,
	width: number,
	height: number,
	choose: (index: number) -> ()
): Tabs
	local gap = 6
	local each = (width - (#names - 1) * gap) / #names
	local current = 1
	local tabs: Tabs = {
		Buttons = {},
		Notes = {},
		Dots = {},
		Set = function() end,
		Turn = function()
			return nil :: any
		end,
	}
	local outlines: { UIStroke } = {}
	for index, name in names do
		local outline, dot = Ui.outline(), Ui.dot({ Visible = false })
		local note = Ui.text({
			Name = "Note",
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.new(0, 0, 1, -4),
			Size = UDim2.new(1, 0, 0, 12),
			TextSize = 12,
			TextColor3 = COLORS.MutedText,
			Text = "",
		})
		local button = Ui.plainButton({
			Name = name,
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(x + (index - 1) * (each + gap) + each / 2, height / 2 + 1),
			Size = UDim2.fromOffset(each, height),
			BackgroundColor3 = COLORS.Outline,
			Parent = parent,
		}, {
			Ui.corner(12),
			outline,
			Ui.text({
				Name = "Label",
				Size = UDim2.fromScale(1, 1),
				Font = FONTS.Strong,
				TextSize = 13,
				Text = texts[index],
			}),
			note,
			dot,
		})
		Ui.onPress(button, function()
			choose(index)
		end)
		tabs.Buttons[index], tabs.Notes[index], tabs.Dots[index] = button, note, dot
		outlines[index] = outline
	end
	-- In the lower corners of the row: a little under it, not to be over a long name.
	for side, keys in { Config.Input.PreviousTab, Config.Input.NextTab } do
		KeyView.new(keys, KEY_SIZE, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(side - 1, if side == 1 then 12 else -12, 1, -2),
			ZIndex = 21,
			Parent = tabs.Buttons[if side == 1 then 1 else #names],
		})
	end
	tabs.Set = function(chosen: number)
		current = chosen
		for index, button in tabs.Buttons do
			local isChosen = index == chosen
			button.BackgroundTransparency = if isChosen then 0.35 else 0.85
			outlines[index].Color = if isChosen then COLORS.AccentStart else COLORS.Outline
			outlines[index].Transparency = if isChosen then 0 else 0.5
		end
	end
	tabs.Turn = function(step: number): TextButton
		local index = (current - 1 + step) % #names + 1
		Ui.Clicked:Fire()
		choose(index)
		return tabs.Buttons[index]
	end
	table.insert(Tabs.All, tabs)
	return tabs
end

return Tabs
