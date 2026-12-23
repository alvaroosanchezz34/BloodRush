--!strict
--[[
	PartyViewController
	Shows the group of the player (see PartyController): its window, the invitations, which
	appear over anything, and what happens in it.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)

local InvitationView = require(script.Parent.Parent.View.InvitationView)
local PartyWindow = require(script.Parent.Parent.View.PartyWindow)
local InputController = require(script.Parent.InputController)
local MenuController = require(script.Parent.MenuController)
local NewsController = require(script.Parent.NewsController)
local PartyController = require(script.Parent.PartyController)
local RewardController = require(script.Parent.RewardController)
local ScreenController = require(script.Parent.ScreenController)
local WorldController = require(script.Parent.WorldController)

local COLORS = Config.Theme.Ui
local INVITE_SECONDS = Config.Party.InviteSeconds
local GAP = 6 -- between an invitation and the news
-- Where an invitation goes outside of the arena: under the upper bar of the menu, which is
-- lower on tall screens, or over the title of a window or of the summary.
local SHORT_SCREEN = 560
local MENU_TOP = { Short = 47, Tall = 62 }
local WINDOW_TOP = 4

local localPlayer = Players.LocalPlayer :: Player
local view: InvitationView.InvitationView

local PartyViewController = {
	Priority = 56,
	Asked = false, -- an invitation is on screen
}

-- The others in this server: friends first, and then by name.
local function others(): { PartyWindow.Other }
	local list: { PartyWindow.Other } = {}
	for _, player in Players:GetPlayers() do
		local userId = player.UserId
		if player ~= localPlayer and not PartyController:IsMember(userId) then
			table.insert(list, {
				UserId = userId,
				Name = player.DisplayName,
				IsFriend = PartyController:IsFriend(userId),
				IsInvited = PartyController:IsInvited(userId),
			})
		end
	end
	table.sort(list, function(a: PartyWindow.Other, b: PartyWindow.Other)
		if a.IsFriend ~= b.IsFriend then
			return a.IsFriend
		end
		return if a.Name ~= b.Name then a.Name < b.Name else a.UserId < b.UserId
	end)
	return list
end

local function buildWindow(): MenuController.Page
	local party = PartyWindow.new(ScreenController.Canvas, {
		Invite = function(userId: number)
			PartyController:Invite(userId)
		end,
		Call = function()
			PartyController:Call()
		end,
		Leave = function()
			PartyController:Leave()
		end,
	})
	return {
		Window = party.Window,
		Show = function()
			party.Show({ Members = PartyController.Members, Others = others() })
		end,
	}
end

local function place()
	local screen = ScreenController.Size
	if WorldController.Playing then
		local center, top, width = NewsController:Area()
		view.Place(center, top, width)
	elseif MenuController:IsAtStart() then
		view.Place(screen.X / 2, if screen.Y < SHORT_SCREEN then MENU_TOP.Short else MENU_TOP.Tall, screen.X)
	else
		view.Place(screen.X / 2, WINDOW_TOP, screen.X)
	end
end

local function refresh()
	local invitation = PartyController:Invitation()
	-- What has just been received comes first; the invitation waits behind.
	local isShown = invitation ~= nil and not RewardController.Showing
	PartyViewController.Asked = isShown
	if invitation and isShown then
		place()
		view.Show(invitation.Name)
	else
		view.Hide()
	end
	NewsController:Reserve(if isShown then InvitationView.HEIGHT + GAP else 0)
end

function PartyViewController.Init(_self: any)
	MenuController:Add("Party", buildWindow)
	view = InvitationView.new(ScreenController.Canvas, function(accepts: boolean)
		PartyController:Answer(accepts)
	end)
	PartyController.Changed:Connect(refresh)
	PartyController.Told:Connect(function(message: string, isGood: boolean)
		local color = if isGood then COLORS.Positive else COLORS.MutedText
		if WorldController.Playing then
			NewsController:Say(message, color)
		else
			RewardController:Say(message, color)
		end
	end)
	local function onKey(key: EnumItem)
		if PartyViewController.Asked and table.find(Config.Input.Accept, key) then
			PartyController:Answer(true)
		end
	end
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if input.UserInputType == Enum.UserInputType.Keyboard and not processed then
			onKey(input.KeyCode)
		end
	end)
	InputController.ButtonPressed:Connect(onKey)
end

-- The answer is no. Returns whether there was something to answer.
function PartyViewController.Decline(self: any): boolean
	if self.Asked then
		PartyController:Answer(false)
		return true
	end
	return false
end

function PartyViewController.Update(self: any, _dt: number)
	local invitation = PartyController:Invitation()
	if invitation == nil then
		return
	elseif self.Asked == RewardController.Showing then
		refresh()
	end
	if self.Asked then
		-- The arena, the menu and the size of the screen change under it.
		place()
		view.SetRest(invitation.Rest / INVITE_SECONDS)
	end
end

return PartyViewController
