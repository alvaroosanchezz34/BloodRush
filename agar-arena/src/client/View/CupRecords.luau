--!strict
--[[
	CupRecords
	The part of CupWindow with the biggest cells ever, of all the servers, and the figures of
	this player.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Choices = require(Shared.Progress.Choices)
local Levels = require(Shared.Progress.Levels)

local Ui = require(script.Parent.Ui)
local say = require(script.Parent.say)

local COLORS = Config.Theme.Ui
local FONTS = Config.Theme.Fonts
local PLACES = Config.Progress.Records.Places
local LEFT_WIDTH, RIGHT_LEFT = 350, 400
local TITLE_HEIGHT = 30
local FIGURE_HEIGHT = 38

export type Records = {
	Available: boolean,
	List: { { Name: string, Mass: number } },
}

export type CupRecords = {
	Frame: Frame,
	Show: (profile: Choices.Profile, records: Records) -> (),
}

type Row = { Frame: Frame, Name: TextLabel, Value: TextLabel }

local CupRecords = {}

local function title(parent: Instance, x: number, width: number, text: string)
	Ui.text({
		Name = "Title",
		Position = UDim2.fromOffset(x, 0),
		Size = UDim2.fromOffset(width, 22),
		Font = FONTS.Strong,
		TextSize = 14,
		TextColor3 = COLORS.MutedText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = text,
		Parent = parent,
	})
end

local function newRow(parent: Instance, index: number, x: number, width: number, height: number): Row
	local name = Ui.text({
		Name = "Name",
		Size = UDim2.new(1, -80, 1, 0),
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
	local value = Ui.text({
		Name = "Value",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.fromScale(1, 0),
		Size = UDim2.new(0, 80, 1, 0),
		Font = FONTS.Strong,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	local frame = Ui.group({
		Name = `Row{index}`,
		Position = UDim2.fromOffset(x, TITLE_HEIGHT + (index - 1) * height),
		Size = UDim2.fromOffset(width, height),
		Parent = parent,
	}, { name, value })
	return { Frame = frame, Name = name, Value = value }
end

function CupRecords.new(parent: Instance, width: number, height: number): CupRecords
	local frame = Ui.group({ Name = "Records", Parent = parent })
	local rightWidth, rowHeight = width - RIGHT_LEFT, (height - TITLE_HEIGHT) / PLACES
	title(frame, 2, LEFT_WIDTH, say("WorldRecords"))
	title(frame, RIGHT_LEFT, rightWidth, say("YourRecords"))
	local message = Ui.text({
		Name = "Message",
		Position = UDim2.fromOffset(2, TITLE_HEIGHT),
		Size = UDim2.fromOffset(LEFT_WIDTH, 60),
		TextSize = 15,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextYAlignment = Enum.TextYAlignment.Top,
		Parent = frame,
	})
	local places: { Row } = {}
	for index = 1, PLACES do
		places[index] = newRow(frame, index, 2, LEFT_WIDTH, rowHeight)
		places[index].Name.TextColor3 = if index == 1 then COLORS.Gold else COLORS.Text
		places[index].Name.AutoLocalize = false
	end
	local own: { Row } = {}
	for index = 1, 6 do
		own[index] = newRow(frame, index, RIGHT_LEFT, rightWidth, FIGURE_HEIGHT)
		own[index].Name.TextColor3 = COLORS.MutedText
		own[index].Value.TextSize = 18
	end

	return {
		Frame = frame,
		Show = function(profile: Choices.Profile, records: Records)
			message.Visible = #records.List == 0
			message.Text = say(if records.Available then "NoRecords" else "RecordsUnavailable")
			for index, row in places do
				local record = records.List[index]
				row.Frame.Visible = record ~= nil
				if record then
					row.Name.Text = `{index}.  {record.Name}`
					row.Value.Text = Ui.number(record.Mass)
				end
			end
			local level = Levels.of(profile.Experience)
			for index, figure in
				{
					{ say("BestMass"), Ui.number(profile.BestMass) },
					{ say("Lives"), Ui.number(profile.Lives) },
					{ say("TotalAbsorbed"), Ui.number(profile.Absorbed) },
					{ say("TotalKingTime"), Ui.duration(profile.KingSeconds) },
					{ say("RoundsWon"), tostring(profile.Wins + profile.TeamWins) },
					{ say("LevelReached"), tostring(level) },
				}
			do
				own[index].Name.Text, own[index].Value.Text = figure[1], figure[2]
			end
		end,
	}
end

return CupRecords
