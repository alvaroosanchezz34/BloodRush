--!strict
--[[
	MissionsWindow
	The gift of the day, and the missions of the day and of the week with how far they are.
	Missions do not have to be claimed: what they give arrives when a life ends.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Calendar = require(Shared.Economy.Calendar)
local Missions = require(Shared.Economy.Missions)
local Pass = require(Shared.Economy.Pass)
local Choices = require(Shared.Progress.Choices)

local Action = require(script.Parent.Action)
local Pictures = require(script.Parent.Pictures)
local Showcase = require(script.Parent.Showcase)
local Ui = require(script.Parent.Ui)
local WindowView = require(script.Parent.WindowView)
local describeMission = require(script.Parent.describeMission)
local say = require(script.Parent.say)

local COLORS = Config.Theme.Ui
local FONTS = Config.Theme.Fonts
local GIFTS = Config.Economy.Gifts

local WIDTH, INNER = 790, 740
local GIFT_GAP = 8
local GIFT_WIDTH = (INNER - (#GIFTS - 1) * GIFT_GAP) / #GIFTS
local GIFTS_TOP, GIFT_HEIGHT = 44, 96
local MISSIONS_TOP = GIFTS_TOP + GIFT_HEIGHT + 14
local COLUMN_GAP = 14
local COLUMN_WIDTH = (INNER - COLUMN_GAP) / 2
local ROW_TOP, ROW_HEIGHT, ROW_GAP = 28, 56, 7
local PROGRESS_LEFT = 172 -- how much of a mission has been done, after its bar

export type State = {
	Profile: Choices.Profile,
	Now: number,
	Bonus: string, -- what gives more experience now
}

export type MissionsWindow = {
	Window: WindowView.WindowView,
	Show: (state: State) -> (),
}

type Gift = { Frame: TextButton, Outline: UIStroke, Shade: Frame, Check: Frame }

type Row = {
	Frame: Frame,
	Text: TextLabel,
	Progress: TextLabel,
	Fill: (fraction: number, seconds: number?) -> (),
	Bar: Frame,
	Check: Frame,
	Rewards: { TextLabel }, -- sparks and points
}

local MissionsWindow = {}

-- Which gift comes next, from 1, and whether it can be taken now.
function MissionsWindow.gift(profile: Choices.Profile, now: number): (number, boolean)
	return profile.Gift.Step % #GIFTS + 1, profile.Gift.Day < Calendar.period("Day", now)
end

local function newGift(index: number, claim: () -> ()): Gift
	local outline = Ui.outline()
	local showcase = Showcase.new({
		Position = UDim2.fromOffset(8, 26),
		Size = UDim2.fromOffset(GIFT_WIDTH - 16, 60),
	})
	showcase.Draw({ GIFTS[index] }, 1)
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
		Position = UDim2.fromScale(0.5, 0.6),
		Size = UDim2.fromOffset(34, 34),
		ZIndex = 41,
	})
	Pictures.icon(check, "Check", COLORS.Positive)
	local button = Ui.plainButton({
		Name = `Gift{index}`,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(
			1 + (index - 1) * (GIFT_WIDTH + GIFT_GAP) + GIFT_WIDTH / 2,
			GIFTS_TOP + GIFT_HEIGHT / 2
		),
		Size = UDim2.fromOffset(GIFT_WIDTH, GIFT_HEIGHT),
		BackgroundColor3 = COLORS.Outline,
		BackgroundTransparency = 0.84,
	}, {
		Ui.corner(12),
		outline,
		Ui.text({
			Name = "Day",
			Position = UDim2.fromOffset(0, 6),
			Size = UDim2.new(1, 0, 0, 16),
			Font = FONTS.Strong,
			TextSize = 13,
			TextColor3 = COLORS.MutedText,
			Text = say("GiftDay", { day = index }),
		}),
		showcase.Frame,
		shade,
		check,
	})
	button.Activated:Connect(function()
		claim()
	end)
	return { Frame = button, Outline = outline, Shade = shade, Check = check }
end

local function newRow(parent: Instance, name: string, x: number, y: number): Row
	local text = Ui.text({
		Name = "Text",
		Position = UDim2.fromOffset(14, 7),
		Size = UDim2.new(1, -110, 0, 20),
		TextSize = 14,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local progress = Ui.text({
		Name = "Progress",
		Position = UDim2.fromOffset(PROGRESS_LEFT, 30),
		Size = UDim2.fromOffset(110, 16),
		TextSize = 13,
		TextColor3 = COLORS.MutedText,
		TextXAlignment = Enum.TextXAlignment.Left,
	})
	local bar, fill = Ui.bar({
		Name = "Bar",
		Position = UDim2.fromOffset(14, 34),
		Size = UDim2.fromOffset(PROGRESS_LEFT - 24, 8),
	})
	local check = Ui.group({ Name = "Check", Position = UDim2.fromOffset(14, 29), Size = UDim2.fromOffset(20, 20) })
	Pictures.icon(check, "Check", COLORS.Positive)
	local children: { any } = { Ui.corner(12), Ui.outline(0.6), text, progress, bar, check }
	local rewards: { TextLabel } = {}
	for index, icon in { "Sparks", "Pass" } do
		local top = 7 + (index - 1) * 22
		local holder = Ui.group({
			Name = icon,
			Position = UDim2.new(1, -78, 0, top),
			Size = UDim2.fromOffset(20, 20),
		})
		Pictures.icon(holder, icon)
		rewards[index] = Ui.text({
			Name = "Reward",
			Position = UDim2.new(1, -53, 0, top),
			Size = UDim2.fromOffset(46, 20),
			Font = FONTS.Strong,
			TextSize = 13,
			TextXAlignment = Enum.TextXAlignment.Left,
		})
		table.insert(children, holder)
		table.insert(children, rewards[index])
	end
	local frame = Ui.panel({
		Name = name,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(COLUMN_WIDTH, ROW_HEIGHT),
		BackgroundColor3 = COLORS.Outline,
		BackgroundTransparency = 0.84,
		Parent = parent,
	}, children)
	return {
		Frame = frame,
		Text = text,
		Progress = progress,
		Fill = fill,
		Bar = bar,
		Check = check,
		Rewards = rewards,
	}
end

function MissionsWindow.new(parent: Instance, claimGift: () -> ()): MissionsWindow
	local rowCount = math.max(Config.Missions.Day.Count, Config.Missions.Week.Count)
	local bonusTop = MISSIONS_TOP + ROW_TOP + rowCount * (ROW_HEIGHT + ROW_GAP) + 2
	local window = WindowView.new(parent, "Missions", WIDTH, bonusTop + 20)
	local content = window.Content
	local canClaim = false

	local function newTitle(name: string, x: number, y: number, width: number, text: string): TextLabel
		return Ui.text({
			Name = name,
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(width, 22),
			Font = FONTS.Strong,
			TextSize = 15,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = text,
			Parent = content,
		})
	end
	local function newNote(name: string, x: number, y: number, width: number): TextLabel
		return Ui.text({
			Name = name,
			Position = UDim2.fromOffset(x, y),
			Size = UDim2.fromOffset(width, 22),
			TextSize = 13,
			TextColor3 = COLORS.MutedText,
			TextXAlignment = Enum.TextXAlignment.Right,
			Text = "",
			Parent = content,
		})
	end

	local function claim()
		if canClaim then
			claimGift()
		end
	end
	newTitle("GiftTitle", 2, 9, 300, say("Gift"))
	local giftNote = newNote("GiftNote", 240, 9, INNER - 240)
	local claimButton = Action.new({
		Name = "ClaimGift",
		Position = UDim2.fromOffset(INNER - 80, 20),
		Size = UDim2.fromOffset(160, 40),
		Parent = content,
	}, claim)
	claimButton.Show("Accent", say("Claim"))
	local gifts: { Gift } = {}
	for index in GIFTS do
		gifts[index] = newGift(index, claim)
		gifts[index].Frame.Parent = content
	end

	local rows: { [string]: { Row } } = {}
	local notes: { [string]: TextLabel } = {}
	for column, period in Missions.PERIODS do
		local x = 1 + (column - 1) * (COLUMN_WIDTH + COLUMN_GAP)
		newTitle(period, x + 1, MISSIONS_TOP, COLUMN_WIDTH / 2, say("Missions" .. period))
		notes[period] = newNote("Note", x + COLUMN_WIDTH / 2, MISSIONS_TOP, COLUMN_WIDTH / 2)
		rows[period] = {}
		for index = 1, (Config.Missions :: any)[period].Count do
			local y = MISSIONS_TOP + ROW_TOP + (index - 1) * (ROW_HEIGHT + ROW_GAP)
			rows[period][index] = newRow(content, `{period}{index}`, x, y)
		end
	end
	local bonus = newNote("Bonus", 2, bonusTop, INNER)
	bonus.TextXAlignment, bonus.TextColor3 = Enum.TextXAlignment.Center, COLORS.Gold

	return {
		Window = window,
		Show = function(state: State)
			local profile, now = state.Profile, state.Now
			local following, available = MissionsWindow.gift(profile, now)
			canClaim = available
			claimButton.Button.Visible = available
			giftNote.Visible = not available
			giftNote.Text = say("NextGift", { time = Ui.countdown(Calendar.endOf("Day", now) - now) })
			-- After the last one it starts again: then all of them are to be taken.
			local taken = if following == 1 and available then 0 else profile.Gift.Step
			for index, gift in gifts do
				local isTaken = index <= taken
				local isNext = available and index == following
				gift.Shade.Visible, gift.Check.Visible = isTaken, isTaken
				gift.Outline.Color = if isNext then COLORS.Positive else COLORS.Outline
				gift.Outline.Thickness = if isNext then 3 else 1.5
				gift.Outline.Transparency = if isNext then 0 else 0.4
			end
			for period, list in rows do
				local term = Choices.term(profile, period, now)
				notes[period].Text = say("Renews", { time = Ui.countdown(Calendar.endOf(period, now) - now) })
				local missions = Missions.at(period, term.Period)
				for index, row in list do
					local mission = missions[index]
					local done = term.Done[tostring(index)] == true
					local count = math.min(term.Counts[mission.Stat] or 0, mission.Goal)
					row.Text.Text = describeMission(mission)
					row.Text.TextColor3 = if done then COLORS.MutedText else COLORS.Text
					row.Bar.Visible, row.Check.Visible = not done, done
					row.Progress.Text = if done
						then say("Done")
						elseif mission.Stat == "Seconds" then `{math.floor(count / 60)} / {mission.Goal / 60}`
						else `{Ui.number(count)} / {Ui.number(mission.Goal)}`
					row.Progress.Position = UDim2.fromOffset(if done then 42 else PROGRESS_LEFT, 30)
					row.Fill(count / mission.Goal)
					row.Rewards[1].Text = `{mission.Sparks}`
					row.Rewards[2].Text = `{Pass.points(mission.Points, state.Now)}`
				end
			end
			bonus.Text = state.Bonus
		end,
	}
end

return MissionsWindow
