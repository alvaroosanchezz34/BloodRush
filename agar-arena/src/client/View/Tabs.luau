--!strict
--[[
	Tabs
	A row of buttons of which one is chosen: the parts of a window.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Ui = require(script.Parent.Ui)

local COLORS = Config.Theme.Ui
local FONTS = Config.Theme.Fonts

export type Tabs = {
	Buttons: { TextButton },
	Notes: { TextLabel }, -- a second line in each one, empty at first
	Dots: { Frame }, -- hidden at first
	Set: (index: number) -> (), -- marks the chosen one
}

local Tabs = {}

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
	local tabs: Tabs = { Buttons = {}, Notes = {}, Dots = {}, Set = function() end }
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
		button.Activated:Connect(function()
			choose(index)
		end)
		tabs.Buttons[index], tabs.Notes[index], tabs.Dots[index] = button, note, dot
		outlines[index] = outline
	end
	tabs.Set = function(chosen: number)
		for index, button in tabs.Buttons do
			local isChosen = index == chosen
			button.BackgroundTransparency = if isChosen then 0.35 else 0.85
			outlines[index].Color = if isChosen then COLORS.AccentStart else COLORS.Outline
			outlines[index].Transparency = if isChosen then 0 else 0.5
		end
	end
	return tabs
end

return Tabs
