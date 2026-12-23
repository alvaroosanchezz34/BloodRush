--!strict
--[[
	PlayerService
	One session per connected player: who they are in the arena, whether their client is
	ready to receive data and, while they are playing, their pending inputs. Every player is
	always in one of the arenas, and is told about who else is in it.

	WorldEvent (server -> client) is a single reliable remote, so its messages always
	arrive in order. The ones sent from here:
	  "Enter", { Arena, Contenders }   everything starts again in this arena
	  "Contender", Contender           somebody has arrived or looks different
	  "Gone", owner                    somebody has left the arena
	  "Crowds", { players }            how many play in each arena

	ChooseMode (client -> server): arena   the player wants to go to another one
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Log = require(Shared.Util.Log)
local RateLimiter = require(Shared.Util.RateLimiter)
local Signal = require(Shared.Util.Signal)
local Remotes = Shared.Remotes

local InputBuffer = require(script.Parent.Parent.World.InputBuffer)
local RosterService = require(script.Parent.RosterService)

export type Session = {
	Player: Player,
	Contender: RosterService.Contender,
	Ready: boolean,
	Inputs: InputBuffer.InputBuffer?, -- while they have cells in the arena
	Watching: number, -- owner of the cells that they see while they have none
	Waiting: boolean, -- they want to play and it is not possible yet (see SpawnService)
	Involved: boolean, -- they have played in this arena, or want to; the others only watch it
}

local FIRST_ARENA = 1
local LIMIT = Config.Net.RateLimits.ChooseMode

local log = Log.new("PlayerService")
local modeLimiter = RateLimiter.new(LIMIT.Rate, LIMIT.Burst)

local sessions: { [Player]: Session } = {}

local PlayerService = {
	Priority = 10,
	Sessions = sessions,
	SessionOpened = Signal.new(), -- (session) the player has arrived
	SessionReady = Signal.new(), -- (session) the client can receive events
	SessionEntered = Signal.new(), -- (session) they have been told that they are in an arena
	SessionLeaving = Signal.new(), -- (session) they are about to go to another one
	SessionClosing = Signal.new(), -- (session) the player is leaving
}

local function open(player: Player)
	-- An event handled late can belong to somebody who has already left.
	if sessions[player] == nil and player.Parent == Players then
		local session: Session = {
			Player = player,
			-- The display name is already moderated by Roblox.
			Contender = RosterService:Add(player.DisplayName, player.UserId, FIRST_ARENA),
			Ready = false,
			Inputs = nil,
			Watching = 0,
			Waiting = false,
			Involved = false,
		}
		sessions[player] = session
		PlayerService.SessionOpened:Fire(session)
	end
end

local function close(player: Player)
	local session = sessions[player]
	if session then
		sessions[player] = nil
		modeLimiter:Forget(player)
		PlayerService.SessionClosing:Fire(session)
		RosterService:Remove(session.Contender)
		PlayerService:_announceCrowds()
	end
end

-- Whether this server is only for whom its owner wants. Nothing of what happens in it counts
-- for the lists of the best players: there they could help each other as much as they like.
function PlayerService.IsPrivate(_self: any): boolean
	return game.PrivateServerId ~= ""
end

-- Players in the server, or only in one arena.
function PlayerService.Count(_self: any, arena: number?): number
	local count = 0
	for _, session in sessions do
		if arena == nil or session.Contender.Arena == arena then
			count += 1
		end
	end
	return count
end

-- The session of a contender, or nil when it is a wild cell.
function PlayerService.Of(_self: any, owner: number): Session?
	for _, session in sessions do
		if session.Contender.Owner == owner then
			return session
		end
	end
	return nil
end

-- Sends a WorldEvent to one client.
function PlayerService.Tell(_self: any, session: Session, kind: string, payload: any)
	if session.Ready then
		Remotes.WorldEvent:FireClient(session.Player, kind, payload)
	end
end

-- Sends a WorldEvent to every client that is ready for it, in an arena or in all of them.
function PlayerService.Announce(self: any, arena: number?, kind: string, payload: any)
	for _, session in sessions do
		if arena == nil or session.Contender.Arena == arena then
			self:Tell(session, kind, payload)
		end
	end
end

-- Tells everybody how many players there are in each arena, to help them to choose. Whoever
-- has not left the menu yet does not count: nobody can play with them.
function PlayerService._announceCrowds(self: any)
	local crowds = table.create(#Config.Modes, 0)
	for _, session in sessions do
		if session.Involved then
			crowds[session.Contender.Arena] += 1
		end
	end
	self:Announce(nil, "Crowds", crowds)
end

-- The player wants to play in the arena where they are.
function PlayerService.Involve(self: any, session: Session)
	if not session.Involved then
		session.Involved = true
		self:_announceCrowds()
	end
end

function PlayerService._enter(self: any, session: Session)
	local arena = session.Contender.Arena
	self:Tell(session, "Enter", { Arena = arena, Contenders = RosterService:In(arena) })
	PlayerService.SessionEntered:Fire(session)
	self:_announceCrowds()
end

-- Takes a player to another arena.
function PlayerService.Move(self: any, session: Session, arena: number)
	local contender = session.Contender
	local old = contender.Arena
	if arena == old then
		return
	end
	PlayerService.SessionLeaving:Fire(session)
	session.Inputs, session.Watching = nil, 0
	session.Waiting, session.Involved = false, false
	RosterService:Move(contender, arena)
	self:Announce(old, "Gone", contender.Owner)
	self:Announce(arena, "Contender", contender)
	self:_enter(session)
end

function PlayerService.Init(self: any)
	RosterService.Changed:Connect(function(contender: RosterService.Contender)
		self:Announce(contender.Arena, "Contender", contender)
	end)
	RosterService.Removed:Connect(function(contender: RosterService.Contender)
		self:Announce(contender.Arena, "Gone", contender.Owner)
	end)

	Remotes.ClientReady.OnServerEvent:Connect(function(player: Player)
		open(player) -- in case this event is handled before PlayerAdded
		local session = sessions[player]
		if session and not session.Ready then
			session.Ready = true
			log:info(`{player.Name} is ready`)
			self:_enter(session)
			PlayerService.SessionReady:Fire(session)
		end
	end)
	Remotes.ChooseMode.OnServerEvent:Connect(function(player: Player, arena: unknown)
		local session = sessions[player]
		if
			session
			and session.Ready
			and type(arena) == "number"
			and Config.Modes[arena]
			and modeLimiter:Allow(player)
		then
			self:Move(session, arena)
		end
	end)
end

-- Players are received here, when every other service is already listening.
function PlayerService.Start(_self: any)
	Players.PlayerAdded:Connect(open)
	Players.PlayerRemoving:Connect(close)
	for _, player in Players:GetPlayers() do
		open(player)
	end
end

return PlayerService
