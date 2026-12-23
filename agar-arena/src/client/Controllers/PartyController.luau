--!strict
--[[
	PartyController
	The group of this player: who is in it, who invites them to another one and whom they
	have invited (see PartyService). PartyViewController shows it.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SocialService = game:GetService("SocialService")
local StarterGui = game:GetService("StarterGui")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Choices = require(Shared.Progress.Choices)
local Signal = require(Shared.Util.Signal)
local Remotes = Shared.Remotes

local onWorldEvent = require(script.Parent.Parent.Netcode.onWorldEvent)
local say = require(script.Parent.Parent.View.say)
local WorldController = require(script.Parent.WorldController)

local INVITE_SECONDS = Config.Party.InviteSeconds

-- See PartyService.
export type Member = {
	UserId: number,
	Name: string,
	Arena: number,
	Playing: boolean,
	Outfit: Choices.Outfit,
}

export type Invitation = {
	UserId: number,
	Name: string,
	Rest: number, -- seconds to answer it
}

local localPlayer = Players.LocalPlayer :: Player
local friends: { [number]: boolean } = {} -- by user
local sent: { [number]: number } = {} -- by user: until when their answer can arrive
local invitations: { Invitation } = {} -- in the order in which they arrived
local isAsking = false -- whether Roblox lets this player send invitations

local PartyController = {
	Priority = 26,
	Members = {} :: { Member }, -- with this player among them; empty without a group
	Expected = false, -- they have come after somebody: there will probably be a group soon
	Changed = Signal.new(), -- the group, the friends or the invitations
	Invited = Signal.new(), -- somebody has invited this player
	Told = Signal.new(), -- (message, isGood) something has happened in the group
}

-- The invitation that has been waiting for the longest time.
function PartyController.Invitation(_self: any): Invitation?
	return invitations[1]
end

function PartyController.IsFriend(_self: any, userId: number): boolean
	return friends[userId] == true
end

-- True while somebody has an invitation of this player and has not answered it.
function PartyController.IsInvited(_self: any, userId: number): boolean
	return (sent[userId] or 0) > os.clock()
end

function PartyController.IsMember(self: any, userId: number): boolean
	for _, member in self.Members do
		if member.UserId == userId then
			return true
		end
	end
	return false
end

function PartyController.Invite(self: any, userId: number)
	if not self:IsInvited(userId) then
		sent[userId] = os.clock() + INVITE_SECONDS
		Remotes.Party:FireServer("Invite", userId)
		self.Changed:Fire()
	end
end

-- Answers the invitation that is waiting.
function PartyController.Answer(self: any, accepts: boolean)
	local invitation = table.remove(invitations, 1)
	if invitation then
		Remotes.Party:FireServer(if accepts then "Accept" else "Decline", invitation.UserId)
		self.Changed:Fire()
	end
end

function PartyController.Leave(_self: any)
	Remotes.Party:FireServer("Leave")
end

-- Opens the window of Roblox to call friends who are not in this server. Whoever comes with
-- that invitation gets into the group.
function PartyController.Call(self: any)
	if isAsking then
		return
	end
	isAsking = true
	local ok, canInvite = pcall(function()
		return SocialService:CanSendGameInviteAsync(localPlayer)
	end)
	if ok and canInvite then
		ok = pcall(function()
			SocialService:PromptGameInvite(localPlayer)
		end)
	end
	isAsking = false
	if not (ok and canInvite) then
		self.Told:Fire(say("CannotCall"), false)
	end
end

-- Whether this player has blocked somebody in Roblox. Only their client can know it.
local function isBlocked(userId: number): boolean
	local ok, blocked = pcall(function()
		return StarterGui:GetCore("GetBlockedUserIds")
	end)
	return ok and type(blocked) == "table" and table.find(blocked, userId) ~= nil
end

local function onInvitation(news: { UserId: number, Name: string })
	if isBlocked(news.UserId) then
		Remotes.Party:FireServer("Decline", news.UserId)
		return
	end
	table.insert(invitations, { UserId = news.UserId, Name = news.Name, Rest = INVITE_SECONDS })
	PartyController.Changed:Fire()
	PartyController.Invited:Fire()
end

local function onParty(news: { Members: { Member }, Arena: number? })
	local before = PartyController.Members
	local missing: { [number]: string } = {}
	for _, member in before do
		missing[member.UserId] = member.Name
	end
	local arrived: { string } = {}
	for _, member in news.Members do
		if missing[member.UserId] == nil and member.UserId ~= localPlayer.UserId then
			table.insert(arrived, member.Name)
		end
		missing[member.UserId] = nil
		sent[member.UserId] = nil
	end
	PartyController.Members = news.Members
	if news.Arena then
		table.clear(invitations)
		-- To play together they have to be in the same place.
		if not WorldController.Playing and not WorldController.Waiting then
			WorldController:RequestArena(news.Arena)
		end
	end
	PartyController.Changed:Fire()

	if #news.Members == 0 then
		PartyController.Told:Fire(say("GroupOver"), true)
	elseif #before == 0 then
		PartyController.Told:Fire(say("GroupWith", { names = table.concat(arrived, ", ") }), true)
	else
		for _, name in arrived do
			PartyController.Told:Fire(say("GroupJoined", { name = name }), true)
		end
		for _, name in missing do
			PartyController.Told:Fire(say("GroupLeft", { name = name }), true)
		end
	end
end

function PartyController.Init(_self: any)
	onWorldEvent("Party", onParty)
	onWorldEvent("Expected", function()
		PartyController.Expected = true
	end)
	onWorldEvent("Invitation", onInvitation)
	onWorldEvent("PartyAnswer", function(news: { UserId: number, Name: string, Answer: string })
		sent[news.UserId] = nil
		PartyController.Changed:Fire()
		PartyController.Told:Fire(say("Invite" .. news.Answer, { name = news.Name }), false)
	end)
	onWorldEvent("Friend", function(userId: number)
		friends[userId] = true
		PartyController.Changed:Fire()
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		friends[player.UserId], sent[player.UserId] = nil, nil
	end)
end

function PartyController.Update(self: any, dt: number)
	local first = invitations[1]
	for index = #invitations, 1, -1 do
		local invitation = invitations[index]
		invitation.Rest -= dt
		if invitation.Rest <= 0 or Players:GetPlayerByUserId(invitation.UserId) == nil then
			table.remove(invitations, index)
		end
	end
	if invitations[1] ~= first then
		self.Changed:Fire()
	end
end

return PartyController
