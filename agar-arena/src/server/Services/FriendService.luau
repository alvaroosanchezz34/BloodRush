--!strict
--[[
	FriendService
	Which players of the server are friends, and with how many people of theirs each one is
	playing: their friends and the members of their group (see PartyService). Playing
	together gives more experience (Config.Economy.Bonus).

	WorldEvent "Friend", userId   to a player, for each friend who is in the server
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Log = require(Shared.Util.Log)
local Signal = require(Shared.Util.Signal)

local PlayerService = require(script.Parent.PlayerService)
local ProgressService = require(script.Parent.ProgressService)

type Session = PlayerService.Session

local log = Log.new("FriendService")
local friends: { [Session]: { [Session]: boolean } } = {}

local FriendService = {
	Priority = 47,
	Met = Signal.new(), -- (session, other) two friends are in the server
}

function FriendService.Are(_self: any, session: Session, other: Session): boolean
	local known = friends[session]
	return known ~= nil and known[other] == true
end

-- Counts again the people with whom a player is playing.
function FriendService.Count(self: any, session: Session)
	local profile, party = ProgressService:Of(session), session.Contender.Party
	if profile == nil then
		return -- it is counted as soon as the profile arrives
	end
	local count = 0
	for _, other in PlayerService.Sessions do
		if other ~= session and (self:Are(session, other) or (party > 0 and other.Contender.Party == party)) then
			count += 1
		end
	end
	if profile.Friends ~= count then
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
		PlayerService:Tell(session, "Friend", userId)
		PlayerService:Tell(other, "Friend", session.Player.UserId)
		FriendService:Count(session)
		FriendService:Count(other)
		FriendService.Met:Fire(session, other)
	end
end

function FriendService.Init(self: any)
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
				self:Count(other)
			end
		end
	end)
	ProgressService.Settled:Connect(function(session: Session)
		self:Count(session)
	end)
end

return FriendService
