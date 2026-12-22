--!strict
--[[
	FriendService
	How many friends of each player are in the same server: playing together gives more
	experience (Config.Economy.Bonus).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage.Shared.Util.Log)

local PlayerService = require(script.Parent.PlayerService)
local ProgressService = require(script.Parent.ProgressService)

type Session = PlayerService.Session

local log = Log.new("FriendService")
local friends: { [Session]: { [Session]: boolean } } = {}

local FriendService = {
	Priority = 47,
}

local function apply(session: Session)
	local count = 0
	for _ in friends[session] do
		count += 1
	end
	local profile = ProgressService:Of(session)
	if profile and profile.Friends ~= count then
		profile:SetFriends(count)
		ProgressService:Refresh(session)
	end
end

local function meet(session: Session, other: Session)
	local userId = other.Player.UserId
	-- The players of a local test in Studio have negative numbers: nobody can be their friend.
	if session.Player.UserId < 1 or userId < 1 then
		return
	end
	local ok, areFriends = pcall(function()
		return session.Player:IsFriendsWithAsync(userId)
	end)
	if not ok then
		log:warn("could not know whether two players are friends:", areFriends)
	elseif areFriends and friends[session] and friends[other] then
		friends[session][other], friends[other][session] = true, true
		apply(session)
		apply(other)
	end
end

function FriendService.Init(_self: any)
	PlayerService.SessionReady:Connect(function(session: Session)
		friends[session] = {}
		for other in friends do
			if other ~= session then
				task.spawn(meet, session, other)
			end
		end
	end)
	PlayerService.SessionClosing:Connect(function(session: Session)
		local known = friends[session]
		friends[session] = nil
		if known then
			for other in known do
				friends[other][session] = nil
				apply(other)
			end
		end
	end)
	-- The profile may arrive after the friends.
	ProgressService.Settled:Connect(function(session: Session)
		if friends[session] then
			apply(session)
		end
	end)
end

return FriendService
