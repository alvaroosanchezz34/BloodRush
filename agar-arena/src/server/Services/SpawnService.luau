--!strict
--[[
	SpawnService
	Puts players in the arena and takes them out, and tells every client which cells exist
	and who owns them.

	WorldEvent (server -> client) is a single reliable remote, so its messages always
	arrive in order:
	  "State", { CellInfo }   every cell at the moment the client became ready
	  "Added", CellInfo
	  "Removed", id
	Where the cells are is not part of these messages; snapshots carry it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local CellMath = require(Shared.Simulation.CellMath)
local Log = require(Shared.Util.Log)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = Shared.Remotes

local InputBuffer = require(script.Parent.Parent.World.InputBuffer)
local SpawnPlanner = require(script.Parent.Parent.World.SpawnPlanner)
local PlayerService = require(script.Parent.PlayerService)
local SimulationService = require(script.Parent.SimulationService)

type Session = PlayerService.Session

export type CellInfo = {
	Id: number,
	UserId: number,
	Name: string,
	ColorIndex: number,
}

local LIMIT = Config.Net.RateLimits.RequestSpawn

local log = Log.new("SpawnService")
local world = SimulationService.World
local requestLimiter = RateLimiter.new(LIMIT.Rate, LIMIT.Burst)
local generator = Random.new()

local SpawnService = {
	Priority = 30,
}

local function random(): number
	return generator:NextNumber()
end

local function describe(session: Session, id: number): CellInfo
	return {
		Id = id,
		UserId = session.Player.UserId,
		Name = session.Player.DisplayName, -- already moderated by Roblox
		ColorIndex = session.ColorIndex,
	}
end

local function announce(kind: string, payload: any)
	for player, session in PlayerService.Sessions do
		if session.Ready then
			Remotes.WorldEvent:FireClient(player, kind, payload)
		end
	end
end

local function sendState(session: Session)
	local infos: { CellInfo } = {}
	for _, other in PlayerService.Sessions do
		if other.Cell then
			table.insert(infos, describe(other, other.Cell.Id))
		end
	end
	Remotes.WorldEvent:FireClient(session.Player, "State", infos)
end

-- Gives the player a new cell in a safe place. Does nothing if they already have one.
function SpawnService.Spawn(_self: any, session: Session)
	if session.Cell or not session.Ready then
		return
	end
	local mass = Config.Cell.StartMass
	local x, z = SpawnPlanner.find(world.Cells :: { any }, CellMath.radius(mass), random)
	local cell = world:AddCell(session.Player.UserId, x, z, mass)
	session.Cell = cell
	session.Inputs = InputBuffer.new(world.Tick)
	announce("Added", describe(session, cell.Id))
	log:info(string.format("%s spawned at (%.0f, %.0f)", session.Player.Name, x, z))
end

-- Removes the player's cell from the arena, if there is one.
function SpawnService.Despawn(_self: any, session: Session)
	local cell = session.Cell
	if cell then
		world:RemoveCell(cell)
		session.Cell = nil
		session.Inputs = nil
		announce("Removed", cell.Id)
	end
end

function SpawnService.Init(self: any)
	PlayerService.SessionReady:Connect(sendState)
	PlayerService.SessionClosing:Connect(function(session: Session)
		requestLimiter:Forget(session.Player)
		self:Despawn(session)
	end)
	Remotes.RequestSpawn.OnServerEvent:Connect(function(player: Player)
		local session = PlayerService.Sessions[player]
		if session and requestLimiter:Allow(player) then
			self:Spawn(session)
		end
	end)
end

return SpawnService
