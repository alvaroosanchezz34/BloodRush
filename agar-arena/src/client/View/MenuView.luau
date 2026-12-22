--!strict
--[[
	MenuView
	The start screen: what the player has, the ways to play, the button to do it and the
	buttons that open the windows. Only layout and style; MenuController does the rest.

	There is a lot to see and phones are short: the sizes go from the ones of a screen with
	SHORT pixels of height to the ones of a screen with TALL.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Choices = require(Shared.Progress.Choices)

local Pictures = require(script.Parent.Pictures)
local Ui = require(script.Parent.Ui)
local say = require(script.Parent.say)

local THEME = Config.Theme
local COLORS = THEME.Ui
local FONTS = THEME.Fonts
local CENTER = Vector2.new(0.5, 0.5)

local SHORT, TALL = 400, 720
local MARGIN = 14
local ROBLOX_WIDTH = 186 -- the buttons of Roblox are in the upper left corner
local LEVEL_WIDTH = { Least = 110, Most = 230 }
local SPARKS_WIDTH, TICKETS_WIDTH = 124, 84
local CARD_WIDTH, TAB_WIDTH = 236, 138 -- at the most
local PLAY_WIDTH = 248
local VERSION_WIDTH = 60

-- The windows of the lower part and those of the upper right corner.
local TABS = { "Shop", "Chests", "Pass", "Missions", "Collection" }
local TAB_ICONS: { [string]: string } = { Shop = "Shop", Chests = "Gacha", Pass = "Pass", Missions = "Missions" }
local CORNER = { "Records", "Settings", "Help" }

export type State = {
	Level: number,
	Experience: number, -- since that level was reached
	Needed: number, -- for the next one
	Sparks: number,
	Tickets: number,
	Arena: number, -- the one that has been chosen
	Crowds: { number }, -- players that play in each arena
	Waiting: boolean, -- for a round to start
	Status: string, -- of the round
	Notice: string,
	Watching: string,
	Outfit: Choices.Outfit,
	Dots: { [string]: boolean }, -- windows where there is something new
}

export type MenuView = {
	Frame: Frame,
	Play: TextButton,
	Modes: { TextButton }, -- by position in Config.Modes
	Tabs: { [string]: TextButton }, -- by the name of the window that they open
	Show: (state: State) -> (),
	Open: () -> (),
	Fit: (screen: Vector2) -> (), -- the size of the canvas has changed
}

type Card = {
	Button: TextButton,
	Outline: UIStroke,
	Picture: Frame,
	Texts: Frame, -- with the next two
	Name: TextLabel,
	Players: TextLabel,
}

type Tab = { Button: TextButton, Icon: Frame, Label: TextLabel, Dot: Frame }

local MenuView = {}

local function text(name: string, font: Enum.Font, color: Color3, align: Enum.TextXAlignment?): TextLabel
	return Ui.text({
		Name = name,
		Font = font,
		TextColor3 = color,
		TextXAlignment = align or Enum.TextXAlignment.Center,
		Text = "",
	})
end

-- Puts something with its centre at (x, y).
local function put(element: any, x: number, y: number, width: number, height: number)
	element.AnchorPoint = CENTER
	element.Position = UDim2.fromOffset(x, y)
	element.Size = UDim2.fromOffset(width, height)
end

-- An amount with its icon.
local function newChip(name: string, icon: string): (Frame, TextLabel)
	local holder = Ui.group({
		Name = "Icon",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Size = UDim2.fromOffset(22, 22),
	})
	Pictures.icon(holder, icon)
	local amount = text("Amount", FONTS.Strong, COLORS.Text)
	amount.Position = UDim2.fromOffset(34, 0)
	amount.Size = UDim2.new(1, -44, 1, 0)
	amount.TextSize = 15
	return Ui.panel({ Name = name }, { Ui.pill(), Ui.outline(), holder, amount }), amount
end

local function newCard(index: number): Card
	local mode = Config.Modes[index]
	local picture = Ui.group({ Name = "Picture", AnchorPoint = Vector2.new(0, 0.5) })
	Pictures.mode(picture, index)
	local name = text("Name", FONTS.Strong, COLORS.Text, Enum.TextXAlignment.Left)
	name.Text = say("Mode" .. mode.Id)
	name.TextWrapped = true
	local players = text("Players", FONTS.Body, COLORS.MutedText, Enum.TextXAlignment.Left)
	players.AnchorPoint = Vector2.new(0, 1)
	players.Position, players.Size = UDim2.fromScale(0, 1), UDim2.new(1, 0, 0, 18)
	local texts = Ui.group({ Name = "Texts" }, { name, players })
	local outline = Ui.outline()
	local button = Ui.plainButton({
		Name = mode.Id,
		BackgroundColor3 = COLORS.Panel,
		BackgroundTransparency = COLORS.PanelTransparency,
	}, { Ui.corner(16), outline, picture, texts })
	return { Button = button, Outline = outline, Picture = picture, Texts = texts, Name = name, Players = players }
end

local function newTab(name: string): Tab
	local icon = Ui.group({ Name = "Icon", AnchorPoint = CENTER })
	if TAB_ICONS[name] then
		Pictures.icon(icon, TAB_ICONS[name])
	end
	local label = text("Label", FONTS.Strong, COLORS.Text)
	label.Text = say(name)
	local dot = Ui.dot({ Visible = false })
	local button = Ui.plainButton({
		Name = name,
		BackgroundColor3 = COLORS.Panel,
		BackgroundTransparency = COLORS.PanelTransparency,
	}, { Ui.corner(16), Ui.outline(), icon, label, dot })
	return { Button = button, Icon = icon, Label = label, Dot = dot }
end

local function newCornerButton(name: string): TextButton
	local button = Ui.plainButton({
		Name = name,
		BackgroundColor3 = COLORS.Panel,
		BackgroundTransparency = COLORS.PanelTransparency,
	}, { Ui.pill(), Ui.outline() })
	if name == "Help" then
		local mark = text("Icon", FONTS.Display, COLORS.Text)
		mark.Size, mark.TextSize, mark.Text = UDim2.fromScale(1, 1), 20, "?"
		mark.Parent = button
	else
		local icon = Ui.group({
			Name = "Icon",
			AnchorPoint = CENTER,
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(24, 24),
			Parent = button,
		})
		Pictures.icon(icon, name)
	end
	return button
end

function MenuView.new(parent: Instance): MenuView
	local frame = Ui.group({ Name = "Menu", Size = UDim2.fromScale(1, 1), Visible = false, Parent = parent })
	local scale = Instance.new("UIScale")
	scale.Parent = frame
	frame.AnchorPoint, frame.Position = CENTER, UDim2.fromScale(0.5, 0.5)

	-- The level, with how far the next one is.
	local levelText = text("Level", FONTS.Strong, COLORS.Text, Enum.TextXAlignment.Left)
	local experienceText = text("Experience", FONTS.Body, COLORS.MutedText, Enum.TextXAlignment.Right)
	levelText.TextSize, experienceText.TextSize = 14, 12
	levelText.Position, experienceText.Position = UDim2.fromOffset(16, 6), UDim2.fromOffset(16, 6)
	levelText.Size, experienceText.Size = UDim2.new(1, -32, 0, 18), UDim2.new(1, -32, 0, 18)
	local bar, fill = Ui.bar({
		Name = "LevelBar",
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 16, 1, -9),
		Size = UDim2.new(1, -32, 0, 6),
	})
	local levelChip = Ui.panel({ Name = "LevelChip" }, { Ui.pill(), Ui.outline(), levelText, experienceText, bar })
	local sparksChip, sparksText = newChip("Sparks", "Sparks")
	local ticketsChip, ticketsText = newChip("Tickets", "Ticket")

	local title = text("Title", FONTS.Display, Color3.new(1, 1, 1))
	title.Text = Config.Game.Title
	Ui.gradient().Parent = title
	local tagline = text("Tagline", FONTS.Body, COLORS.MutedText)
	tagline.Text = say("Tagline")
	local about = text("About", FONTS.Body, COLORS.Text)
	local status = text("Status", FONTS.Strong, COLORS.AccentStart)
	local notice = text("Notice", FONTS.Body, COLORS.Gold)
	local watching = text("Watching", FONTS.Body, COLORS.MutedText)
	local version = text("Version", FONTS.Body, COLORS.MutedText, Enum.TextXAlignment.Right)
	version.Text = `v{Config.Game.Version}`
	version.TextSize, version.TextTransparency = 11, 0.5

	local play = Ui.button("Accent", say("Play"), { Name = "Play" })
	local playLabel = play:FindFirstChild("Label") :: TextLabel

	local cards: { Card } = {}
	local modes: { TextButton } = {}
	for index in Config.Modes do
		cards[index] = newCard(index)
		modes[index] = cards[index].Button
	end
	local tabs: { [string]: Tab } = {}
	local buttons: { [string]: TextButton } = {}
	for _, name in TABS do
		tabs[name] = newTab(name)
		buttons[name] = tabs[name].Button
	end
	for _, name in CORNER do
		buttons[name] = newCornerButton(name)
	end
	local others: { any } =
		{ levelChip, sparksChip, ticketsChip, title, tagline, about, status, notice, watching, version, play }
	for _, group in { modes, buttons, others } :: { any } do
		for _, element in group do
			element.Parent = frame
		end
	end

	-- What the player wears is the icon of the collection.
	local worn = ""
	local function drawCell(outfit: Choices.Outfit)
		local key = `{outfit.Skin}/{outfit.Paint}/{outfit.Hat}`
		if key ~= worn then
			worn = key
			local holder = tabs.Collection.Icon
			holder:ClearAllChildren()
			Pictures.cell(holder, outfit, 0)
		end
	end

	local function fit(screen: Vector2)
		local width, height = screen.X, screen.Y
		local growth = math.clamp((height - SHORT) / (TALL - SHORT), 0, 1)
		local function mix(short: number, tall: number): number
			return math.round(short + (tall - short) * growth)
		end
		local middle = width / 2

		-- Upper bar, from both sides.
		local barHeight, top = mix(38, 44), mix(8, 14)
		local y = top + barHeight / 2
		for index, name in CORNER do
			local x = width - MARGIN - barHeight / 2 - (#CORNER - index) * (barHeight + 8)
			put(buttons[name], x, y, barHeight, barHeight)
		end
		local left = ROBLOX_WIDTH
		local rest = width - left - SPARKS_WIDTH - TICKETS_WIDTH - 16 - MARGIN - #CORNER * (barHeight + 8) - 4
		for _, chip in
			{
				{ levelChip, math.clamp(rest, LEVEL_WIDTH.Least, LEVEL_WIDTH.Most) },
				{ sparksChip, SPARKS_WIDTH },
				{ ticketsChip, TICKETS_WIDTH },
			} :: { { any } }
		do
			put(chip[1], left + chip[2] / 2, y, chip[2], barHeight)
			left += chip[2] + 8
		end
		experienceText.Visible = rest > 180

		-- The middle, from top to bottom. On very tall screens it goes a little down.
		local shift = math.max(height - TALL, 0) * 0.4
		title.TextSize = mix(30, 78)
		put(title, middle, mix(66, 146) + shift, title.TextSize * 7.4, title.TextSize * 1.15)
		tagline.Visible = growth > 0.6
		tagline.TextSize = 18
		put(tagline, middle, mix(90, 200) + shift, 560, 26)

		local gap, cardHeight = mix(8, 12), mix(74, 100)
		local cardWidth = math.min((width - 2 * MARGIN - (#cards - 1) * gap) / #cards, CARD_WIDTH)
		local cardTop = mix(92, 238) + shift
		local picture = cardHeight - mix(18, 28)
		for index, card in cards do
			local x = middle + (index - (#cards + 1) / 2) * (cardWidth + gap)
			put(card.Button, x, cardTop + cardHeight / 2, cardWidth, cardHeight)
			local textLeft = mix(9, 14) + picture + mix(8, 12)
			card.Picture.Position = UDim2.new(0, mix(9, 14), 0.5, 0)
			card.Picture.Size = UDim2.fromOffset(picture, picture)
			local textTop = mix(8, 15)
			card.Texts.Position = UDim2.fromOffset(textLeft, textTop)
			card.Texts.Size = UDim2.new(1, -textLeft - 6, 1, -2 * textTop)
			card.Name.TextSize = mix(14, 17)
			card.Players.TextSize = mix(12, 14)
		end
		y = cardTop + cardHeight + mix(6, 12)
		about.TextSize = mix(13, 15)
		put(about, middle, y + 9, math.min(width - 2 * MARGIN, 900), 18)
		y += 18 + mix(6, 16)
		local playHeight = mix(50, 66)
		put(play, middle, y + playHeight / 2, PLAY_WIDTH, playHeight)
		playLabel.TextSize = mix(20, 24)
		y += playHeight + mix(4, 10)
		status.TextSize = mix(13, 14)
		put(status, middle, y + 9, 700, 18)
		y += 18
		notice.TextSize = 13
		put(notice, middle, y + 9, math.min(width - 2 * MARGIN, 760), 18)

		-- Lower bar.
		local tabHeight, bottom = mix(58, 88), height - mix(8, 16)
		local tabGap = mix(8, 10)
		local tabWidth = math.min((width - 2 * MARGIN - (#TABS - 1) * tabGap) / #TABS, TAB_WIDTH)
		local icon = mix(28, 46)
		for index, name in TABS do
			local tab = tabs[name]
			local x = middle + (index - (#TABS + 1) / 2) * (tabWidth + tabGap)
			put(tab.Button, x, bottom - tabHeight / 2, tabWidth, tabHeight)
			tab.Icon.Position = UDim2.new(0.5, 0, 0, mix(6, 9) + icon / 2)
			tab.Icon.Size = UDim2.fromOffset(icon, icon)
			tab.Label.TextSize = mix(12, 13)
			tab.Label.Position = UDim2.new(0, 0, 1, -mix(20, 26))
			tab.Label.Size = UDim2.new(1, 0, 0, 16)
		end
		watching.TextSize = 13
		put(watching, middle, bottom - tabHeight - 13, 500, 16)
		put(version, width - MARGIN - VERSION_WIDTH / 2, height - 12, VERSION_WIDTH, 14)
		-- On a small phone the windows take all of the lower bar.
		version.Visible = middle + (tabWidth * #TABS + tabGap * (#TABS - 1)) / 2 < width - MARGIN - VERSION_WIDTH
	end

	return {
		Frame = frame,
		Play = play,
		Modes = modes,
		Tabs = buttons,
		Open = function()
			frame.Visible = true
			Ui.pop(scale)
		end,
		Fit = fit,
		Show = function(state: State)
			levelText.Text = say("Level", { level = state.Level })
			experienceText.Text = `{Ui.number(state.Experience)} / {Ui.number(state.Needed)}`
			fill(state.Experience / state.Needed)
			sparksText.Text = Ui.number(state.Sparks)
			sparksText.TextSize = if state.Sparks < 1e6 then 15 else 13
			ticketsText.Text = Ui.number(state.Tickets)
			for index, card in cards do
				local chosen = index == state.Arena
				local palette = THEME.Arenas[Config.Modes[index].Id]
				card.Outline.Color = if chosen then palette.Aurora[1] else COLORS.Outline
				card.Outline.Thickness = if chosen then 3 else 1.5
				card.Outline.Transparency = if chosen then 0 else 0.4
				card.Button.BackgroundColor3 = if chosen then palette.FloorCenter else COLORS.Panel
				local count = state.Crowds[index] or 0
				card.Players.Text = if count == 1 then say("OnePlayer") else say("Players", { count = count })
				card.Players.Visible = count > 0
				card.Name.Size = UDim2.new(1, 0, 1, if count > 0 then -22 else 0)
			end
			about.Text = say("Mode" .. Config.Modes[state.Arena].Id .. "Text")
			playLabel.Text = say(if state.Waiting then "Cancel" else "Play")
			status.Text, notice.Text, watching.Text = state.Status, state.Notice, state.Watching
			for name, tab in tabs do
				tab.Dot.Visible = state.Dots[name] == true
			end
			drawCell(state.Outfit)
		end,
	}
end

return MenuView
