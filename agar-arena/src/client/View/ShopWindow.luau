--!strict
--[[
	ShopWindow
	What is on offer today, this week and this month; the packs that are paid with Robux,
	where everything that is inside can be seen; and the codes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Goods = require(Shared.Config.Goods)
local Calendar = require(Shared.Economy.Calendar)
local Offers = require(Shared.Economy.Offers)
local Choices = require(Shared.Progress.Choices)
local Items = require(Shared.Progress.Items)

local Action = require(script.Parent.Action)
local Purse = require(script.Parent.Purse)
local Showcase = require(script.Parent.Showcase)
local Ui = require(script.Parent.Ui)
local WindowView = require(script.Parent.WindowView)
local create = require(script.Parent.create)
local say = require(script.Parent.say)

local COLORS = Config.Theme.Ui
local FONTS = Config.Theme.Fonts
local PERIODS: { Calendar.Period } = { "Day", "Week", "Month" }

local WIDTH, INNER = 790, 740
local GAP = 10
local TITLE_HEIGHT, CARD_HEIGHT = 32, 188
local SECTION_HEIGHT = TITLE_HEIGHT + CARD_HEIGHT + 14
local CODE_HEIGHT = 44
local MAX_CODE = 30 -- characters

export type Actions = {
	BuyOffer: (period: Calendar.Period, number: number, slot: number) -> (),
	BuyPack: (index: number) -> (),
	Redeem: (code: string) -> (),
}

export type State = {
	Profile: Choices.Profile,
	Now: number,
	Paint: number, -- with which the pictures are drawn
	Packs: { string }, -- what the button of each one says; nobody sees the ones with ""
}

export type ShopWindow = {
	Window: WindowView.WindowView,
	Show: (state: State) -> (),
}

type Card = {
	Frame: Frame,
	Outline: UIStroke,
	Showcase: Showcase.Showcase,
	Title: TextLabel,
	Note: TextLabel,
	Tag: Frame,
	TagText: TextLabel,
	Action: Action.Action,
}

local ShopWindow = {}

local function newTitle(parent: Instance, name: string, y: number, text: string): (TextLabel, TextLabel)
	local title = Ui.text({
		Name = name .. "Title",
		Position = UDim2.fromOffset(2, y),
		Size = UDim2.fromOffset(INNER / 2, 24),
		Font = FONTS.Strong,
		TextSize = 16,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = text,
		Parent = parent,
	})
	local note = Ui.text({
		Name = name .. "Note",
		Position = UDim2.fromOffset(INNER / 2, y),
		Size = UDim2.fromOffset(INNER / 2, 24),
		TextSize = 13,
		TextColor3 = COLORS.MutedText,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		Parent = parent,
	})
	return title, note
end

local function newCard(name: string, x: number, y: number, width: number, act: () -> ()): Card
	local outline = Ui.outline()
	local showcase = Showcase.new({
		Position = UDim2.fromOffset(12, 14),
		Size = UDim2.fromOffset(width - 24, 82),
	})
	local title = Ui.text({
		Name = "Name",
		Position = UDim2.fromOffset(6, 102),
		Size = UDim2.new(1, -12, 0, 18),
		Font = FONTS.Strong,
		TextSize = 13,
	})
	local note = Ui.text({
		Name = "Note",
		Position = UDim2.fromOffset(6, 120),
		Size = UDim2.new(1, -12, 0, 14),
		TextSize = 12,
		TextColor3 = COLORS.MutedText,
	})
	local tagText = Ui.text({
		Size = UDim2.fromScale(1, 1),
		Font = FONTS.Strong,
		TextSize = 12,
		TextColor3 = COLORS.AccentText,
		Text = "",
	})
	local tag = Ui.panel({
		Name = "Tag",
		Position = UDim2.fromOffset(8, 8),
		Size = UDim2.fromOffset(50, 20),
		BackgroundColor3 = COLORS.Positive,
		BackgroundTransparency = 0,
		ZIndex = 40,
	}, { Ui.pill(), tagText })
	local action = Action.new({
		Name = "Buy",
		Position = UDim2.new(0.5, 0, 1, -30),
		Size = UDim2.fromOffset(math.min(width - 24, 180), 40),
	}, act)
	local frame = Ui.panel({
		Name = name,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(width, CARD_HEIGHT),
		BackgroundColor3 = COLORS.Outline,
		BackgroundTransparency = 0.84,
	}, { Ui.corner(14), outline, showcase.Frame, title, note, tag, action.Button })
	return {
		Frame = frame,
		Outline = outline,
		Showcase = showcase,
		Title = title,
		Note = note,
		Tag = tag,
		TagText = tagText,
		Action = action,
	}
end

local function showOffer(card: Card, offer: Offers.Offer, term: Choices.Term, state: State)
	local goods = offer.Goods
	local first = goods[1]
	local item = if first.Item then Items.find(first.Item) else nil
	local color = Showcase.color(first)
	card.Outline.Color = color
	card.Showcase.Draw(goods, state.Paint)
	card.Title.Text = if #goods > 1 then say("Bundle") else Showcase.name(first)
	card.Note.Text = if item then Showcase.describe(item) else say("Bundled")
	card.Note.TextColor3 = if item then color else COLORS.MutedText
	card.TagText.Text = `-{math.round((1 - offer.Price / offer.Full) * 100)} %`
	if term.Bought[tostring(offer.Slot)] then
		card.Action.Show("Off", say("Bought"), "Check")
	elseif item and Items.isOwned(item, state.Profile) then
		card.Action.Show("Off", say("Owned"), "Check")
	else
		card.Action.ShowPrice(offer.Price, state.Profile.Sparks, true)
	end
end

local function showPack(card: Card, index: number, price: string, state: State)
	local pack = Config.Shop.Packs[index]
	local goods: { Goods.Good } = {}
	local owned = 0
	for _, id in pack.Items do
		table.insert(goods, Goods.item(id))
		owned += if state.Profile.Owned[id] then 1 else 0
	end
	card.Outline.Color = COLORS.Gold
	card.Showcase.Draw(goods, state.Paint)
	card.Title.Text = say(pack.Id)
	card.Note.Text = say("PackText", { count = #goods })
	card.Tag.Visible = false
	if owned == #goods then
		card.Action.Show("Off", say("Owned"), "Check")
	else
		card.Action.Show("Accent", price)
	end
end

function ShopWindow.new(parent: Instance, actions: Actions): ShopWindow
	local window = WindowView.new(parent, "Shop", WIDTH, 3 * SECTION_HEIGHT)
	local showPurse = Purse.inTitle(window.Frame)
	local content = window.Content
	local current: { [Calendar.Period]: number } = {} -- numbers of the offers that are shown

	local cards: { [Calendar.Period]: { Card } } = {}
	local notes: { [Calendar.Period]: TextLabel } = {}
	for row, period in PERIODS do
		local top = (row - 1) * SECTION_HEIGHT
		local _, note = newTitle(content, period, top, say("Offers" .. period))
		notes[period], cards[period] = note, {}
		local count = #Config.Shop.Offers[period]
		local width = (INNER - (count - 1) * GAP) / count
		for slot = 1, count do
			local x = 1 + (slot - 1) * (width + GAP)
			local card = newCard(`{period}{slot}`, x, top + TITLE_HEIGHT, width, function()
				actions.BuyOffer(period, current[period], slot)
			end)
			card.Frame.Parent = content
			cards[period][slot] = card
		end
	end

	-- Below the offers, only if there are any; the codes go after them.
	local packsTitle, packsNote = newTitle(content, "Packs", 3 * SECTION_HEIGHT, say("Packs"))
	packsNote.Text = say("PacksNote")
	local packs: { Card } = {}
	for index, pack in Config.Shop.Packs do
		packs[index] = newCard(pack.Id, 0, 0, (INNER - 2 * GAP) / 3, function()
			actions.BuyPack(index)
		end)
		packs[index].Frame.Parent = content
	end

	local codeTitle = newTitle(content, "Code", 0, say("Code"))
	local box: TextBox = create("TextBox", {
		Name = "CodeBox",
		Size = UDim2.fromOffset(300, CODE_HEIGHT),
		BackgroundColor3 = COLORS.Shade,
		BackgroundTransparency = 0.3,
		ClearTextOnFocus = false,
		Font = FONTS.Strong,
		TextSize = 17,
		TextColor3 = COLORS.Text,
		PlaceholderText = say("CodeHint"),
		PlaceholderColor3 = COLORS.MutedText,
		Text = "",
		Parent = content,
	}, { Ui.corner(12), Ui.outline() })
	local function redeem()
		local code = string.sub(box.Text, 1, MAX_CODE)
		if string.find(code, "%S") then
			actions.Redeem(code)
			box.Text = ""
		end
	end
	local redeemButton = Action.new({
		Name = "Redeem",
		Size = UDim2.fromOffset(170, CODE_HEIGHT),
		Parent = content,
	}, redeem)
	redeemButton.Show("Accent", say("Redeem"))
	Ui.addPress(box, function()
		box:CaptureFocus()
	end)
	box.FocusLost:Connect(function(enterPressed: boolean)
		if enterPressed then
			redeem()
		end
	end)

	local function arrange(prices: { string })
		local x, y = 1, 3 * SECTION_HEIGHT
		for index, card in packs do
			card.Frame.Visible = prices[index] ~= ""
			if card.Frame.Visible then
				card.Frame.Position = UDim2.fromOffset(x, y + TITLE_HEIGHT)
				x += (INNER - 2 * GAP) / 3 + GAP
			end
		end
		packsTitle.Visible, packsNote.Visible = x > 1, x > 1
		if x > 1 then
			y += SECTION_HEIGHT
		end
		codeTitle.Position = UDim2.fromOffset(2, y)
		box.Position = UDim2.fromOffset(1, y + TITLE_HEIGHT)
		redeemButton.Button.Position = UDim2.fromOffset(310 + 85, y + TITLE_HEIGHT + CODE_HEIGHT / 2)
		window.SetHeight(y + TITLE_HEIGHT + CODE_HEIGHT + 6)
	end
	local arranged = "" -- the prices with which it was done

	return {
		Window = window,
		Show = function(state: State)
			showPurse(state.Profile)
			local offers = Offers.at(state.Now)
			for _, period in PERIODS do
				local term = Choices.term(state.Profile, period, state.Now)
				current[period] = term.Period
				local rest = Calendar.endOf(period, state.Now) - state.Now
				notes[period].Text = say("Renews", { time = Ui.countdown(rest) })
				for slot, card in cards[period] do
					showOffer(card, offers[period][slot], term, state)
				end
			end
			for index, card in packs do
				showPack(card, index, state.Packs[index], state)
			end
			local prices = table.concat(state.Packs, "/")
			if prices ~= arranged then
				arranged = prices
				arrange(state.Packs)
			end
		end,
	}
end

return ShopWindow
