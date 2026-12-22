--!strict
--[[
	RewardView
	What the player has just received, over everything else. When it comes from a chest or
	from the gachapon, that is opened first. Pressing anywhere shows everything at once.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Goods = require(ReplicatedStorage.Shared.Config.Goods)

local Pictures = require(script.Parent.Pictures)
local Showcase = require(script.Parent.Showcase)
local Ui = require(script.Parent.Ui)
local create = require(script.Parent.create)
local say = require(script.Parent.say)

local THEME = Config.Theme
local COLORS = THEME.Ui
local FONTS = THEME.Fonts
local CENTER = Vector2.new(0.5, 0.5)

local WIDTH, HEIGHT = 760, 450 -- of what there is in the middle
local OPEN_SECONDS = 0.95 -- that the chest shakes
local LEAVE_SECONDS = 0.25 -- that it takes to disappear
local EACH_SECONDS = 0.11 -- between two prizes
local SHAKE_DEGREES = 7
local RAYS, RAY_DEGREES = 6, 26 -- how many, and how much they turn each second
local BRIGHT_RARITY = 4 -- from this one up, there are rays behind it
local PRIZES_Y = 226 -- the middle of the prizes

-- How prizes are arranged, depending on how many there are.
type Layout = { Most: number, Columns: number, Width: number, Height: number, HasText: boolean }
local LAYOUTS: { Layout } = {
	{ Most = 1, Columns = 1, Width = 220, Height = 250, HasText = true },
	{ Most = 4, Columns = 4, Width = 164, Height = 190, HasText = true },
	{ Most = 10, Columns = 5, Width = 138, Height = 152, HasText = true },
	{ Most = 21, Columns = 7, Width = 98, Height = 98, HasText = false },
}

export type Prize = {
	Good: Goods.Good,
	Refund: number, -- sparks given instead; 0 when it is new
}

export type Content = {
	Title: string,
	Text: string, -- under the title
	Opens: string?, -- what has to be opened: the Id of a chest, or "Gacha"
	Closed: string?, -- the title until then
	Prizes: { Prize },
	Paint: number,
	CanWear: boolean, -- there is a single prize and it can be worn
}

export type Actions = {
	Opened: () -> (), -- what was closed
	Revealed: (rarity: number) -> (), -- a prize, or several at once: that of the best one
}

export type RewardView = {
	Frame: TextButton, -- the whole screen
	Continue: TextButton,
	Wear: TextButton,
	Show: (content: Content) -> (),
	Hide: () -> (),
	-- Everything appears now. Returns false when it already had.
	Finish: () -> boolean,
	Update: (dt: number) -> (),
	Fit: (screen: Vector2) -> (),
}

type Tile = { Frame: Frame, Scale: UIScale, Rarity: number }

local RewardView = {}

local function layoutFor(count: number): Layout
	for _, layout in LAYOUTS do
		if count <= layout.Most then
			return layout
		end
	end
	return LAYOUTS[#LAYOUTS]
end

local function newTile(prize: Prize, layout: Layout, paint: number): Tile
	local good, width, height = prize.Good, layout.Width, layout.Height
	local color, rarity = Showcase.color(good), Showcase.rarity(good)
	local scale = Instance.new("UIScale")
	local big = width > 200
	local nameHeight = if big then 22 else 34 -- one line or two
	local textHeight = if layout.HasText then nameHeight + 24 else 0
	local picture = height - textHeight - 24
	local showcase = Showcase.new({
		Position = UDim2.fromOffset(12, 12),
		Size = UDim2.fromOffset(width - 24, picture),
	})
	showcase.Draw({ good }, paint)
	local children: { any } = { Ui.corner(18), Ui.outline(0, color), scale, showcase.Frame }
	if layout.HasText then
		table.insert(
			children,
			Ui.text({
				Name = "Name",
				Position = UDim2.new(0, 6, 1, -nameHeight - 28),
				Size = UDim2.new(1, -12, 0, nameHeight),
				Font = FONTS.Strong,
				TextSize = if big then 17 else 14,
				TextWrapped = not big,
				Text = Showcase.name(good),
			})
		)
		table.insert(
			children,
			Ui.text({
				Name = "Note",
				Position = UDim2.new(0, 6, 1, -27),
				Size = UDim2.new(1, -12, 0, 16),
				TextSize = if big then 14 else 12,
				TextColor3 = if prize.Refund > 0 then COLORS.MutedText else color,
				Text = if prize.Refund > 0
					then say("Repeated", { count = prize.Refund })
					elseif rarity > 0 then say("Rarity" .. Config.Rarities[rarity].Id)
					else "",
			})
		)
	elseif prize.Refund > 0 then
		showcase.Frame.Position = UDim2.fromOffset(12, 6)
		table.insert(
			children,
			Ui.text({
				Name = "Note",
				Position = UDim2.new(0, 2, 1, -20),
				Size = UDim2.new(1, -4, 0, 16),
				TextSize = 12,
				TextColor3 = COLORS.MutedText,
				Text = say("Repeated", { count = prize.Refund }),
			})
		)
	end
	local frame = Ui.panel({
		Name = good.Item or good.Kind,
		AnchorPoint = CENTER,
		Size = UDim2.fromOffset(width, height),
		BackgroundColor3 = COLORS.Panel:Lerp(color, 0.16),
		BackgroundTransparency = 0.05,
		Visible = false,
		ZIndex = 3,
	}, children)
	return { Frame = frame, Scale = scale, Rarity = rarity }
end

function RewardView.new(parent: Instance, actions: Actions): RewardView
	local scale = Instance.new("UIScale")
	local title = Ui.text({
		Name = "Title",
		Position = UDim2.fromOffset(0, 8),
		Size = UDim2.new(1, 0, 0, 38),
		Font = FONTS.Display,
		TextSize = 30,
		ZIndex = 3,
	})
	local note = Ui.text({
		Name = "Text",
		Position = UDim2.fromOffset(0, 48),
		Size = UDim2.new(1, 0, 0, 22),
		TextSize = 15,
		TextColor3 = COLORS.MutedText,
		ZIndex = 3,
	})
	-- Light that turns behind what is special.
	local rays = Ui.group({
		Name = "Rays",
		AnchorPoint = CENTER,
		Position = UDim2.new(0.5, 0, 0, PRIZES_Y),
		Size = UDim2.fromOffset(420, 420),
		Visible = false,
	})
	local bars: { Frame } = {}
	for index = 1, RAYS do
		bars[index] = create("Frame", {
			AnchorPoint = CENTER,
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(0.11, 1),
			Rotation = index * 180 / RAYS,
			BackgroundTransparency = 0.82,
			BorderSizePixel = 0,
			Parent = rays,
		})
	end
	local box = Ui.group({
		Name = "Box",
		AnchorPoint = CENTER,
		Position = UDim2.new(0.5, 0, 0, PRIZES_Y),
		Size = UDim2.fromOffset(210, 210),
		ZIndex = 4,
	})
	local continue = Ui.button("Accent", say("Continue"), {
		Name = "Continue",
		Size = UDim2.fromOffset(220, 50),
		ZIndex = 5,
	})
	local wear = Ui.button("Quiet", say("Wear"), {
		Name = "Wear",
		Position = UDim2.new(0.5, -120, 0, HEIGHT - 30),
		Size = UDim2.fromOffset(180, 46),
		ZIndex = 5,
	})
	local stage = Ui.group({
		Name = "Stage",
		AnchorPoint = CENTER,
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
	}, { scale, title, note, rays, box, continue, wear } :: { any })
	local frame: TextButton = create("TextButton", {
		Name = "Reward",
		Size = UDim2.fromScale(1, 1),
		AutoButtonColor = false,
		BackgroundColor3 = COLORS.Shade,
		BackgroundTransparency = 0.03,
		BorderSizePixel = 0,
		Text = "",
		Visible = false,
		ZIndex = 80,
		Parent = parent,
	}, { stage })

	local current: Content? = nil
	local tiles: { Tile } = {}
	local lid: Frame? = nil -- what opens
	local time = 0 -- since it was shown
	local shown = 0 -- tiles that have appeared
	local isClosed = false -- what has to be opened

	-- Shows the tiles that are left until that one.
	local function reveal(last: number)
		title.Text = if current then current.Title else ""
		local best = 0
		for index = shown + 1, last do
			local tile = tiles[index]
			tile.Frame.Visible = true
			Ui.pop(tile.Scale)
			best = math.max(best, tile.Rarity, 1)
		end
		shown = last
		if #tiles == 1 and best >= BRIGHT_RARITY then
			rays.Visible = true
			for _, bar in bars do
				bar.BackgroundColor3 = THEME.Rarities[best]
			end
		end
		if best > 0 then
			actions.Revealed(best)
		end
	end

	-- When everything is in view, it can be closed.
	local function settle()
		box.Visible = false
		continue.Visible = true
		wear.Visible = current ~= nil and current.CanWear
		continue.Position = UDim2.new(0.5, if wear.Visible then 90 else 0, 0, HEIGHT - 30)
	end

	return {
		Frame = frame,
		Continue = continue,
		Wear = wear,
		Show = function(content: Content)
			current = content
			title.Text, note.Text = content.Closed or content.Title, content.Text
			for _, tile in tiles do
				tile.Frame:Destroy()
			end
			table.clear(tiles)
			local count = math.min(#content.Prizes, LAYOUTS[#LAYOUTS].Most)
			local layout = layoutFor(count)
			local gap = 12
			local columns = math.min(layout.Columns, count)
			local rows = math.ceil(count / math.max(columns, 1))
			for index = 1, count do
				local tile = newTile(content.Prizes[index], layout, content.Paint)
				local row = math.floor((index - 1) / columns)
				local inRow = if row == rows - 1 then count - row * columns else columns
				local column = (index - 1) % columns
				tile.Frame.Position = UDim2.new(
					0.5,
					(column - (inRow - 1) / 2) * (layout.Width + gap),
					0,
					PRIZES_Y + (row - (rows - 1) / 2) * (layout.Height + gap)
				)
				tile.Frame.Parent = stage
				tiles[index] = tile
			end
			box:ClearAllChildren()
			lid = nil
			box.Visible = content.Opens ~= nil
			if content.Opens == "Gacha" then
				Pictures.icon(box, "Gacha")
			elseif content.Opens then
				lid = Pictures.chest(box, content.Opens)
			end
			box.Rotation = 0
			rays.Visible, continue.Visible, wear.Visible = false, false, false
			isClosed = content.Opens ~= nil
			time = if isClosed then 0 else OPEN_SECONDS + LEAVE_SECONDS
			shown = 0
			frame.Visible = true
		end,
		Hide = function()
			frame.Visible = false
			current = nil
		end,
		Finish = function(): boolean
			if continue.Visible then
				return false
			end
			reveal(#tiles)
			settle()
			return true
		end,
		Update = function(dt: number)
			if not frame.Visible then
				return
			end
			rays.Rotation += RAY_DEGREES * dt
			if continue.Visible then
				return
			end
			time += dt
			if time < OPEN_SECONDS then
				-- It shakes more and more.
				local strength = (time / OPEN_SECONDS) ^ 2
				box.Rotation = SHAKE_DEGREES * strength * math.sin(time * 46)
				return
			end
			if isClosed then
				isClosed = false
				actions.Opened()
			end
			box.Rotation = 0
			local leaving = math.min((time - OPEN_SECONDS) / LEAVE_SECONDS, 1)
			if lid then
				lid.Position = UDim2.fromScale(0, -0.35 * leaving)
				lid.Rotation = -18 * leaving
			end
			if leaving < 1 then
				return
			end
			box.Visible = false
			local due = math.floor((time - OPEN_SECONDS - LEAVE_SECONDS) / EACH_SECONDS) + 1
			if shown == #tiles then
				settle()
			elseif due > shown then
				reveal(shown + 1)
			end
		end,
		Fit = function(screen: Vector2)
			scale.Scale = math.min((screen.X - 16) / WIDTH, (screen.Y - 16) / HEIGHT, 1.25)
		end,
	}
end

return RewardView
