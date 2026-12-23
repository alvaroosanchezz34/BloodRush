--!strict
--[[
	CupWeek
	The part of CupWindow about this week: the list, how the player is doing, the goals that
	anybody can reach and who won last week.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Cup = require(Shared.Economy.Cup)

local Pictures = require(script.Parent.Pictures)
local Scroll = require(script.Parent.Scroll)
local Ui = require(script.Parent.Ui)
local create = require(script.Parent.create)
local say = require(script.Parent.say)

local THEME = Config.Theme
local COLORS = THEME.Ui
local FONTS = THEME.Fonts
local CUP = Config.Cup
local LEFT = Enum.TextXAlignment.Left
local RIGHT = Enum.TextXAlignment.Right

-- For the three first places.
local MEDALS: { Color3 } = {
	THEME.Chests.GoldChest[2],
	THEME.Chests.SilverChest[2],
	THEME.Chests.BronzeChest[2],
}

local LIST_WIDTH, ROW_HEIGHT = 392, 26
local SIDE_LEFT = 412
local CARD_HEIGHT = 116
local LIVES_TOP, LIVES_HEIGHT, LIVES_GAP = 55, 22, 4
local GOALS_TOP, CHEST = CARD_HEIGHT + 10, 42
local LAST_TOP = GOALS_TOP + 88

export type State = {
	Cup: Cup.State,
	List: { Cup.Entry }, -- with the points of the player
	UserId: number,
	Place: number?,
	Lives: { number }, -- what the best ones of the player are worth
	Claimed: { [string]: boolean }, -- goals, by position
}

export type CupWeek = {
	Frame: Frame,
	Show: (state: State) -> (),
}

type Row = { Frame: Frame, Medal: Frame, Place: TextLabel, Name: TextLabel, Points: TextLabel }
type Goal = { Chest: Frame, Check: Frame, Points: TextLabel }

local CupWeek = {}

function CupWeek.medal(place: number): Color3
	return MEDALS[place] or COLORS.MutedText
end

local function newRow(parent: Instance, index: number): Row
	local medal = Ui.circle({ Name = "Medal", Position = UDim2.new(0, 24, 0.5, 0), Size = UDim2.fromOffset(20, 20) })
	local place = Ui.text({
		Name = "Place",
		Size = UDim2.new(0, 48, 1, 0),
		Font = FONTS.Strong,
		TextSize = 13,
		ZIndex = 2,
	})
	local name = Ui.text({
		Name = "Name",
		Position = UDim2.fromOffset(52, 0),
		Size = UDim2.new(1, -140, 1, 0),
		TextSize = 15,
		TextXAlignment = LEFT,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AutoLocalize = false,
	})
	local points = Ui.text({
		Name = "Points",
		Position = UDim2.new(1, -90, 0, 0),
		Size = UDim2.new(0, 80, 1, 0),
		Font = FONTS.Strong,
		TextSize = 15,
		TextXAlignment = RIGHT,
	})
	local frame = Ui.panel({
		Name = `Row{index}`,
		Position = UDim2.fromOffset(0, (index - 1) * ROW_HEIGHT),
		Size = UDim2.fromOffset(LIST_WIDTH - 10, ROW_HEIGHT - 2),
		BackgroundColor3 = COLORS.AccentStart,
		Parent = parent,
	}, { Ui.corner(8), medal, place, name, points })
	return { Frame = frame, Medal = medal, Place = place, Name = name, Points = points }
end

local function newGoal(parent: Instance, index: number, right: number): Goal
	local goal = CUP.Goals[index]
	local chest = Ui.group({
		Name = "Chest",
		Position = UDim2.fromOffset(right - CHEST, 0),
		Size = UDim2.fromOffset(CHEST, CHEST),
	})
	Pictures.good(chest, goal.Good, 1)
	local check = Ui.group({
		Name = "Check",
		Position = UDim2.fromOffset(right - 21, 20),
		Size = UDim2.fromOffset(24, 24),
		ZIndex = 30,
	})
	Pictures.icon(check, "Check", COLORS.Positive)
	local points = Ui.text({
		Name = "Points",
		Position = UDim2.fromOffset(right - 70, CHEST + 16),
		Size = UDim2.fromOffset(70, 16),
		TextSize = 12,
		TextXAlignment = RIGHT,
		Text = Ui.number(goal.Points),
	})
	Ui.group({ Name = `Goal{index}`, Size = UDim2.fromScale(1, 1), Parent = parent }, { chest, check, points })
	return { Chest = chest, Check = check, Points = points }
end

-- How much of the bar is full. All the goals are at the same distance, although each one
-- is further than the one before.
local function progressOf(points: number): number
	local before = 0
	for index, goal in CUP.Goals do
		if points < goal.Points then
			return (index - 1 + (points - before) / (goal.Points - before)) / #CUP.Goals
		end
		before = goal.Points
	end
	return 1
end

function CupWeek.new(parent: Instance, width: number, height: number): CupWeek
	local sideWidth = width - SIDE_LEFT
	local frame = Ui.group({ Name = "Week", Parent = parent })

	-- The list.
	local list: ScrollingFrame = create("ScrollingFrame", {
		Name = "List",
		Size = UDim2.fromOffset(LIST_WIDTH, height),
		CanvasSize = UDim2.new(),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = COLORS.Outline,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = frame,
	})
	local message = Ui.text({
		Name = "Message",
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.fromOffset(LIST_WIDTH - 20, 50),
		TextSize = 15,
		TextWrapped = true,
		TextXAlignment = LEFT,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = frame,
	})
	local rows: { Row } = {} -- created as they are needed

	-- The week of the player.
	local values: { TextLabel } = {}
	local children: { any } = { Ui.corner(14), Ui.outline(0.6) }
	for column, caption in { "CupPlace", "CupPoints" } do
		local left = UDim2.fromScale((column - 1) / 2, 0)
		values[column] = Ui.text({
			Name = caption,
			Position = left + UDim2.fromOffset(0, 6),
			Size = UDim2.new(0.5, 0, 0, 30),
			Font = FONTS.Display,
			TextSize = 26,
		})
		table.insert(children, values[column])
		table.insert(
			children,
			Ui.text({
				Name = "Caption",
				Position = left + UDim2.fromOffset(0, 35),
				Size = UDim2.new(0.5, 0, 0, 14),
				TextSize = 12,
				TextColor3 = COLORS.MutedText,
				Text = say(caption),
			})
		)
	end
	local note = Ui.text({
		Name = "Note",
		Position = UDim2.fromOffset(6, LIVES_TOP + LIVES_HEIGHT + 2),
		Size = UDim2.new(1, -12, 0, CARD_HEIGHT - LIVES_TOP - LIVES_HEIGHT - 4),
		TextSize = 12,
		TextWrapped = true,
	})
	table.insert(children, note)
	local lives: { Frame } = {} -- a column for each one of those that count
	local lifeWidth = (sideWidth - 24 - (CUP.Lives - 1) * LIVES_GAP) / CUP.Lives
	for index = 1, CUP.Lives do
		lives[index] = Ui.panel({
			Name = `Life{index}`,
			AnchorPoint = Vector2.new(0, 1),
			Position = UDim2.fromOffset(12 + (index - 1) * (lifeWidth + LIVES_GAP), LIVES_TOP + LIVES_HEIGHT),
			BackgroundTransparency = 0.1,
		}, { Ui.corner(3) })
		table.insert(children, lives[index])
	end
	Ui.panel({
		Name = "Own",
		Position = UDim2.fromOffset(SIDE_LEFT, 1),
		Size = UDim2.fromOffset(sideWidth, CARD_HEIGHT),
		BackgroundColor3 = COLORS.Outline,
		BackgroundTransparency = 0.84,
		Parent = frame,
	}, children)

	-- The goals.
	local goalsFrame = Ui.group({
		Name = "Goals",
		Position = UDim2.fromOffset(SIDE_LEFT, GOALS_TOP),
		Size = UDim2.fromOffset(sideWidth, CHEST + 32),
		Parent = frame,
	})
	local bar, fill = Ui.bar({
		Name = "GoalsBar",
		Position = UDim2.fromOffset(0, CHEST + 5),
		Size = UDim2.fromOffset(sideWidth, 8),
	})
	bar.Parent = goalsFrame
	local goals: { Goal } = {}
	for index in CUP.Goals do
		goals[index] = newGoal(goalsFrame, index, index * sideWidth / #CUP.Goals)
	end

	-- The first ones of last week.
	local last = Ui.group({
		Name = "Last",
		Position = UDim2.fromOffset(SIDE_LEFT, LAST_TOP),
		Size = UDim2.fromOffset(sideWidth, height - LAST_TOP),
		Parent = frame,
	}, {
		Ui.text({
			Name = "Title",
			Size = UDim2.new(1, 0, 0, 18),
			Font = FONTS.Strong,
			TextSize = 13,
			TextColor3 = COLORS.MutedText,
			TextXAlignment = LEFT,
			Text = say("CupLast"),
		}),
	})
	local winners: { TextLabel } = {}
	for index = 1, #MEDALS do
		winners[index] = Ui.text({
			Name = `Winner{index}`,
			Position = UDim2.fromOffset(0, 1 + index * 19),
			Size = UDim2.new(1, 0, 0, 18),
			TextSize = 14,
			TextColor3 = CupWeek.medal(index),
			TextXAlignment = LEFT,
			TextTruncate = Enum.TextTruncate.AtEnd,
			AutoLocalize = false,
			Parent = last,
		})
	end

	local function showList(state: State)
		for index = #rows + 1, #state.List do
			rows[index] = newRow(list, index)
		end
		local place = 0
		for index, row in rows do
			local entry = state.List[index]
			row.Frame.Visible = entry ~= nil
			if entry then
				local before = state.List[index - 1]
				place = if before and before.Points == entry.Points then place else index
				local hasMedal = place <= #MEDALS
				row.Medal.Visible = hasMedal
				row.Medal.BackgroundColor3 = CupWeek.medal(place)
				row.Place.Text = tostring(place)
				row.Place.TextColor3 = if hasMedal then COLORS.AccentText else COLORS.MutedText
				row.Name.Text = entry.Name
				row.Points.Text = Ui.number(entry.Points)
				row.Frame.BackgroundTransparency = if entry.UserId == state.UserId then 0.72 else 1
			end
		end
		list.CanvasSize = UDim2.fromOffset(0, #state.List * ROW_HEIGHT)
		message.Visible = #state.List == 0
		message.Text = say(if state.Cup.Available then "NoRecords" else "CupUnavailable")
	end

	local seen: number? = nil -- the place at which the list was left
	local function showOwn(state: State)
		local points = Cup.points(state.Lives)
		values[1].Text = if state.Place then tostring(state.Place) else "-"
		values[1].TextColor3 = if state.Place then COLORS.Gold else COLORS.MutedText
		values[2].Text = Ui.number(points)
		local highest = math.max(CUP.Full, state.Lives[1] or 0)
		for index, column in lives do
			local worth = state.Lives[index]
			column.Size = UDim2.fromOffset(lifeWidth, math.max((worth or 0) / highest * LIVES_HEIGHT, 3))
			column.BackgroundColor3 = if worth then COLORS.AccentStart else COLORS.Outline
		end
		local missing = Cup.missing(state.List, points)
		note.TextColor3 = if state.Cup.Counts then COLORS.MutedText else COLORS.Gold
		if not state.Cup.Counts then
			note.Text = say("CupPrivate")
		elseif state.Cup.Available and state.Place == nil then
			note.Text = say("CupMissing", { points = Ui.number(missing) })
		else
			note.Text = say("CupLives", { count = CUP.Lives })
		end
		fill(progressOf(points))
		for index, goal in goals do
			local isDone = state.Claimed[tostring(index)] == true
			goal.Check.Visible = isDone
			goal.Points.TextColor3 = if isDone then COLORS.Positive else COLORS.MutedText
		end
		if state.Place ~= seen then
			seen = state.Place
			-- In the middle of what can be seen, without cutting the first row.
			local above = (state.Place or 1) - 1 - math.floor(height / ROW_HEIGHT / 2)
			Scroll.to(list, Vector2.new(0, math.max(above, 0) * ROW_HEIGHT))
		end
	end

	return {
		Frame = frame,
		Show = function(state: State)
			showList(state)
			showOwn(state)
			last.Visible = #state.Cup.Winners > 0
			for index, label in winners do
				local winner = state.Cup.Winners[index]
				label.Text = if winner then `{index}.  {winner.Name}  ·  {Ui.number(winner.Points)}` else ""
			end
		end,
	}
end

return CupWeek
