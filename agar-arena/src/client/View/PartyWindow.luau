--!strict
--[[
	PartyWindow
	The group of the player: who is in it and where they are, and the people of this server
	to invite.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Choices = require(Shared.Progress.Choices)

local Action = require(script.Parent.Action)
local Pictures = require(script.Parent.Pictures)
local Ui = require(script.Parent.Ui)
local WindowView = require(script.Parent.WindowView)
local say = require(script.Parent.say)

local COLORS = Config.Theme.Ui
local FONTS = Config.Theme.Fonts
local SLOTS = Config.Party.MaxMembers

local WIDTH, INNER = 720, 670
local SLOT_GAP, SLOT_HEIGHT = 8, 122
local SLOT_WIDTH = (INNER - (SLOTS - 1) * SLOT_GAP) / SLOTS
local PICTURE = 60
local BUTTONS_TOP, BUTTON_HEIGHT = SLOT_HEIGHT + 12, 42
local CALL_WIDTH, LEAVE_WIDTH = 200, 120
local LIST_TOP = BUTTONS_TOP + BUTTON_HEIGHT + 14
local ROWS_TOP = LIST_TOP + 28
local COLUMNS, COLUMN_GAP = 2, 12
local COLUMN_WIDTH = (INNER - COLUMN_GAP) / COLUMNS
local ROW_HEIGHT, ROW_GAP = 48, 7
local INVITE_WIDTH, INVITE_HEIGHT = 104, 40
local LEAST_ROWS = 3 -- for which there is always room

export type Member = {
	UserId: number,
	Name: string,
	Arena: number,
	Playing: boolean,
	Outfit: Choices.Outfit,
}

-- Somebody of this server who is not in the group.
export type Other = { UserId: number, Name: string, IsFriend: boolean, IsInvited: boolean }

export type State = { Members: { Member }, Others: { Other } }

export type Actions = {
	Invite: (userId: number) -> (),
	Call: () -> (), -- friends who are not in the server
	Leave: () -> (),
}

export type PartyWindow = {
	Window: WindowView.WindowView,
	Show: (state: State) -> (),
}

type Slot = { Picture: Frame, Empty: Frame, Name: TextLabel, Place: TextLabel, Worn: string }
type Row = { Frame: Frame, Name: TextLabel, Friend: TextLabel, Invite: Action.Action, UserId: number }

local PartyWindow = {}

local function newSlot(parent: Instance, index: number): Slot
	local picture = Ui.group({
		Name = "Picture",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(0.5, 0, 0, 14 + PICTURE / 2),
		Size = UDim2.fromOffset(PICTURE, PICTURE),
	})
	local empty = Ui.circle({
		Name = "Empty",
		Position = UDim2.new(0.5, 0, 0, 14 + PICTURE / 2),
		Size = UDim2.fromOffset(PICTURE - 12, PICTURE - 12),
		BackgroundColor3 = COLORS.Outline,
		BackgroundTransparency = 0.85,
	}, { Ui.outline(0.6) })
	local name = Ui.text({
		Name = "Name",
		Position = UDim2.fromOffset(4, PICTURE + 20),
		Size = UDim2.new(1, -8, 0, 18),
		Font = FONTS.Strong,
		TextSize = 13,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AutoLocalize = false,
		Text = "",
	})
	local place = Ui.text({
		Name = "Place",
		Position = UDim2.fromOffset(2, PICTURE + 38),
		Size = UDim2.new(1, -4, 0, 16),
		TextSize = 12,
		Text = "",
	})
	Ui.panel({
		Name = `Member{index}`,
		Position = UDim2.fromOffset(1 + (index - 1) * (SLOT_WIDTH + SLOT_GAP), 1),
		Size = UDim2.fromOffset(SLOT_WIDTH, SLOT_HEIGHT),
		BackgroundColor3 = COLORS.Outline,
		BackgroundTransparency = 0.84,
		Parent = parent,
	}, { Ui.corner(14), Ui.outline(0.6), picture, empty, name, place })
	return { Picture = picture, Empty = empty, Name = name, Place = place, Worn = "" }
end

local function showMember(slot: Slot, member: Member?)
	slot.Empty.Visible = member == nil
	local worn = ""
	if member then
		local outfit = member.Outfit
		worn = `{outfit.Skin} {outfit.Paint} {outfit.Hat}`
		slot.Name.Text = member.Name
		slot.Place.Text = say(if member.Playing then "Mode" .. Config.Modes[member.Arena].Id else "InMenu")
		slot.Place.TextColor3 = if member.Playing then COLORS.Positive else COLORS.MutedText
	else
		slot.Name.Text, slot.Place.Text = "", ""
	end
	if worn ~= slot.Worn then
		slot.Worn = worn
		slot.Picture:ClearAllChildren()
		if member then
			Pictures.cell(slot.Picture, member.Outfit, 0)
		end
	end
end

local function newRow(parent: Instance, index: number, invite: (userId: number) -> ()): Row
	local column, line = (index - 1) % COLUMNS, math.floor((index - 1) / COLUMNS)
	local name = Ui.text({
		Name = "Name",
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AutoLocalize = false,
	})
	local friend = Ui.text({
		Name = "Friend",
		Position = UDim2.fromOffset(14, 25),
		Size = UDim2.new(1, -INVITE_WIDTH - 30, 0, 14),
		TextSize = 12,
		TextColor3 = COLORS.Positive,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = say("Friend"),
	})
	local frame = Ui.panel({
		Name = `Other{index}`,
		Position = UDim2.fromOffset(1 + column * (COLUMN_WIDTH + COLUMN_GAP), ROWS_TOP + line * (ROW_HEIGHT + ROW_GAP)),
		Size = UDim2.fromOffset(COLUMN_WIDTH, ROW_HEIGHT),
		BackgroundColor3 = COLORS.Outline,
		BackgroundTransparency = 0.84,
		Parent = parent,
	}, { Ui.corner(12), name, friend })
	local row: Row
	local action = Action.new({
		Name = "Invite",
		Position = UDim2.new(1, -4 - INVITE_WIDTH / 2, 0.5, 0),
		Size = UDim2.fromOffset(INVITE_WIDTH, INVITE_HEIGHT),
		Parent = frame,
	}, function()
		invite(row.UserId)
	end)
	row = { Frame = frame, Name = name, Friend = friend, Invite = action, UserId = 0 }
	return row
end

function PartyWindow.new(parent: Instance, actions: Actions): PartyWindow
	local function heightOf(others: number): number
		local lines = math.max(math.ceil(others / COLUMNS), LEAST_ROWS)
		return ROWS_TOP + lines * (ROW_HEIGHT + ROW_GAP)
	end
	local window = WindowView.new(parent, "Party", WIDTH, heightOf(0))
	local content = window.Content

	local slots: { Slot } = {}
	for index = 1, SLOTS do
		slots[index] = newSlot(content, index)
	end
	local call = Action.new({
		Name = "Call",
		Position = UDim2.fromOffset(INNER - CALL_WIDTH / 2, BUTTONS_TOP + BUTTON_HEIGHT / 2),
		Size = UDim2.fromOffset(CALL_WIDTH, BUTTON_HEIGHT),
		Parent = content,
	}, actions.Call)
	call.Show("Accent", say("CallFriends"))
	local leave = Action.new({
		Name = "Leave",
		SelectionOrder = 1, -- what somebody comes here for is the others
		Position = UDim2.fromOffset(INNER - CALL_WIDTH - 10 - LEAVE_WIDTH / 2, BUTTONS_TOP + BUTTON_HEIGHT / 2),
		Size = UDim2.fromOffset(LEAVE_WIDTH, BUTTON_HEIGHT),
		Parent = content,
	}, actions.Leave)
	leave.Show("Quiet", say("LeaveGroup"))
	local about = Ui.text({
		Name = "About",
		Position = UDim2.fromOffset(2, BUTTONS_TOP),
		TextSize = 13,
		TextColor3 = COLORS.MutedText,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Parent = content,
	})
	Ui.text({
		Name = "OthersTitle",
		Position = UDim2.fromOffset(2, LIST_TOP),
		Size = UDim2.fromOffset(INNER, 22),
		Font = FONTS.Strong,
		TextSize = 14,
		TextColor3 = COLORS.MutedText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = say("InThisServer"),
		Parent = content,
	})
	local nobody = Ui.text({
		Name = "Nobody",
		Position = UDim2.fromOffset(2, ROWS_TOP),
		Size = UDim2.fromOffset(INNER, 40),
		TextSize = 15,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = say("NobodyHere"),
		Parent = content,
	})
	local rows: { Row } = {} -- created as they are needed
	local height = 0

	return {
		Window = window,
		Show = function(state: State)
			for index, slot in slots do
				showMember(slot, state.Members[index])
			end
			local hasGroup = #state.Members > 0
			leave.Button.Visible = hasGroup
			local taken = CALL_WIDTH + 16 + (if hasGroup then LEAVE_WIDTH + 10 else 0)
			about.Size = UDim2.fromOffset(INNER - taken, BUTTON_HEIGHT)
			about.Text = say(if hasGroup then "GroupRule" else "GroupText")

			nobody.Visible = #state.Others == 0
			for index = #rows + 1, #state.Others do
				rows[index] = newRow(content, index, actions.Invite)
			end
			for index, row in rows do
				local other = state.Others[index]
				row.Frame.Visible = other ~= nil
				if other then
					row.UserId = other.UserId
					row.Name.Text = other.Name
					row.Friend.Visible = other.IsFriend
					row.Name.Position = UDim2.fromOffset(14, if other.IsFriend then 6 else 0)
					row.Name.Size = UDim2.new(1, -INVITE_WIDTH - 30, 0, if other.IsFriend then 19 else ROW_HEIGHT)
					if other.IsInvited then
						row.Invite.Show("Off", say("Invited"))
					else
						row.Invite.Show("Quiet", say("Invite"))
					end
				end
			end
			local wanted = heightOf(#state.Others)
			if wanted ~= height then
				height = wanted
				window.SetHeight(height)
			end
		end,
	}
end

return PartyWindow
