--!strict
--[[
	PlayerService
	One session per connected player: their colour, whether their client is ready to
	receive data and, while they are playing, their cell and pending inputs.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Log = require(Shared.Util.Log)
local Signal = require(Shared.Util.Signal)

local ArenaWorld = require(script.Parent.Parent.World.ArenaWorld)
local InputBuffer = require(script.Parent.Parent.World.InputBuffer)

export type Session = {
	Player: Player,
	ColorIndex: number,
	Ready: boolean,
	Cell: ArenaWorld.Cell?,
	Inputs: InputBuffer.InputBuffer?,
}

local log = Log.new("PlayerService")

local sessions: { [Player]: Session } = {}

local PlayerService = {
	Priority = 10,
	Sessions = sessions,
	SessionReady = Signal.new(), -- (session) the client can receive events
	SessionClosing = Signal.new(), -- (session) the player is leaving
}

-- The palette colour used by the fewest players in this server.
local function pickColor(): number
	local uses = table.create(#Config.Theme.Cells, 0)
	for _, session in sessions do
		uses[session.ColorIndex] += 1
	end
	local best = 1
	for index, count in uses do
		if count < uses[best] then
			best = index
		end
	end
	return best
end

local function open(player: Player)
	-- An event handled late can belong to somebody who has already left.
	if sessions[player] == nil and player.Parent == Players then
		sessions[player] = {
			Player = player,
			ColorIndex = pickColor(),
			Ready = false,
			Cell = nil,
			Inputs = nil,
		}
	end
end

local function close(player: Player)
	local session = sessions[player]
	if session then
		sessions[player] = nil
		PlayerService.SessionClosing:Fire(session)
	end
end

-- Sends a WorldEvent to every client that is ready for it.
function PlayerService.Announce(_self: any, kind: string, payload: any)
	for player, session in sessions do
		if session.Ready then
			Shared.Remotes.WorldEvent:FireClient(player, kind, payload)
		end
	end
end

function PlayerService.Init(_self: any)
	Players.PlayerAdded:Connect(open)
	Players.PlayerRemoving:Connect(close)
	for _, player in Players:GetPlayers() do
		open(player)
	end

	Shared.Remotes.ClientReady.OnServerEvent:Connect(function(player: Player)
		open(player) -- in case this event is handled before PlayerAdded
		local session = sessions[player]
		if session and not session.Ready then
			session.Ready = true
			log:info(`{player.Name} is ready`)
			PlayerService.SessionReady:Fire(session)
		end
	end)
end

return PlayerService
