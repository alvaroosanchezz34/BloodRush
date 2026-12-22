--!strict
--[[
	ChestsWindow
	The chests and the gachapon. What can come out, and how likely it is, is always in view
	before opening anything; and what is inside is only paid with what is earned by playing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Goods = require(Shared.Config.Goods)
local Calendar = require(Shared.Economy.Calendar)
local Loot = require(Shared.Economy.Loot)
local Choices = require(Shared.Progress.Choices)
local Items = require(Shared.Progress.Items)

local Action = require(script.Parent.Action)
local Pictures = require(script.Parent.Pictures)
local Purse = require(script.Parent.Purse)
local Showcase = require(script.Parent.Showcase)
local Tabs = require(script.Parent.Tabs)
local Ui = require(script.Parent.Ui)
local WindowView = require(script.Parent.WindowView)
local say = require(script.Parent.say)

local THEME = Config.Theme
local COLORS = THEME.Ui
local FONTS = THEME.Fonts
local SHOP = Config.Shop

local WIDTH, INNER = 790, 740
local GAP = 10
local TABS_HEIGHT = 40
local TOP = TABS_HEIGHT + 12
local BODY_HEIGHT = 340
local NOTE_HEIGHT = 34
local CHEST_WIDTH = (INNER - 2 * GAP) / 3
local LEFT_WIDTH = 304
local THUMB, THUMB_GAP, THUMB_COLUMNS = 86, 8, 3
local MOST_THUMBS = 6

export type Actions = {
	OpenChest: (id: string) -> (),
	Pull: (turns: number) -> (),
}

export type State = {
	Profile: Choices.Profile,
	Now: number,
	Paint: number,
}

export type ChestsWindow = {
	Window: WindowView.WindowView,
	Show: (state: State) -> (),
}

type ShowOdds = (odds: { number }) -> ()

local ChestsWindow = {}

local function card(name: string, x: number, width: number, children: { any }): Frame
	table.insert(children, Ui.corner(14))
	table.insert(children, Ui.outline(0.6))
	return Ui.panel({
		Name = name,
		Position = UDim2.fromOffset(x, 0),
		Size = UDim2.fromOffset(width, BODY_HEIGHT),
		BackgroundColor3 = COLORS.Outline,
		BackgroundTransparency = 0.84,
	}, children)
end

local function label(name: string, x: number, y: number, width: number, height: number, size: number): TextLabel
	return Ui.text({
		Name = name,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(width, height),
		TextSize = size,
		TextColor3 = COLORS.MutedText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	})
end

-- 0.005: "0.5 %", or with the mark that each language uses.
local function percent(chance: number): string
	local digits = string.gsub(tostring(math.round(chance * 1000) / 10), "%.", say("Decimals"))
	return `{digits} %`
end

-- A line for each rarity with its chance. The ones that cannot come out are left out.
local function newOdds(parent: Instance, x: number, y: number, width: number, height: number): ShowOdds
	local rows: { { Frame: Frame, Chance: TextLabel } } = {}
	for rarity, data in Config.Rarities do
		local chance = Ui.text({
			Name = "Chance",
			Size = UDim2.fromScale(1, 1),
			Font = FONTS.Strong,
			TextSize = 14,
			TextXAlignment = Enum.TextXAlignment.Right,
		})
		rows[rarity] = {
			Chance = chance,
			Frame = Ui.group(
				{
					Name = data.Id,
					Size = UDim2.fromOffset(width, height),
					Parent = parent,
				},
				{
					Ui.circle({
						Position = UDim2.new(0, 6, 0.5, 0),
						Size = UDim2.fromOffset(10, 10),
						BackgroundColor3 = THEME.Rarities[rarity],
					}),
					Ui.text({
						Name = "Name",
						Position = UDim2.fromOffset(20, 0),
						Size = UDim2.new(1, -20, 1, 0),
						TextSize = 14,
						TextColor3 = THEME.Rarities[rarity],
						TextXAlignment = Enum.TextXAlignment.Left,
						Text = say("Rarity" .. data.Id),
					}),
					chance,
				} :: { any }
			),
		}
	end
	return function(odds: { number })
		local line = 0
		for rarity, row in rows do
			row.Frame.Visible = odds[rarity] > 0
			if odds[rarity] > 0 then
				row.Frame.Position = UDim2.fromOffset(x, y + line * height)
				row.Chance.Text = percent(odds[rarity])
				line += 1
			end
		end
	end
end

local function newChests(parent: Frame, actions: Actions): (state: State) -> ()
	local updates: { (state: State) -> () } = {}
	for index, chest in SHOP.Chests do
		local picture = Ui.group({
			Name = "Picture",
			AnchorPoint = Vector2.new(0.5, 0),
			Position = UDim2.new(0.5, 0, 0, 8),
			Size = UDim2.fromOffset(112, 112),
		})
		Pictures.chest(picture, chest.Id)
		local name = label("Name", 0, 122, CHEST_WIDTH, 22, 17)
		name.Font, name.TextColor3, name.TextXAlignment = FONTS.Strong, COLORS.Text, Enum.TextXAlignment.Center
		name.Text = say(chest.Id)
		local countText = Ui.text({
			Size = UDim2.fromScale(1, 1),
			Font = FONTS.Display,
			TextSize = 14,
			TextColor3 = COLORS.AccentText,
		})
		local count = Ui.panel({
			Name = "Count",
			AnchorPoint = Vector2.new(1, 0),
			Position = UDim2.new(1, -10, 0, 10),
			Size = UDim2.fromOffset(46, 24),
			BackgroundColor3 = COLORS.AccentStart,
			BackgroundTransparency = 0,
			ZIndex = 20,
		}, { Ui.pill(), countText })
		local action = Action.new({
			Name = "Open",
			Position = UDim2.new(0.5, 0, 1, -34),
			Size = UDim2.fromOffset(CHEST_WIDTH - 40, 44),
		}, function()
			actions.OpenChest(chest.Id)
		end)
		local frame = card(chest.Id, 1 + (index - 1) * (CHEST_WIDTH + GAP), CHEST_WIDTH, {
			picture,
			name,
			count,
			action.Button,
		})
		frame.Parent = parent
		newOdds(frame, 24, 154, CHEST_WIDTH - 48, 24)(chest.Odds)
		updates[index] = function(state: State)
			local stock = state.Profile.Stock[chest.Id] or 0
			count.Visible = stock > 0
			countText.Text = `x{stock}`
			if stock > 0 then
				action.Show("Accent", say("Open"))
			else
				action.ShowPrice(chest.Price, state.Profile.Sparks)
			end
		end
	end
	return function(state: State)
		for _, update in updates do
			update(state)
		end
	end
end

-- What comes in a collection of the gachapon, with the most special first.
local function contentsOf(collection: number): { Items.Item }
	local items = Items.from("Gacha", collection)
	table.sort(items, function(a: Items.Item, b: Items.Item)
		return if a.Rarity ~= b.Rarity then a.Rarity > b.Rarity else a.Id < b.Id
	end)
	return items
end

local function newGacha(parent: Frame, actions: Actions): (state: State) -> ()
	-- On the left, the collection of the week.
	local machine = Ui.group({
		Name = "Machine",
		Position = UDim2.fromOffset(10, 8),
		Size = UDim2.fromOffset(108, 108),
	})
	Pictures.icon(machine, "Gacha")
	local caption = label("Caption", 122, 20, LEFT_WIDTH - 128, 16, 13)
	caption.Text = say("Featured")
	local name = label("Name", 122, 38, LEFT_WIDTH - 128, 30, 21)
	name.Font, name.TextColor3 = FONTS.Display, COLORS.Text
	local time = label("Time", 122, 70, LEFT_WIDTH - 128, 18, 14)
	local thumbs: { { Frame: Frame, Outline: UIStroke, Showcase: Showcase.Showcase, Check: Frame } } = {}
	local left = card("Collection", 1, LEFT_WIDTH, { machine, caption, name, time })
	left.Parent = parent
	for index = 1, MOST_THUMBS do
		local column, row = (index - 1) % THUMB_COLUMNS, math.floor((index - 1) / THUMB_COLUMNS)
		local outline = Ui.outline(0.2)
		local showcase = Showcase.new({
			Position = UDim2.fromOffset(9, 9),
			Size = UDim2.fromOffset(THUMB - 18, THUMB - 18),
		})
		local check = Ui.group({
			Name = "Check",
			Position = UDim2.new(1, -24, 1, -24),
			Size = UDim2.fromOffset(22, 22),
			ZIndex = 30,
		})
		Pictures.icon(check, "Check", COLORS.Positive)
		local frame = Ui.panel({
			Name = "Item",
			Position = UDim2.fromOffset(16 + column * (THUMB + THUMB_GAP), 126 + row * (THUMB + THUMB_GAP)),
			Size = UDim2.fromOffset(THUMB, THUMB),
			BackgroundTransparency = 0.5,
			Parent = left,
		}, { Ui.corner(12), outline, showcase.Frame, check })
		thumbs[index] = { Frame = frame, Outline = outline, Showcase = showcase, Check = check }
	end

	-- On the right, the chances and the two ways to turn it.
	local width = INNER - LEFT_WIDTH - GAP
	local oddsTitle = label("OddsTitle", 22, 14, width - 44, 18, 13)
	oddsTitle.Font, oddsTitle.Text = FONTS.Strong, say("Odds")
	local promises: { TextLabel } = {}
	local children: { any } = { oddsTitle }
	for index in SHOP.Gacha.Guarantees do
		promises[index] = label("Promise", 22, 132 + (index - 1) * 22, width - 44, 20, 14)
		promises[index].TextColor3 = COLORS.Text
		table.insert(children, promises[index])
	end
	local note = label("About", 22, 180, width - 44, 50, 13)
	note.TextWrapped, note.TextYAlignment = true, Enum.TextYAlignment.Top
	note.Text = say("GachaNote", { share = math.round(SHOP.Gacha.FeaturedShare * 100) })
	table.insert(children, note)
	local each = (width - 44 - 12) / 2
	local pulls: { [number]: Action.Action } = {}
	for column, turns in { 1, 10 } do
		local x = 22 + (column - 1) * (each + 12)
		local title = label("Turns", x, 246, each, 18, 14)
		title.Font, title.TextColor3, title.TextXAlignment = FONTS.Strong, COLORS.Text, Enum.TextXAlignment.Center
		title.Text = say(if turns == 1 then "OneTurn" else "TenTurns")
		table.insert(children, title)
		pulls[turns] = Action.new({
			Name = `Pull{turns}`,
			Position = UDim2.fromOffset(x + each / 2, 296),
			Size = UDim2.fromOffset(each, 50),
		}, function()
			actions.Pull(turns)
		end)
		table.insert(children, pulls[turns].Button)
	end
	local right = card("Turns", LEFT_WIDTH + GAP + 1, width, children)
	right.Parent = parent
	local showOdds = newOdds(right, 22, 36, width - 44, 22)

	return function(state: State)
		local profile = state.Profile
		local featured = Loot.featured(Calendar.period("Week", state.Now))
		local contents = contentsOf(featured)
		name.Text = string.upper(say("Collection" .. SHOP.Gacha.Collections[featured]))
		time.Text = say("Renews", { time = Ui.countdown(Calendar.endOf("Week", state.Now) - state.Now) })
		for index, thumb in thumbs do
			local item = contents[index]
			thumb.Frame.Visible = item ~= nil
			if item then
				thumb.Outline.Color = THEME.Rarities[item.Rarity]
				thumb.Showcase.Draw({ Goods.item(item.Id) }, state.Paint)
				thumb.Check.Visible = Items.isOwned(item, profile)
			end
		end
		showOdds(Loot.gachaOdds(profile.Luck))
		for index, guarantee in SHOP.Gacha.Guarantees do
			promises[index].Text = say("Guarantee", {
				rarity = say("Rarity" .. Config.Rarities[guarantee.Rarity].Id),
				turns = guarantee.Turns - profile.Luck[index],
			})
		end
		local tickets = profile.Stock.Ticket or 0
		for turns, action in pulls do
			local price = if turns == 1 then SHOP.Gacha.Price else SHOP.Gacha.Ten
			if tickets >= turns then
				action.Show("Accent", tostring(turns), "Ticket")
			else
				action.ShowPrice(price, profile.Sparks)
			end
		end
	end
end

function ChestsWindow.new(parent: Instance, actions: Actions): ChestsWindow
	local window = WindowView.new(parent, "Chests", WIDTH, TOP + BODY_HEIGHT + 8 + NOTE_HEIGHT)
	local showPurse = Purse.inTitle(window.Frame)
	local pages: { Frame } = {}
	for index, name in { "ChestsPage", "GachaPage" } do
		pages[index] = Ui.group({
			Name = name,
			Position = UDim2.fromOffset(0, TOP),
			Size = UDim2.fromOffset(INNER + 2, BODY_HEIGHT),
			Parent = window.Content,
		})
	end
	local showChests, showGacha = newChests(pages[1], actions), newGacha(pages[2], actions)
	Ui.text({
		Name = "Note",
		Position = UDim2.fromOffset(2, TOP + BODY_HEIGHT + 8),
		Size = UDim2.fromOffset(INNER, NOTE_HEIGHT),
		TextSize = 13,
		TextColor3 = COLORS.MutedText,
		TextWrapped = true,
		Text = say("LootNote"),
		Parent = window.Content,
	})
	local tabs: Tabs.Tabs
	local function choose(chosen: number)
		tabs.Set(chosen)
		for index, page in pages do
			page.Visible = index == chosen
		end
	end
	local names = { "ChestsTab", "GachaTab" }
	tabs = Tabs.new(window.Content, names, { say("Chests"), say("Gacha") }, 1, 420, TABS_HEIGHT, choose)
	choose(1)

	return {
		Window = window,
		Show = function(state: State)
			showPurse(state.Profile)
			showChests(state)
			showGacha(state)
			local stock = state.Profile.Stock
			local chests = 0
			for _, chest in SHOP.Chests do
				chests += stock[chest.Id] or 0
			end
			tabs.Dots[1].Visible = chests > 0
			tabs.Dots[2].Visible = (stock.Ticket or 0) > 0
		end,
	}
end

return ChestsWindow
