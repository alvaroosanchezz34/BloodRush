--!strict
--[[
	RankingView
	The list with the biggest ones. When this player is not among them, their own place is
	shown at the end. The names of the wild cells are in a softer colour, and the ones of
	the group of the player in another one.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Pictures = require(script.Parent.Pictures)
local Ui = require(script.Parent.Ui)
local say = require(script.Parent.say)

local COLORS = Config.Theme.Ui
local FONTS = Config.Theme.Fonts
local PLACES = Config.Contest.Ranking.Places
local WIDTH, MARGIN = 226, 14
local ROW_HEIGHT = 23
local TITLE_HEIGHT = 34

export type Entry = {
	Place: number,
	Name: string,
	Mass: number?, -- nil when it is not known
	Color: Color3,
	IsKing: boolean,
	IsMe: boolean,
	IsWild: boolean,
	IsCompanion: boolean,
}

type Row = {
	Frame: Frame,
	Mark: Frame,
	Place: TextLabel,
	Dot: Frame,
	Crown: Frame,
	Name: TextLabel,
	Mass: TextLabel,
}

export type RankingView = {
	Frame: Frame,
	Show: (entries: { Entry }) -> (),
}

local RankingView = {
	SIDE = WIDTH + MARGIN, -- what it takes of the right side of the screen
}

local function cell(name: string, x: number, width: number, align: Enum.TextXAlignment): TextLabel
	return Ui.text({
		Name = name,
		Position = UDim2.fromOffset(x, 0),
		Size = UDim2.new(0, width, 1, 0),
		TextSize = 14,
		TextXAlignment = align,
		TextTruncate = Enum.TextTruncate.AtEnd,
	})
end

local function newRow(index: number): Row
	local mark = Ui.panel({
		Name = "Mark",
		Position = UDim2.fromOffset(6, 1),
		Size = UDim2.new(1, -12, 1, -2),
		BackgroundColor3 = COLORS.AccentStart,
		BackgroundTransparency = 0.82,
	}, { Ui.corner(6) })
	local dot = Ui.circle({
		Name = "Dot",
		Position = UDim2.new(0, 42, 0.5, 0),
		Size = UDim2.fromOffset(9, 9),
	})
	local crown = Ui.group({
		Name = "Crown",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0, 42, 0.5, 0),
		Size = UDim2.fromOffset(17, 17),
	})
	Pictures.crown(crown)
	local place = cell("Place", 7, 20, Enum.TextXAlignment.Right)
	place.TextColor3 = COLORS.MutedText
	local name = cell("Name", 54, 108, Enum.TextXAlignment.Left)
	name.AutoLocalize = false
	local mass = cell("Mass", 162, WIDTH - 162 - 14, Enum.TextXAlignment.Right)
	local frame = Ui.group({
		Name = `Row{index}`,
		Position = UDim2.fromOffset(0, TITLE_HEIGHT + (index - 1) * ROW_HEIGHT),
		Size = UDim2.new(1, 0, 0, ROW_HEIGHT),
		Visible = false,
	}, { mark, dot, crown, place, name, mass } :: { any })
	return { Frame = frame, Mark = mark, Place = place, Dot = dot, Crown = crown, Name = name, Mass = mass }
end

function RankingView.new(parent: Instance): RankingView
	local rows: { Row } = {}
	local frame = Ui.panel({
		Name = "Ranking",
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -MARGIN, 0, MARGIN),
		Size = UDim2.fromOffset(WIDTH, TITLE_HEIGHT),
		BackgroundTransparency = 0.4,
		Parent = parent,
	}, {
		Ui.corner(12),
		Ui.text({
			Name = "Title",
			Position = UDim2.fromOffset(14, 4),
			Size = UDim2.new(1, -28, 0, TITLE_HEIGHT - 4),
			Font = FONTS.Strong,
			TextSize = 13,
			TextColor3 = COLORS.MutedText,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = say("Ranking"),
		}),
	})
	for index = 1, PLACES + 1 do
		rows[index] = newRow(index)
		rows[index].Frame.Parent = frame
	end

	return {
		Frame = frame,
		Show = function(entries: { Entry })
			for index, row in rows do
				local entry = entries[index]
				row.Frame.Visible = entry ~= nil
				if entry then
					row.Mark.Visible = entry.IsMe
					row.Place.Text = tostring(entry.Place)
					row.Dot.Visible = not entry.IsKing
					row.Dot.BackgroundColor3 = entry.Color
					row.Crown.Visible = entry.IsKing
					row.Name.Text = entry.Name
					row.Name.Font = if entry.IsMe then FONTS.Strong else FONTS.Body
					row.Name.TextColor3 = if entry.IsWild
						then COLORS.MutedText
						elseif entry.IsCompanion then COLORS.Positive
						else COLORS.Text
					row.Mass.Text = if entry.Mass then Ui.number(entry.Mass) else ""
				end
			end
			frame.Size = UDim2.fromOffset(WIDTH, TITLE_HEIGHT + #entries * ROW_HEIGHT + 8)
		end,
	}
end

return RankingView
