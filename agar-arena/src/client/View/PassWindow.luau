--!strict
--[[
	PassWindow
	The pass of this month: how far the player has got, and what each tier gives on the two
	tracks. Everything can be seen from the first day.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Calendar = require(Shared.Economy.Calendar)
local Pass = require(Shared.Economy.Pass)
local Choices = require(Shared.Progress.Choices)

local Action = require(script.Parent.Action)
local Pictures = require(script.Parent.Pictures)
local Purse = require(script.Parent.Purse)
local Scroll = require(script.Parent.Scroll)
local Showcase = require(script.Parent.Showcase)
local Ui = require(script.Parent.Ui)
local WindowView = require(script.Parent.WindowView)
local create = require(script.Parent.create)
local say = require(script.Parent.say)

local THEME = Config.Theme
local COLORS = THEME.Ui
local FONTS = THEME.Fonts
local PASS = Config.Pass

local WIDTH, INNER = 790, 740
local TIERS_TOP = 88
local LABELS_WIDTH = 84
local CELL_WIDTH, CELL_HEIGHT, CELL_GAP = 86, 96, 8
local NUMBER_HEIGHT = 20
local TIERS_HEIGHT = NUMBER_HEIGHT + 2 * (CELL_HEIGHT + CELL_GAP) + 8
local FOOTER_TOP = TIERS_TOP + TIERS_HEIGHT + 10
local HEIGHT = FOOTER_TOP + 46

export type Actions = {
	BuyPass: () -> (), -- with sparks
	BuyProduct: () -> (), -- with Robux
	ClaimPass: () -> (),
}

export type State = {
	Profile: Choices.Profile,
	Now: number,
	Paint: number,
	Price: string, -- in Robux; "" when it can only be paid with sparks
}

export type PassWindow = {
	Window: WindowView.WindowView,
	Show: (state: State) -> (),
}

type Cell = {
	Frame: TextButton,
	Outline: UIStroke,
	Showcase: Showcase.Showcase,
	Name: TextLabel,
	Shade: Frame,
	Check: Frame,
	Lock: Frame,
}

local PassWindow = {}

local function newText(name: string, x: number, y: number, width: number, height: number, size: number): TextLabel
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

local function newCell(track: Pass.Track, tier: number, claim: () -> ()): Cell
	local outline = Ui.outline()
	local showcase = Showcase.new({
		Position = UDim2.fromOffset(8, 6),
		Size = UDim2.fromOffset(CELL_WIDTH - 16, 56),
	})
	local name = Ui.text({
		Name = "Name",
		Position = UDim2.new(0, 3, 1, -32),
		Size = UDim2.new(1, -6, 0, 30),
		TextSize = 12,
		TextWrapped = true,
	})
	-- What has been claimed is darker.
	local shade = Ui.panel({
		Name = "Shade",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COLORS.Shade,
		BackgroundTransparency = 0.45,
		ZIndex = 40,
	}, { Ui.corner(12) })
	local check = Ui.group({
		Name = "Check",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.4),
		Size = UDim2.fromOffset(34, 34),
		ZIndex = 41,
	})
	Pictures.icon(check, "Check", COLORS.Positive)
	local lock = Ui.group({
		Name = "Lock",
		Position = UDim2.new(1, -23, 0, 4),
		Size = UDim2.fromOffset(19, 19),
		ZIndex = 41,
	})
	Pictures.icon(lock, "Lock")
	local row = if track == "Free" then 0 else 1
	local button = Ui.plainButton({
		Name = Pass.key(track, tier),
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(
			2 + (tier - 1) * (CELL_WIDTH + CELL_GAP) + CELL_WIDTH / 2,
			NUMBER_HEIGHT + 2 + row * (CELL_HEIGHT + CELL_GAP) + CELL_HEIGHT / 2
		),
		Size = UDim2.fromOffset(CELL_WIDTH, CELL_HEIGHT),
		BackgroundColor3 = COLORS.Outline,
		BackgroundTransparency = 0.84,
	}, { Ui.corner(12), outline, showcase.Frame, name, shade, check, lock })
	Ui.onPress(button, claim)
	return {
		Frame = button,
		Outline = outline,
		Showcase = showcase,
		Name = name,
		Shade = shade,
		Check = check,
		Lock = lock,
	}
end

function PassWindow.new(parent: Instance, actions: Actions): PassWindow
	local window = WindowView.new(parent, "Pass", WIDTH, HEIGHT)
	local showPurse = Purse.inTitle(window.Frame)
	local content = window.Content
	local pending = 0 -- how many things can be claimed

	-- The tier, the season and how far the next one is.
	local number = Ui.text({
		Name = "Tier",
		Size = UDim2.fromScale(1, 1),
		Font = FONTS.Display,
		TextSize = 28,
		TextColor3 = COLORS.AccentText,
		ZIndex = 2,
	})
	local medalColors = Ui.gradient()
	local medal = Ui.circle({
		Name = "Medal",
		Position = UDim2.fromOffset(34, 35),
		Size = UDim2.fromOffset(64, 64),
		BackgroundColor3 = Color3.new(1, 1, 1),
	}, { medalColors })
	local medalFrame = Ui.group({
		Name = "MedalNumber",
		Position = UDim2.fromOffset(2, 3),
		Size = UDim2.fromOffset(64, 64),
	}, { number })
	local season = newText("Season", 82, 0, 300, 28, 23)
	season.Font, season.TextColor3 = FONTS.Display, Color3.new(1, 1, 1)
	local seasonColors = Ui.gradient()
	seasonColors.Parent = season
	local time = newText("Time", 82, 29, 420, 16, 14)
	local points = newText("Points", 82, 29, 420, 16, 14)
	points.TextXAlignment = Enum.TextXAlignment.Right
	local bar, fill = Ui.bar({
		Name = "PointsBar",
		Position = UDim2.fromOffset(82, 52),
		Size = UDim2.fromOffset(420, 10),
	})
	-- The premium track, on the right: with sparks and, if there is a product, with Robux.
	local premium = Action.new({
		Name = "Premium",
		Position = UDim2.fromOffset(INNER - 100, 21),
		Size = UDim2.fromOffset(200, 40),
	}, actions.BuyPass)
	local product = Action.new({
		Name = "Product",
		Position = UDim2.fromOffset(INNER - 100, 64),
		Size = UDim2.fromOffset(200, 40),
	}, actions.BuyProduct)
	-- What they are for, next to them.
	local premiumNote = newText("PremiumNote", 262, 6, 240, 18, 14)
	premiumNote.TextXAlignment = Enum.TextXAlignment.Right
	premiumNote.TextColor3 = COLORS.Gold

	-- The tiers.
	local scroll: ScrollingFrame = create("ScrollingFrame", {
		Name = "Tiers",
		Position = UDim2.fromOffset(LABELS_WIDTH, TIERS_TOP),
		Size = UDim2.fromOffset(INNER - LABELS_WIDTH + 2, TIERS_HEIGHT),
		CanvasSize = UDim2.fromOffset(PASS.Tiers * (CELL_WIDTH + CELL_GAP) - CELL_GAP + 4, 0),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = COLORS.Outline,
		ScrollingDirection = Enum.ScrollingDirection.X,
	})
	local function claim()
		if pending > 0 then
			actions.ClaimPass()
		end
	end
	local cells: { [string]: Cell } = {}
	local numbers: { TextLabel } = {}
	for tier = 1, PASS.Tiers do
		numbers[tier] = Ui.text({
			Name = "Number",
			Position = UDim2.fromOffset(2 + (tier - 1) * (CELL_WIDTH + CELL_GAP), 0),
			Size = UDim2.fromOffset(CELL_WIDTH, NUMBER_HEIGHT - 2),
			Font = FONTS.Strong,
			TextSize = 13,
			Text = tostring(tier),
			Parent = scroll,
		})
		for _, track in Pass.TRACKS do
			local cell = newCell(track, tier, claim)
			cell.Frame.Parent = scroll
			cells[Pass.key(track, tier)] = cell
		end
	end
	for row, track in Pass.TRACKS do
		local title = newText(
			"Track" .. track,
			0,
			TIERS_TOP + NUMBER_HEIGHT + (row - 1) * (CELL_HEIGHT + CELL_GAP),
			LABELS_WIDTH - 6,
			CELL_HEIGHT,
			13
		)
		title.Font = FONTS.Strong
		title.TextColor3 = if track == "Free" then COLORS.Text else COLORS.Gold
		title.Text = say("Track" .. track)
		title.Parent = content
	end

	local about = newText("About", 2, FOOTER_TOP, 480, 40, 13)
	about.TextWrapped = true
	local claimAll = Action.new({
		Name = "Claim",
		Position = UDim2.fromOffset(INNER - 120, FOOTER_TOP + 21),
		Size = UDim2.fromOffset(240, 42),
		SelectionOrder = -1,
	}, claim)
	for _, element in
		{
			medal,
			medalFrame,
			season,
			time,
			points,
			bar,
			premium.Button,
			product.Button,
			premiumNote,
			scroll,
			about,
			claimAll.Button,
		} :: { any }
	do
		element.Parent = content
	end

	local function showCell(track: Pass.Track, tier: number, seasonIndex: number, completed: number, state: State)
		local term = Choices.term(state.Profile, "Month", state.Now)
		local cell, good = cells[Pass.key(track, tier)], Pass.reward(seasonIndex, track, tier)
		cell.Frame.Visible = good ~= nil
		if good == nil then
			return
		end
		local isOpen = track == "Free" or term.Premium
		local claimed = term.Claimed[Pass.key(track, tier)] == true
		local ready = isOpen and not claimed and tier <= completed
		cell.Showcase.Draw({ good }, state.Paint)
		cell.Name.Text = Showcase.name(good)
		cell.Name.TextColor3 = if good.Item then Showcase.color(good) else COLORS.MutedText
		cell.Shade.Visible, cell.Check.Visible = claimed, claimed
		cell.Lock.Visible = not isOpen
		cell.Outline.Color = if ready then COLORS.Positive else Showcase.color(good)
		cell.Outline.Thickness = if ready then 3 else 1.5
		cell.Outline.Transparency = if ready then 0 else 0.5
	end

	local open = window.Open
	local tierShown = 0
	window.Open = function()
		open()
		-- The first one that is not complete, with the one before it in view.
		Scroll.to(scroll, Vector2.new(math.max(tierShown - 2, 0) * (CELL_WIDTH + CELL_GAP), 0))
	end

	return {
		Window = window,
		Show = function(state: State)
			showPurse(state.Profile)
			local term = Choices.term(state.Profile, "Month", state.Now)
			local seasonIndex = Pass.season(term.Period)
			local id = PASS.Seasons[seasonIndex].Id
			local completed, rest = Pass.tier(term.Points)
			local colors = THEME.Seasons[id]
			local left = Calendar.endOf("Month", state.Now) - state.Now
			tierShown = completed
			pending = #Pass.pending(term)

			medalColors.Color = ColorSequence.new(colors[1], colors[2])
			seasonColors.Color = medalColors.Color
			number.Text = tostring(completed)
			season.Text = string.upper(say("Season" .. id))
			time.Text = say("SeasonEnds", { time = Ui.countdown(left) })
			points.Text = if completed == PASS.Tiers
				then say("PassComplete")
				else `{Ui.number(rest)} / {Ui.number(PASS.Points)}`
			fill(rest / PASS.Points)
			for tier = 1, PASS.Tiers do
				numbers[tier].TextColor3 = if tier <= completed then COLORS.Positive else COLORS.MutedText
				for _, track in Pass.TRACKS do
					showCell(track, tier, seasonIndex, completed, state)
				end
			end

			local isComplete = Pass.isComplete(seasonIndex, state.Profile.Owned)
			product.Button.Visible = state.Price ~= "" and not term.Premium and not isComplete
			if term.Premium or isComplete then
				premium.Show("Off", say(if term.Premium then "PremiumActive" else "PremiumOwned"), "Check")
				premiumNote.Text = ""
			else
				premium.ShowPrice(PASS.Sparks, state.Profile.Sparks, true)
				product.Show("Accent", state.Price)
				local count = 0
				for _ in PASS.Seasons[seasonIndex].Premium do
					count += 1
				end
				premiumNote.Text = say("PremiumNote", { count = count })
			end
			local isBoosted = Pass.points(1, state.Now) > 1
			about.Text = say(if isBoosted then "PassBoost" else "PassText", { boost = PASS.FinalBoost })
			about.TextColor3 = if isBoosted then COLORS.Gold else COLORS.MutedText
			if pending > 0 then
				claimAll.Show("Accent", say("ClaimAll", { count = pending }), "Gift")
			else
				claimAll.Show("Off", say("NothingToClaim"))
			end
		end,
	}
end

return PassWindow
