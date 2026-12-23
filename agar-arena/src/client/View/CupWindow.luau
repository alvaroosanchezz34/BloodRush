--!strict
--[[
	CupWindow
	The weekly cup: this week, what each place wins and, apart from it, the biggest cells
	ever. Each part is in a file of its own.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Choices = require(Shared.Progress.Choices)

local CupPrizes = require(script.Parent.CupPrizes)
local CupRecords = require(script.Parent.CupRecords)
local CupWeek = require(script.Parent.CupWeek)
local Tabs = require(script.Parent.Tabs)
local Ui = require(script.Parent.Ui)
local WindowView = require(script.Parent.WindowView)
local say = require(script.Parent.say)

local WIDTH, INNER = 720, 670
local TABS_WIDTH, TABS_HEIGHT = 420, 40
local BODY_TOP, BODY_HEIGHT = TABS_HEIGHT + 12, 292
local TABS = { "WeekTab", "PrizesTab", "RecordsTab" }

export type State = {
	Week: CupWeek.State,
	Seconds: number, -- until the week ends
	Profile: Choices.Profile,
	Records: CupRecords.Records,
	Paint: number, -- for the pictures (position in Config.Paints)
}

export type CupWindow = {
	Window: WindowView.WindowView,
	Show: (state: State) -> (),
}

local CupWindow = {}

function CupWindow.new(parent: Instance): CupWindow
	local window = WindowView.new(parent, "Cup", WIDTH, BODY_TOP + BODY_HEIGHT)
	local content = window.Content
	local week = CupWeek.new(content, INNER, BODY_HEIGHT)
	local prizes = CupPrizes.new(content, INNER, BODY_HEIGHT)
	local records = CupRecords.new(content, INNER, BODY_HEIGHT)
	local parts = { week.Frame, prizes.Frame, records.Frame }
	for _, part in parts do
		part.Position = UDim2.fromOffset(0, BODY_TOP)
		part.Size = UDim2.fromOffset(INNER, BODY_HEIGHT)
	end
	local time = Ui.text({
		Name = "Time",
		Position = UDim2.fromOffset(TABS_WIDTH + 10, 0),
		Size = UDim2.fromOffset(INNER - TABS_WIDTH - 10, TABS_HEIGHT),
		TextSize = 14,
		TextColor3 = Config.Theme.Ui.Gold,
		TextXAlignment = Enum.TextXAlignment.Right,
		Text = "",
		Parent = content,
	})

	local state: State? = nil
	local chosen = 1
	local tabs: Tabs.Tabs
	local function show()
		tabs.Set(chosen)
		for index, part in parts do
			part.Visible = index == chosen
		end
		local current = state
		if current == nil then
			return
		end
		time.Text = if chosen < 3 then say("SeasonEnds", { time = Ui.countdown(current.Seconds) }) else ""
		if chosen == 1 then
			week.Show(current.Week)
		elseif chosen == 2 then
			prizes.Show(current.Week.Place, current.Paint)
		else
			records.Show(current.Profile, current.Records)
		end
	end
	local texts = { say("CupWeek"), say("CupPrizes"), say("Records") }
	tabs = Tabs.new(content, TABS, texts, 1, TABS_WIDTH, TABS_HEIGHT, function(index: number)
		chosen = index
		show()
	end)

	return {
		Window = window,
		Show = function(newState: State)
			state = newState
			show()
		end,
	}
end

return CupWindow
