--!strict
--[[
	CupPrizes
	The part of CupWindow with what each place of the weekly cup wins. The cosmetics that are
	only for the cup have a column each, so that it is clear how far each one is.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Goods = require(Shared.Config.Goods)
local Items = require(Shared.Progress.Items)

local CupWeek = require(script.Parent.CupWeek)
local Pictures = require(script.Parent.Pictures)
local Ui = require(script.Parent.Ui)
local say = require(script.Parent.say)

local THEME = Config.Theme
local COLORS = THEME.Ui
local FONTS = THEME.Fonts
local PRIZES = Config.Cup.Prizes

local HEADER_HEIGHT, ROW_GAP = 18, 3
local PLACE_WIDTH, GOOD_WIDTH = 98, 96
local ITEMS_LEFT = PLACE_WIDTH + 2 * GOOD_WIDTH + 6

export type CupPrizes = {
	Frame: Frame,
	-- `place` is the one of the player, if they are in the list. What is not a cosmetic of
	-- its own is drawn with `paint` (position in Config.Paints).
	Show: (place: number?, paint: number) -> (),
}

local CupPrizes = {}

-- The easiest one to get goes first.
local function exclusives(): { Items.Item }
	local items = Items.from("Cup")
	table.sort(items, function(a: Items.Item, b: Items.Item)
		return a.Unlock.Value > b.Unlock.Value
	end)
	return items
end

function CupPrizes.new(parent: Instance, width: number, height: number): CupPrizes
	local frame = Ui.group({ Name = "Prizes", Parent = parent })
	local items = exclusives()
	local itemWidth = (width - ITEMS_LEFT) / #items
	local rowHeight = (height - HEADER_HEIGHT) / #PRIZES - ROW_GAP
	local pictureSize = rowHeight - 6

	for index, item in items do
		Ui.text({
			Name = item.Id,
			Position = UDim2.fromOffset(ITEMS_LEFT + (index - 1) * itemWidth, 0),
			Size = UDim2.fromOffset(itemWidth, HEADER_HEIGHT - 2),
			TextSize = 12,
			TextColor3 = THEME.Rarities[item.Rarity],
			Text = say("Item" .. item.Id),
			Parent = frame,
		})
	end

	local outlines: { UIStroke } = {}
	local pictures: { { Frame: Frame, Item: Items.Item } } = {}
	for index, prize in PRIZES do
		local first = if index > 1 then PRIZES[index - 1].Place + 1 else 1
		outlines[index] = Ui.outline()
		local row = Ui.panel({
			Name = `Prize{index}`,
			Position = UDim2.fromOffset(1, HEADER_HEIGHT + (index - 1) * (rowHeight + ROW_GAP)),
			Size = UDim2.fromOffset(width - 2, rowHeight),
			BackgroundColor3 = COLORS.Outline,
			BackgroundTransparency = 0.86,
			Parent = frame,
		}, {
			Ui.corner(12),
			outlines[index],
			Ui.text({
				Name = "Place",
				Position = UDim2.fromOffset(16, 0),
				Size = UDim2.new(0, PLACE_WIDTH - 16, 1, 0),
				Font = FONTS.Display,
				TextSize = 17,
				TextColor3 = if index <= 3 then CupWeek.medal(index) else COLORS.Text,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = if first == prize.Place then tostring(first) else `{first}-{prize.Place}`,
			}),
		})
		local function picture(x: number): Frame
			return Ui.group({
				Name = "Picture",
				AnchorPoint = Vector2.new(0, 0.5),
				Position = UDim2.new(0, x, 0.5, 0),
				Size = UDim2.fromOffset(pictureSize, pictureSize),
				Parent = row,
			})
		end
		for order, good: Goods.Good in prize.Goods do
			local left = PLACE_WIDTH + (order - 1) * GOOD_WIDTH
			Pictures.good(picture(left), good, 1)
			Ui.text({
				Name = "Count",
				Position = UDim2.fromOffset(left + pictureSize + 6, 0),
				Size = UDim2.new(0, GOOD_WIDTH - pictureSize - 8, 1, 0),
				Font = FONTS.Strong,
				TextSize = 15,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = if good.Kind == "Sparks" then Ui.number(good.Count) else `x{good.Count}`,
				Parent = row,
			})
		end
		for order, item in items do
			if prize.Place <= item.Unlock.Value then
				local left = ITEMS_LEFT + (order - 0.5) * itemWidth - pictureSize / 2
				table.insert(pictures, { Frame = picture(left), Item = item })
			end
		end
	end

	local painted = 0
	return {
		Frame = frame,
		Show = function(place: number?, paint: number)
			local first = 1
			for index, outline in outlines do
				local isOwn = place ~= nil and place >= first and place <= PRIZES[index].Place
				outline.Color = if isOwn then COLORS.AccentStart else COLORS.Outline
				outline.Transparency = if isOwn then 0 else 0.6
				first = PRIZES[index].Place + 1
			end
			if paint ~= painted then
				painted = paint
				for _, each in pictures do
					each.Frame:ClearAllChildren()
					Pictures.item(each.Frame, each.Item, paint)
				end
			end
		end,
	}
end

return CupPrizes
