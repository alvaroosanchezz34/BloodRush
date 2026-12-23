--!strict
--[[
	InvitationView
	Somebody asks this player to join their group: who it is, two buttons to answer and how
	much time is left. It is small, because it can appear in the middle of a chase. The
	mouse and the sticks are busy then: there are keys to answer.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Action = require(script.Parent.Action)
local KeyView = require(script.Parent.KeyView)
local Ui = require(script.Parent.Ui)
local say = require(script.Parent.say)

local COLORS = Config.Theme.Ui
local HEIGHT, MOST_WIDTH = 44, 420
local ACCEPT_WIDTH, DECLINE_WIDTH, BUTTON_HEIGHT = 84, 44, 33
local KEY_SIZE = 24
local GAP, LEFT = 7, 16

export type InvitationView = {
	Frame: Frame,
	Accept: TextButton,
	Decline: TextButton,
	Show: (name: string) -> (),
	Hide: () -> (),
	SetRest: (fraction: number) -> (),
	Place: (center: number, top: number, width: number) -> (), -- with at most that width
}

local InvitationView = {
	HEIGHT = HEIGHT,
}

function InvitationView.new(parent: Instance, answer: (accepts: boolean) -> ()): InvitationView
	local scale = Instance.new("UIScale")
	local name = Ui.text({
		Name = "From",
		Position = UDim2.fromOffset(LEFT, 4),
		Font = Config.Theme.Fonts.Strong,
		TextSize = 15,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextTruncate = Enum.TextTruncate.AtEnd,
		AutoLocalize = false,
		Text = "",
	})
	local text = Ui.text({
		Name = "Text",
		Position = UDim2.fromOffset(LEFT, 21),
		TextSize = 12,
		TextColor3 = COLORS.MutedText,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = say("InvitesYou"),
	})
	local bar, fill = Ui.bar({
		Name = "Rest",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -2),
		Size = UDim2.new(1, -40, 0, 2),
	})
	local frame = Ui.panel({
		Name = "Invitation",
		AnchorPoint = Vector2.new(0.5, 0),
		BackgroundTransparency = 0,
		Visible = false,
		Active = true,
		ZIndex = 85,
		Parent = parent,
	}, { Ui.corner(16), Ui.outline(0.1, COLORS.Positive), scale, name, text, bar })
	local decline = Action.new({
		Name = "Decline",
		Size = UDim2.fromOffset(DECLINE_WIDTH, BUTTON_HEIGHT),
		Parent = frame,
	}, function()
		answer(false)
	end)
	local accept = Action.new({
		Name = "Accept",
		Size = UDim2.fromOffset(ACCEPT_WIDTH, BUTTON_HEIGHT),
		Parent = frame,
	}, function()
		answer(true)
	end)
	decline.Show("Quiet", say("Decline"))
	accept.Show("Accent", say("Accept"))
	local place = { AnchorPoint = Vector2.new(0.5, 0.5), Parent = frame }
	local acceptKey = KeyView.new(Config.Input.Accept, KEY_SIZE, place)
	local declineKey = KeyView.new(Config.Input.Decline, KEY_SIZE, place)
	-- Puts a button, after its key, at that distance from the right side. Returns where the
	-- next one goes.
	local function put(button: TextButton, key: KeyView.KeyView, right: number, width: number): number
		button.Position = UDim2.new(1, -right - width / 2, 0.5, -1)
		if key.Width == 0 then
			return right + width + GAP
		end
		key.Frame.Position = UDim2.new(1, -right - width - 4 - key.Width / 2, 0.5, -1)
		return right + width + 4 + key.Width + GAP
	end
	local function arrange()
		local right = put(decline.Button, declineKey, GAP, DECLINE_WIDTH)
		right = put(accept.Button, acceptKey, right, ACCEPT_WIDTH)
		name.Size = UDim2.new(1, -LEFT - right, 0, 18)
		text.Size = UDim2.new(1, -LEFT - right, 0, 16)
	end
	KeyView.Changed:Connect(arrange)
	arrange()
	return {
		Frame = frame,
		Accept = accept.Button,
		Decline = decline.Button,
		Show = function(from: string)
			name.Text = from
			if not frame.Visible then
				frame.Visible = true
				Ui.pop(scale)
			end
		end,
		Hide = function()
			frame.Visible = false
		end,
		SetRest = function(fraction: number)
			fill(fraction)
		end,
		Place = function(center: number, top: number, width: number)
			frame.Position = UDim2.fromOffset(center, top)
			frame.Size = UDim2.fromOffset(math.min(width, MOST_WIDTH), HEIGHT)
		end,
	}
end

return InvitationView
