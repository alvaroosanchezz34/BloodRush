--!strict
--[[
	HelpWindow
	The whole game in a few lines, each with a picture.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Pictures = require(script.Parent.Pictures)
local Ui = require(script.Parent.Ui)
local WindowView = require(script.Parent.WindowView)
local say = require(script.Parent.say)

local WIDTH = 660
local ROW_HEIGHT = 52
local ICON_SIZE = 40
local CELL_COLOR = Config.Paints[2].Color

local LINES: { { Text: string, Draw: (parent: GuiObject, color: Color3) -> () } } = {
	{ Text = "HelpGrow", Draw = Pictures.eat },
	{ Text = "HelpAbsorb", Draw = Pictures.absorb },
	{ Text = "HelpSplit", Draw = Pictures.divide },
	{ Text = "HelpThrow", Draw = Pictures.throw },
	{ Text = "HelpCrystal", Draw = Pictures.crystal },
	{ Text = "HelpWhirlpool", Draw = Pictures.whirlpool },
	{ Text = "HelpKing", Draw = Pictures.crown },
	{ Text = "HelpWild", Draw = Pictures.wild },
	{
		Text = "HelpGroup",
		Draw = function(parent: GuiObject)
			Pictures.icon(parent, "Friends")
		end,
	},
	{
		Text = "HelpCup",
		Draw = function(parent: GuiObject)
			Pictures.icon(parent, "Cup")
		end,
	},
	{ Text = "HelpLooks", Draw = Pictures.dressed },
}

local HelpWindow = {}

function HelpWindow.new(parent: Instance): WindowView.WindowView
	local window = WindowView.new(parent, "Help", WIDTH, #LINES * ROW_HEIGHT)
	for index, line in LINES do
		local icon = Ui.group({
			Name = "Icon",
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 2, 0.5, 0),
			Size = UDim2.fromOffset(ICON_SIZE, ICON_SIZE),
		})
		line.Draw(icon, CELL_COLOR)
		Ui.group({
			Name = line.Text,
			Position = UDim2.fromOffset(0, (index - 1) * ROW_HEIGHT),
			Size = UDim2.new(1, -14, 0, ROW_HEIGHT),
			Parent = window.Content,
		}, {
			icon,
			Ui.text({
				Name = "Text",
				Position = UDim2.fromOffset(ICON_SIZE + 20, 0),
				Size = UDim2.new(1, -ICON_SIZE - 20, 1, 0),
				TextSize = 15,
				TextWrapped = true,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = say(line.Text, { count = Config.Cup.Places }),
			}),
		})
	end
	return window
end

return HelpWindow
