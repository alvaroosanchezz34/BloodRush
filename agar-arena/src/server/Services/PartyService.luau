--!strict
--[[
	PartyService
	Groups of players who want to play together: they go to the same team (RosterService),
	see where the others are (ContestService), watch each other while they have no cells
	(SimulationService) and give each other more experience, like friends (FriendService).

	A group has no leader: anybody in it can invite, everybody can leave, and it ends when
	only one is left. There are three ways of getting into one: to accept an invitation, to
	be with somebody in the same party of Roblox, or to arrive after a friend who is already
	here, because they sent an invitation of Roblox or because of the button to join them.

	Party (client -> server): action, userId   see ACTIONS
	WorldEvent messages:
	  "Party", { Members, Arena? }     to its members when something changes. Without members,
	                                   there is no group any more. Arena is where the others
	                                   are, for whoever has just got in
	  "Expected"                       to whoever has come after a player who is here: they will
	                                   probably be in a group in a moment
	  "Invitation", { UserId, Name }   to whoever has to answer
	  "PartyAnswer", { UserId, Name, Answer }   how an invitation has ended without joining:
	                                   "No", "Full" or "Gone"
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Choices = require(Shared.Progress.Choices)
local RateLimiter = require(Shared.Util.RateLimiter)
local Signal = require(Shared.Util.Signal)
local Remotes = Shared.Remotes

local FriendService = require(script.Parent.FriendService)
local PlayerService = require(script.Parent.PlayerService)
local ProgressService = require(script.Parent.ProgressService)
local RosterService = require(script.Parent.RosterService)
local RoundService = require(script.Parent.RoundService)

type Session = PlayerService.Session

-- What the clients know about somebody in their group.
export type Member = {
	UserId: number,
	Name: string,
	Arena: number,
	Playing: boolean,
	Outfit: Choices.Outfit,
}

type Party = {
	Id: number,
	Members: { Session }, -- in the order in which they arrived
	Told: string, -- what the clients know, to find out when it changes
}

local PARTY = Config.Party
local LIMIT = Config.Net.RateLimits.Party
local CHECK_SECONDS = 1
-- Whoever answers in the last moment has to be on time, whatever their connection.
local GRACE_SECONDS = 2
local NOBODY, FRIENDS = 0, 1 -- of the setting Invites

local limiter = RateLimiter.new(LIMIT.Rate, LIMIT.Burst)
local parties: { [number]: Party } = {}
local lastParty = 0
-- [who has to answer][who asks]: until when
local invitations: { [Session]: { [Session]: number } } = {}
-- [who said no][who asked]: until when they cannot be asked again
local quiet: { [Session]: { [Session]: number } } = {}
-- The party of Roblox of somebody who did not want to be in a group with it.
local avoided: { [Session]: string } = {}

local PartyService = {
	Priority = 48,
	Joined = Signal.new(), -- (session, members) somebody has got into a group that has that many
}

local function partyOf(session: Session): Party?
	return parties[session.Contender.Party]
end

local function find(userId: unknown): Session?
	for player, session in PlayerService.Sessions do
		if player.UserId == userId and session.Ready then
			return session
		end
	end
	return nil
end

local function describe(party: Party): ({ Member }, string)
	local members: { Member }, marks: { string } = {}, {}
	for index, session in party.Members do
		local contender = session.Contender
		local isPlaying, outfit = session.Inputs ~= nil, contender.Outfit
		members[index] = {
			UserId = contender.UserId,
			Name = contender.Name,
			Arena = contender.Arena,
			Playing = isPlaying,
			Outfit = outfit,
		}
		local looks = `{outfit.Skin} {outfit.Paint} {outfit.Hat}`
		marks[index] = `{contender.UserId} {contender.Arena} {isPlaying} {looks}`
	end
	return members, table.concat(marks, ",")
end

-- Tells the members how the group is, if they do not know it yet.
local function tell(party: Party, newcomer: Session?, arena: number?)
	local members, told = describe(party)
	if told == party.Told then
		return
	end
	party.Told = told
	for _, session in party.Members do
		local where = if session == newcomer then arena else nil
		PlayerService:Tell(session, "Party", { Members = members, Arena = where })
	end
end

local function takeOut(session: Session)
	RosterService:SetParty(session.Contender, 0)
	PlayerService:Tell(session, "Party", { Members = {} })
	FriendService:Count(session)
end

local function leave(session: Session)
	local party = partyOf(session)
	if party == nil then
		return
	end
	table.remove(party.Members, table.find(party.Members, session))
	takeOut(session)
	if #party.Members == 1 then
		parties[party.Id] = nil
		takeOut(party.Members[1])
		return
	end
	for _, member in party.Members do
		FriendService:Count(member)
	end
	tell(party)
end

-- Puts a player in the group of another one. Returns false when it is full.
local function join(session: Session, host: Session): boolean
	local party = partyOf(host)
	if party and party == partyOf(session) then
		return true
	elseif party and #party.Members >= PARTY.MaxMembers then
		return false
	end
	leave(session)
	if party == nil then
		lastParty += 1
		party = { Id = lastParty, Members = { host }, Told = "" }
		parties[lastParty] = party :: Party
		RosterService:SetParty(host.Contender, lastParty)
	end
	local joined = party :: Party
	table.insert(joined.Members, session)
	RosterService:SetParty(session.Contender, joined.Id)
	invitations[session] = nil
	-- They are in the same team from now on, if it does not decide a round that somebody has
	-- already played in; otherwise, from the next one.
	for _, member in joined.Members do
		if RoundService:CanChangeTeam(member) then
			RosterService:Gather(member.Contender)
		end
		FriendService:Count(member)
	end
	tell(joined, session, host.Contender.Arena)
	PartyService.Joined:Fire(session, #joined.Members)
	return true
end

-- Whether a player wants to be invited by another one.
local function allows(session: Session, other: Session): boolean
	local profile = ProgressService:Of(session)
	if profile == nil then
		return false
	end
	local choice = profile:View().Settings.Invites
	return choice > FRIENDS or (choice > NOBODY and FriendService:Are(session, other))
end

local function answer(session: Session, other: Session?, userId: number, result: string)
	local name = if other then other.Contender.Name else ""
	PlayerService:Tell(session, "PartyAnswer", { UserId = userId, Name = name, Answer = result })
end

-- The invitation of `host` ends in a no. It is told in the same way whatever the reason is:
-- nobody has to know that they are not wanted.
local function refuse(session: Session, host: Session)
	local pending = invitations[session]
	if pending then
		pending[host] = nil
	end
	quiet[session] = quiet[session] or {}
	quiet[session][host] = os.clock() + PARTY.QuietSeconds
	answer(host, session, session.Player.UserId, "No")
end

local function isPending(session: Session, host: Session): boolean
	local pending = invitations[session]
	return pending ~= nil and pending[host] ~= nil
end

local ACTIONS: { [string]: (session: Session, other: Session?, userId: number) -> () } = {
	Invite = function(session, other, userId)
		local party = partyOf(session)
		if other == nil then
			answer(session, nil, userId, "Gone")
			return
		elseif other == session or (party and party == partyOf(other)) or isPending(other, session) then
			return
		elseif isPending(session, other) then
			-- Each one has invited the other: nobody has to answer.
			if not join(session, other) then
				answer(session, other, userId, "Full")
			end
			return
		elseif party and #party.Members >= PARTY.MaxMembers then
			answer(session, other, userId, "Full")
			return
		end
		local silence = quiet[other]
		local isQuiet = silence ~= nil and (silence[session] or 0) > os.clock()
		if isQuiet or not allows(other, session) then
			answer(session, other, userId, "No")
			return
		end
		invitations[other] = invitations[other] or {}
		invitations[other][session] = os.clock() + PARTY.InviteSeconds + GRACE_SECONDS
		local contender = session.Contender
		PlayerService:Tell(other, "Invitation", { UserId = contender.UserId, Name = contender.Name })
	end,
	Accept = function(session, other, userId)
		if other == nil or not isPending(session, other) then
			answer(session, other, userId, "Gone")
			return
		end
		invitations[session][other] = nil
		if not join(session, other) then
			answer(session, other, userId, "Full")
		end
	end,
	Decline = function(session, other)
		if other and isPending(session, other) then
			refuse(session, other)
		end
	end,
	Leave = function(session)
		avoided[session] = session.Player.PartyId
		leave(session)
	end,
}

-- Puts a player with the others of their party of Roblox. Nobody is taken out of a group.
local function followParty(session: Session)
	local id = session.Player.PartyId
	if id == "" or avoided[session] == id then
		return
	end
	for player, other in PlayerService.Sessions do
		if other ~= session and other.Ready and player.PartyId == id and avoided[other] ~= id then
			if partyOf(session) == nil then
				join(session, other)
			elseif partyOf(other) == nil then
				join(other, session)
			end
		end
	end
end

-- Whether somebody has come to this server because of another player.
local function cameFor(session: Session, host: Session): boolean
	local player, userId = session.Player, host.Player.UserId
	return player.FollowUserId == userId or (player:GetJoinData() :: any).ReferredByPlayerId == userId
end

-- Whether that player is here. It takes a moment to know if they are friends.
local function isExpected(session: Session): boolean
	for _, other in PlayerService.Sessions do
		if other ~= session and other.Ready and cameFor(session, other) then
			return true
		end
	end
	return false
end

local function expire()
	local now = os.clock()
	for session, pending in invitations do
		for host, untilTime in pending do
			if now > untilTime then
				refuse(session, host)
			end
		end
	end
end

function PartyService.Init(_self: any)
	PlayerService.SessionReady:Connect(function(session: Session)
		session.Player:GetPropertyChangedSignal("PartyId"):Connect(function()
			followParty(session)
		end)
		followParty(session)
		if partyOf(session) == nil and isExpected(session) then
			PlayerService:Tell(session, "Expected")
		end
	end)
	FriendService.Met:Connect(function(session: Session, other: Session)
		for guest, host in { [session] = other, [other] = session } :: { [Session]: Session } do
			if partyOf(guest) == nil and cameFor(guest, host) and allows(host, guest) then
				join(guest, host)
			end
		end
	end)
	PlayerService.SessionClosing:Connect(function(session: Session)
		leave(session)
		limiter:Forget(session.Player)
		for _, list in { invitations, quiet } do
			list[session] = nil
			for _, others in list do
				others[session] = nil
			end
		end
		avoided[session] = nil
	end)
	Remotes.Party.OnServerEvent:Connect(function(player: Player, name: unknown, userId: unknown)
		local session = PlayerService.Sessions[player]
		local action = if type(name) == "string" then ACTIONS[name] else nil
		if session and session.Ready and action and limiter:Allow(player) then
			local isNumber = type(userId) == "number" and userId == userId
			action(session, find(userId), if isNumber then userId :: number else 0)
		end
	end)
end

function PartyService.Start(_self: any)
	while true do
		task.wait(CHECK_SECONDS)
		expire()
		for _, party in parties do
			tell(party)
		end
	end
end

return PartyService
