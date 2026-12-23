--!strict
--[[
	Showcase
	How everything that can be given to a player is shown: its name, its colour and a frame
	with its picture and how many there are. It is the same in the shop, in the pass, in the
	collection and when a chest is opened.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Goods = require(Shared.Config.Goods)
local Items = require(Shared.Progress.Items)

local Pictures = require(script.Parent.Pictures)
local Ui = require(script.Parent.Ui)
local say = require(script.Parent.say)

local THEME = Config.Theme
local COLORS = THEME.Ui
local GAP = 6 -- between two pictures

type Good = Goods.Good

export type Showcase = {
	Frame: Frame,
	-- Draws the goods next to each other, unless they are the ones that are already there.
	-- What is not theirs is drawn with `paint` (position in Config.Paints).
	Draw: (goods: { Good }, paint: number) -> (),
}

local Showcase = {}

-- Position in Config.Rarities; 0 when it has none.
function Showcase.rarity(good: Good): number
	local item = if good.Item then Items.find(good.Item) else nil
	return if item then item.Rarity else 0
end

function Showcase.color(good: Good): Color3
	local rarity = Showcase.rarity(good)
	if rarity > 0 then
		return THEME.Rarities[rarity]
	elseif good.Kind == "Sparks" then
		return THEME.Sparks
	elseif good.Kind == "Ticket" then
		return THEME.Tickets
	end
	return THEME.Chests[good.Kind][2]
end

function Showcase.name(good: Good): string
	if good.Kind == "Ticket" and good.Count == 1 then
		return say("OneTicket")
	end
	return say(if good.Item then "Item" .. good.Item else good.Kind)
end

-- What it is: "Epic · Hat".
function Showcase.describe(item: Items.Item): string
	return `{say("Rarity" .. Config.Rarities[item.Rarity].Id)} · {say("Kind" .. item.Kind)}`
end

local function countOf(good: Good): string
	if good.Item then
		return ""
	end
	return if good.Kind == "Sparks" then Ui.number(good.Count) elseif good.Count > 1 then `x{good.Count}` else ""
end

-- Identifies what is drawn, to know when it changes.
local function keyOf(goods: { Good }, paint: number): string
	local parts = { tostring(paint) }
	for _, good in goods do
		table.insert(parts, `{good.Kind} {good.Count} {good.Item}`)
	end
	return table.concat(parts, "/")
end

-- `properties` need a Size in pixels.
function Showcase.new(properties: { [string]: any }): Showcase
	local width, height = properties.Size.X.Offset, properties.Size.Y.Offset
	local frame = Ui.group({ Name = "Showcase" })
	for name, value in properties do
		(frame :: any)[name] = value
	end
	local drawn = ""
	return {
		Frame = frame,
		Draw = function(goods: { Good }, paint: number)
			local key = keyOf(goods, paint)
			if key == drawn then
				return
			end
			drawn = key
			frame:ClearAllChildren()
			local count = #goods
			local size = math.min(height, (width - (count - 1) * GAP) / count)
			local left = (width - count * size - (count - 1) * GAP) / 2
			for index, good in goods do
				local picture = Ui.group({
					Name = "Picture",
					Position = UDim2.fromOffset(left + (index - 1) * (size + GAP), (height - size) / 2),
					Size = UDim2.fromOffset(size, size),
					Parent = frame,
				})
				Pictures.good(picture, good, paint)
				local text = countOf(good)
				if text ~= "" then
					local textSize = math.round(math.clamp(size * 0.27, 12, 24))
					Ui.text({
						Name = "Count",
						AnchorPoint = Vector2.new(0.5, 1),
						Position = UDim2.new(0.5, 0, 1, textSize * 0.35),
						Size = UDim2.fromOffset(size + GAP, textSize + 2),
						Font = THEME.Fonts.Display,
						TextSize = textSize,
						TextColor3 = COLORS.Text,
						Text = text,
						ZIndex = 30,
						Parent = picture,
					}, { Ui.strongShadow() })
				end
			end
		end,
	}
end

return Showcase
