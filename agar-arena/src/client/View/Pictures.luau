--!strict
--[[
	Pictures
	Drawings for the interface made of plain frames, from the same data with which things
	are drawn in the arena: the picture of a skin is exactly the cell that others will see.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local CrownBlueprint = require(script.Parent.CrownBlueprint)
local Ui = require(script.Parent.Ui)
local create = require(script.Parent.create)
local tone = require(script.Parent.tone)

local THEME = Config.Theme
local STYLE = THEME.CellStyle
local CENTER = Vector2.new(0.5, 0.5)

local Pictures = {}

-- Everything is given as fractions of the width of the picture, from its centre.
local function round(parent: Instance, x: number, z: number, diameter: number, color: Color3, level: number): Frame
	return Ui.circle({
		Position = UDim2.fromScale(0.5 + x, 0.5 + z),
		Size = UDim2.fromScale(diameter, diameter),
		BackgroundColor3 = color,
		ZIndex = level,
		Parent = parent,
	})
end

local function box(
	parent: Instance,
	x: number,
	z: number,
	width: number,
	length: number,
	degrees: number,
	color: Color3,
	level: number
)
	create("Frame", {
		AnchorPoint = CENTER,
		Position = UDim2.fromScale(0.5 + x, 0.5 + z),
		Size = UDim2.fromScale(width, length),
		Rotation = degrees,
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = level,
		Parent = parent,
	})
end

-- Draws a cell with this skin and colour inside `parent`, which has to be square and
-- empty. A picture without colour looks like something that is still locked.
function Pictures.cell(parent: GuiObject, skinIndex: number, color: Color3)
	local skin = Config.Skins[skinIndex]
	round(parent, 0, 0, 1, tone(color, -STYLE.MembraneShade), 1)
	round(parent, 0, 0, STYLE.Body, color, 2)
	for _, shape in skin.Shapes do
		-- The radius of the cell is half of the picture.
		local x, z = shape.X / 2, shape.Z / 2
		if shape.Round then
			round(parent, x, z, shape.Width / 2, tone(color, shape.Tone), 2 + shape.Layer)
		else
			local width, length = shape.Width / 2, shape.Length / 2
			box(parent, x, z, width, length, shape.Angle, tone(color, shape.Tone), 2 + shape.Layer)
		end
	end
	if skin.Core then
		round(parent, 0, 0, STYLE.Core, tone(color, STYLE.CoreTint), 5)
	end
	local offset = -STYLE.GlossOffset / 2
	local gloss = round(parent, offset, offset, STYLE.Gloss, Color3.new(1, 1, 1), 6)
	gloss.BackgroundTransparency = STYLE.GlossTransparency
end

-- Draws the crown inside `parent`, which has to be square.
function Pictures.crown(parent: GuiObject)
	for _, shape in CrownBlueprint do
		local color = if shape.Jewel then THEME.Jewel else THEME.Crown
		if shape.Round then
			round(parent, shape.X, shape.Z, shape.Width, color, shape.Layer)
		else
			box(parent, shape.X, shape.Z, shape.Width, shape.Length, shape.Angle, color, shape.Layer)
		end
	end
end

-- The icons of the two actions, and of the help.
function Pictures.divide(parent: GuiObject, color: Color3)
	round(parent, -0.17, 0, 0.44, color, 1)
	round(parent, 0.21, 0, 0.36, color:Lerp(Color3.new(1, 1, 1), 0.4), 2)
end

function Pictures.throw(parent: GuiObject, color: Color3)
	round(parent, -0.18, 0.12, 0.5, color, 1)
	round(parent, 0.17, -0.12, 0.2, THEME.Thrown, 2)
	round(parent, 0.35, -0.24, 0.14, THEME.Thrown, 2)
end

function Pictures.eat(parent: GuiObject, color: Color3)
	round(parent, -0.12, 0, 0.52, color, 1)
	for index, food in { THEME.Food[1][1], THEME.Food[2][1], THEME.Food[3][1] } do
		round(parent, 0.34, (index - 2) * 0.24, 0.12, food, 2)
	end
end

function Pictures.absorb(parent: GuiObject, color: Color3)
	round(parent, -0.08, 0, 0.68, color, 1)
	round(parent, 0.28, 0, 0.24, THEME.Cells[3], 2)
end

-- A cell of somebody else, with its name in the colour of the wild ones.
function Pictures.wild(parent: GuiObject)
	round(parent, 0, -0.12, 0.6, THEME.Cells[4], 1)
	local name = round(parent, 0, 0.37, 0.7, THEME.Ui.MutedText, 1)
	name.Size = UDim2.fromScale(0.7, 0.13)
end

function Pictures.crystal(parent: GuiObject)
	for index = 1, 3 do
		box(parent, 0, 0, 0.42, 0.73, index * 60 + 30, THEME.Crystal.Heart, 1)
		box(parent, 0, 0, 0.4, 0.69, index * 60, THEME.Crystal.Outer, 2)
		box(parent, 0, 0, 0.24, 0.42, index * 60 + 30, THEME.Crystal.Inner, 3)
	end
	round(parent, 0, 0, 0.16, THEME.Crystal.Heart, 4)
end

function Pictures.whirlpool(parent: GuiObject)
	local colors = THEME.Whirlpool
	round(parent, 0, 0, 0.86, colors.Edge:Lerp(colors.Arm, 0.35), 1)
	round(parent, 0.03, 0.02, 0.6, colors.Edge, 2)
	round(parent, -0.02, 0.02, 0.4, colors.Arm:Lerp(colors.ArmTip, 0.4), 3)
	round(parent, 0.02, 0, 0.26, colors.Eye, 4)
end

return Pictures
