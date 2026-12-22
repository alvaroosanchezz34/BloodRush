--!strict
--[[
	Pictures
	Drawings for the interface made of plain frames, from the same data with which things
	are drawn in the arena: the picture of a skin is exactly the cell that others will see.

	Every one of them fills `parent`, which has to be square and empty.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Figure = require(Shared.Config.Figure)
local Goods = require(Shared.Config.Goods)
local Choices = require(Shared.Progress.Choices)
local Items = require(Shared.Progress.Items)

local CrownBlueprint = require(script.Parent.CrownBlueprint)
local Icons = require(script.Parent.Icons)
local Ui = require(script.Parent.Ui)
local Wear = require(script.Parent.Wear)
local create = require(script.Parent.create)

local THEME = Config.Theme
local STYLE = THEME.CellStyle
local CENTER = Vector2.new(0.5, 0.5)
local WHITE = Color3.new(1, 1, 1)

-- Levels (ZIndex) of the pieces of a cell. The hat has some under it and some over it.
local CELL_LEVEL = 5
local CORE_LEVEL = CELL_LEVEL + 8
local HAT_LEVEL = CORE_LEVEL + 2

-- Where the marks of a trail are, behind a cell that goes up and to the right.
local TRAIL_MARKS = { { 0.01, 0.06, 0.3 }, { -0.16, 0.14, 0.24 }, { -0.25, 0.3, 0.18 }, { -0.4, 0.36, 0.12 } }
local BURST_MARKS = 8

-- A cell inside of a picture: its centre and its diameter, as fractions of the picture.
export type Place = { X: number, Z: number, Size: number }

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

-- Draws some shapes with (x, z) as their centre and `unit` as their unit. `base` is the
-- colour of the ones without a colour of their own.
local function draw(
	parent: Instance,
	shapes: { Figure.Shape },
	base: Color3,
	x: number,
	z: number,
	unit: number,
	level: number
)
	for _, shape in shapes do
		local left, top, color = x + shape.X * unit, z + shape.Z * unit, Wear.ink(shape, base)
		if shape.Round then
			round(parent, left, top, shape.Width * unit, color, level + shape.Layer)
		else
			local width, length = shape.Width * unit, shape.Length * unit
			box(parent, left, top, width, length, shape.Angle, color, level + shape.Layer)
		end
	end
end

-- One of Icons. `base` is only for the ones that do not have colours of their own.
function Pictures.icon(parent: GuiObject, name: string, base: Color3?)
	draw(parent, Icons.List[name], base or WHITE, 0, 0, 1, 1)
end

-- A chest. Returns the group with the part that opens.
function Pictures.chest(parent: GuiObject, id: string): Frame
	local colors: { Color3 } = THEME.Chests[id]
	local lid, base = Icons.chest(colors[1], colors[2])
	draw(parent, base, WHITE, 0, 0, 1, 1)
	local top = Ui.group({ Name = "Lid", Size = UDim2.fromScale(1, 1), ZIndex = 8, Parent = parent })
	draw(top, lid, WHITE, 0, 0, 1, 1)
	return top
end

-- How far a hat gets over the cell, in diameters of the cell.
local function heightOf(hat: any): number
	local highest = 0
	for _, shape: Figure.Shape in hat.Shapes do
		local half = if shape.Round
			then shape.Width / 2
			else (math.abs(math.sin(math.rad(shape.Angle))) * shape.Width + math.abs(
				math.cos(math.rad(shape.Angle))
			) * shape.Length) / 2
		highest = math.max(highest, half - shape.Z)
	end
	return highest * hat.Width
end

-- A cell with everything that it wears. `team` is 0 when there are none. Without a place it
-- is as big as it fits.
function Pictures.cell(parent: GuiObject, outfit: Choices.Outfit, team: number, place: Place?)
	local colors = Wear.colors(outfit, team)
	local skin, hat = Config.Skins[outfit.Skin], Config.Hats[outfit.Hat]
	local at: Place = place or { X = 0, Z = 0, Size = 1 }
	if place == nil and hat then
		local size = math.min(1 / (1 + heightOf(hat)), 1 / math.max(hat.Width, 1))
		at = { X = 0, Z = (1 - size) / 2, Size = size }
	end
	local x, z, radius = at.X, at.Z, at.Size / 2
	if hat then
		local over: { Figure.Shape }, under: { Figure.Shape } = {}, {}
		for _, shape in hat.Shapes do
			table.insert(if shape.Layer > 0 then over else under, shape)
		end
		local unit = hat.Width * at.Size
		draw(parent, under, WHITE, x, z - radius, unit, CELL_LEVEL)
		draw(parent, over, WHITE, x, z - radius, unit, HAT_LEVEL)
	end
	round(parent, x, z, at.Size, colors.Rim, CELL_LEVEL)
	local body = round(parent, x, z, at.Size * STYLE.Body, colors.Body, CELL_LEVEL + 1)
	if colors.Cycle then
		-- All the colours through which it goes, at once.
		body.BackgroundColor3 = WHITE
		local points: { ColorSequenceKeypoint } = {}
		for index, color in colors.Cycle do
			table.insert(points, ColorSequenceKeypoint.new((index - 1) / (#colors.Cycle - 1), color))
		end
		create("UIGradient", { Color = ColorSequence.new(points), Rotation = 45, Parent = body })
	end
	draw(parent, skin.Shapes, colors.Body, x, z, radius, CELL_LEVEL + 1)
	if skin.Core then
		round(parent, x, z, at.Size * STYLE.Core, colors.Core, CORE_LEVEL)
	end
	local offset = STYLE.GlossOffset * radius
	local gloss = round(parent, x - offset, z - offset, at.Size * STYLE.Gloss, WHITE, CORE_LEVEL + 1)
	gloss.BackgroundTransparency = STYLE.GlossTransparency
end

local function plain(paint: number): Choices.Outfit
	return { Skin = 1, Paint = paint, Hat = 0, Trail = 0, Burst = 0 }
end

local function trail(parent: GuiObject, index: number, paint: number)
	local style = Config.Trails[index]
	local own = Wear.colors(plain(paint), 0).Glow
	for order, mark in TRAIL_MARKS do
		local color = if #style.Colors > 0 then style.Colors[(order - 1) % #style.Colors + 1] else own
		draw(parent, Config.Glyphs[style.Glyph], color, mark[1], mark[2], mark[3], 0)
	end
	Pictures.cell(parent, plain(paint), 0, { X = 0.2, Z = -0.2, Size = 0.56 })
end

local function burst(parent: GuiObject, index: number, paint: number)
	local style = Config.Bursts[index]
	local own = Wear.colors(plain(paint), 0).Glow
	for order, color in style.Rings do
		local ring = round(parent, 0, 0, 0.98 - order * 0.24, color, 1)
		ring.BackgroundTransparency = 1
		Ui.outline(0.3, color).Parent = ring
	end
	for order = 1, BURST_MARKS do
		local angle, isFar = 2 * math.pi * order / BURST_MARKS, order % 2 == 0
		local distance = if isFar then 0.37 else 0.21
		local color = if #style.Colors > 0 then style.Colors[order % #style.Colors + 1] else own
		local size = if isFar then 0.25 else 0.2
		local x, z = distance * math.sin(angle), -distance * math.cos(angle)
		draw(parent, Config.Glyphs[style.Glyph], color, x, z, size, 1)
	end
end

-- Any cosmetic. What is not the item itself is drawn with this paint.
function Pictures.item(parent: GuiObject, item: Items.Item, paint: number)
	if item.Kind == "Trail" then
		trail(parent, item.Index, paint)
	elseif item.Kind == "Burst" then
		burst(parent, item.Index, paint)
	else
		local outfit: any = plain(paint)
		outfit[item.Kind] = item.Index
		Pictures.cell(parent, outfit, 0)
	end
end

-- Anything that can be given to a player.
function Pictures.good(parent: GuiObject, good: Goods.Good, paint: number)
	local item = if good.Item then Items.find(good.Item) else nil
	if item then
		Pictures.item(parent, item, paint)
	elseif THEME.Chests[good.Kind] then
		Pictures.chest(parent, good.Kind)
	else
		Pictures.icon(parent, good.Kind)
	end
end

-- The crown.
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

-- The arena of a mode (position in Config.Modes) with what makes it different.
function Pictures.mode(parent: GuiObject, index: number)
	local rules = Config.Modes[index]
	local palette = THEME.Arenas[rules.Id]
	local ring = round(parent, 0, 0, 1, WHITE, 1)
	create("UIGradient", {
		Color = ColorSequence.new(palette.Aurora[1], palette.Aurora[2]),
		Rotation = 45,
		Parent = ring,
	})
	round(parent, 0, 0, 0.88, palette.FloorCenter, 2)
	local function cell(x: number, z: number, size: number, color: Color3, level: number)
		round(parent, x, z, size, color:Lerp(THEME.Ui.Shade, STYLE.MembraneShade), level)
		round(parent, x, z, size * STYLE.Body, color, level + 1)
		round(parent, x, z, size * STYLE.Core, color:Lerp(WHITE, STYLE.CoreTint), level + 2)
	end
	local paints = Config.Paints
	if rules.Teams > 0 then
		for team, color in THEME.Teams do
			local angle = 2 * math.pi * team / #THEME.Teams
			cell(0.2 * math.sin(angle), -0.2 * math.cos(angle), 0.32, color, 3)
		end
	elseif rules.Round then
		-- The border closes over the last one.
		round(parent, 0, 0, 0.7, palette.Aurora[1], 3)
		round(parent, 0, 0, 0.62, palette.FloorCenter:Lerp(palette.FloorEdge, 0.5), 4)
		round(parent, 0, 0, 0.5, palette.Aurora[2], 5)
		round(parent, 0, 0, 0.44, palette.FloorCenter, 6)
		cell(0, 0, 0.28, paints[2].Color, 7)
	elseif rules.MaxPieces > 8 and rules.Speed > 1 then
		for order = 1, 6 do
			local angle = 2 * math.pi * order / 6
			cell(0.28 * math.sin(angle), -0.28 * math.cos(angle), 0.17, palette.Aurora[1], 3)
		end
		cell(0, 0, 0.26, palette.Aurora[1], 3)
	else
		cell(-0.08, 0.06, 0.48, paints[4].Color, 3)
		cell(0.22, -0.18, 0.2, paints[2].Color, 6)
		round(parent, 0.27, 0.2, 0.07, THEME.Food[3][1], 3)
		round(parent, -0.2, -0.28, 0.07, THEME.Food[2][2], 3)
	end
end

-- The icons of the two actions, and of the help.
function Pictures.divide(parent: GuiObject, color: Color3)
	round(parent, -0.17, 0, 0.44, color, 1)
	round(parent, 0.21, 0, 0.36, color:Lerp(WHITE, 0.4), 2)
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
	round(parent, 0.28, 0, 0.24, Config.Paints[3].Color, 2)
end

-- A cell of somebody else, with its name in the colour of the wild ones.
function Pictures.wild(parent: GuiObject)
	round(parent, 0, -0.12, 0.6, Config.Paints[4].Color, 1)
	local name = round(parent, 0, 0.37, 0.7, THEME.Ui.MutedText, 1)
	name.Size = UDim2.fromScale(0.7, 0.13)
end

-- Somebody who wears something.
function Pictures.dressed(parent: GuiObject)
	local hat = Items.find("TopHat") :: Items.Item
	Pictures.cell(parent, { Skin = 1, Paint = 5, Hat = hat.Index, Trail = 0, Burst = 0 }, 0)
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
