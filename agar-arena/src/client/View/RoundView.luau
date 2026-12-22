--!strict
--[[
	RoundView
	How the round goes, at the top of the screen while playing: the time that is left and
	the mass of each team or, in the modes in which nobody comes back, how many are left and
	when the arena closes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Ui = require(script.Parent.Ui)
local say = require(script.Parent.say)

local THEME = Config.Theme
local COLORS = THEME.Ui
local FONTS = THEME.Fonts

local WIDTH, HEIGHT = 216, 56
local BAR_LEFT, BAR_TOP, BAR_HEIGHT = 12, 33, 15
local BAR_GAP = 3
local LEAST_SHARE = 0.17 -- of the bar, for its percentage to fit

export type State = {
	Time: string,
	Caption: string, -- what that time is about; only without teams
	IsUrgent: boolean,
	Alive: number, -- how many are left; only without teams
	Teams: { number }, -- mass of each one; empty when there are none
	Team: number, -- of the player
}

export type RoundView = {
	Frame: Frame,
	Show: (state: State) -> (),
}

local RoundView = {}

RoundView.BOTTOM = 10 + HEIGHT -- where it ends on the screen

local function text(name: string, x: number, y: number, width: number, height: number, size: number): TextLabel
	return Ui.text({
		Name = name,
		Position = UDim2.fromOffset(x, y),
		Size = UDim2.fromOffset(width, height),
		TextSize = size,
		Text = "",
	})
end

function RoundView.new(parent: Instance): RoundView
	local time = text("Time", 0, 5, WIDTH, 26, 21)
	time.Font = FONTS.Display
	local half = WIDTH / 2
	local caption = text("Caption", half, 34, half, 14, 12)
	local alive = text("Alive", 0, 7, half, 26, 21)
	alive.Font = FONTS.Display
	local aliveCaption = text("AliveCaption", 0, 34, half, 14, 12)
	aliveCaption.Text = say("Alive")
	caption.TextColor3, aliveCaption.TextColor3 = COLORS.MutedText, COLORS.MutedText
	local line = Ui.panel({
		Name = "Line",
		Position = UDim2.fromOffset(half, 12),
		Size = UDim2.new(0, 1, 1, -24),
		BackgroundColor3 = COLORS.Outline,
		BackgroundTransparency = 0.5,
	})
	local children: { any } = { Ui.corner(16), Ui.outline(), time, caption, alive, aliveCaption, line }
	local shares: { { Frame: Frame, Outline: UIStroke, Text: TextLabel } } = {}
	for index, color in THEME.Teams do
		local outline = Ui.outline(0, COLORS.Text)
		outline.Thickness = 2
		local percentage = Ui.text({
			Name = "Share",
			Size = UDim2.fromScale(1, 1),
			Font = FONTS.Strong,
			TextSize = 12,
			TextColor3 = COLORS.AccentText,
			Text = "",
		})
		shares[index] = {
			Outline = outline,
			Text = percentage,
			Frame = Ui.panel({
				Name = `Team{index}`,
				BackgroundColor3 = color,
				BackgroundTransparency = 0,
			}, { Ui.corner(5), outline, percentage }),
		}
		table.insert(children, shares[index].Frame)
	end
	local frame = Ui.panel({
		Name = "Round",
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.new(0.5, 0, 0, 10),
		Size = UDim2.fromOffset(WIDTH, HEIGHT),
		Parent = parent,
	}, children)

	return {
		Frame = frame,
		Show = function(state: State)
			local hasTeams = #state.Teams > 0
			time.Text = state.Time
			time.TextColor3 = if state.IsUrgent then COLORS.Danger else COLORS.Text
			time.Position = UDim2.fromOffset(if hasTeams then 0 else half, if hasTeams then 4 else 7)
			time.Size = UDim2.fromOffset(if hasTeams then WIDTH else half, 26)
			for _, element in { caption, alive, aliveCaption, line } :: { GuiObject } do
				element.Visible = not hasTeams
			end
			caption.Text, alive.Text = state.Caption, tostring(state.Alive)
			local total = 0
			for _, mass in state.Teams do
				total += mass
			end
			local width = WIDTH - 2 * BAR_LEFT - (#shares - 1) * BAR_GAP
			local x = BAR_LEFT
			local before = 0 -- mass of the teams that are already in the bar
			for index, share in shares do
				share.Frame.Visible = hasTeams and total > 0
				if share.Frame.Visible then
					local part = (state.Teams[index] or 0) / total
					share.Frame.Position = UDim2.fromOffset(x, BAR_TOP)
					share.Frame.Size = UDim2.fromOffset(math.max(width * part, 1), BAR_HEIGHT)
					share.Outline.Enabled = index == state.Team
					-- What each one ends in is rounded, so that they always add up to 100.
					local percent = math.round((before / total + part) * 100) - math.round(before / total * 100)
					share.Text.Text = if part >= LEAST_SHARE then `{percent} %` else ""
					x += width * part + BAR_GAP
					before += state.Teams[index] or 0
				end
			end
		end,
	}
end

return RoundView
