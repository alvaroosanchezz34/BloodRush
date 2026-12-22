--!strict
--[[
	PlayerService
	One session per connected player: who they are in the arena, whether their client is
	ready to receive data and, while they are playing, their pending inputs. It also keeps
	every client informed of who there is.

	WorldEvent (server -> client) is a single reliable remote, so its messages always
	arrive in order. The ones sent from here:
	  "Roster", { Contender }   everybody, when the client becomes ready
	  "Contender", Contender    somebody has arrived or looks different
	  "Gone", owner             somebody has left the server
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Log = require(Shared.Util.Log)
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
}

local log = Log.new("PlayerService")

local sessions: { [Player]: Session } = {}

local PlayerService = {
	Priority = 10,
	Sessions = sessions,
	SessionOpened = Signal.new(), -- (session) the player has arrived
	SessionReady = Signal.new(), -- (session) the client can receive events
	SessionClosing = Signal.new(), -- (session) the player is leaving
}

local function open(player: Player)
	-- An event handled late can belong to somebody who has already left.
	if sessions[player] == nil and player.Parent == Players then
		local session: Session = {
			Player = player,
			-- The display name is already moderated by Roblox.
			Contender = RosterService:Add(player.DisplayName, player.UserId, 1),
			Ready = false,
			Inputs = nil,
			Watching = 0,
		}
		sessions[player] = session
		PlayerService.SessionOpened:Fire(session)
	end
end

local function close(player: Player)
	local session = sessions[player]
	if session then
		sessions[player] = nil
		PlayerService.SessionClosing:Fire(session)
		RosterService:Remove(session.Contender)
	end
end

function PlayerService.Count(_self: any): number
	local count = 0
	for _ in sessions do
		count += 1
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

-- Sends a WorldEvent to every client that is ready for it.
function PlayerService.Announce(self: any, kind: string, payload: any)
	for _, session in sessions do
		self:Tell(session, kind, payload)
	end
end

function PlayerService.Init(self: any)
	RosterService.Changed:Connect(function(contender: RosterService.Contender)
		self:Announce("Contender", contender)
	end)
	RosterService.Removed:Connect(function(contender: RosterService.Contender)
		self:Announce("Gone", contender.Owner)
	end)

	Remotes.ClientReady.OnServerEvent:Connect(function(player: Player)
		open(player) -- in case this event is handled before PlayerAdded
		local session = sessions[player]
		if session and not session.Ready then
			session.Ready = true
			log:info(`{player.Name} is ready`)
			local everybody = {}
			for _, contender in RosterService.Contenders do
				table.insert(everybody, contender)
			end
			self:Tell(session, "Roster", everybody)
			PlayerService.SessionReady:Fire(session)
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
