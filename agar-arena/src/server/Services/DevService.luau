--!strict
--[[
	DevService
	Shortcuts to test the game in Roblox Studio (keys are listed in DebugController).
	Outside Studio the remote is destroyed, so none of this exists in a live server.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = Shared.Remotes

local PlayerService = require(script.Parent.PlayerService)
local SpawnService = require(script.Parent.SpawnService)

type Session = PlayerService.Session

local GROWTH = 1.5
local LIMIT = Config.Net.RateLimits.DevCommand

local DevService = {
	Priority = 90,
}

local function scaleMass(session: Session, factor: number)
	local cell = session.Cell
	if cell then
		cell.Mass = math.clamp(cell.Mass * factor, Config.Cell.StartMass, Config.Cell.MaxMass)
	end
end

local COMMANDS: { [string]: (session: Session) -> () } = {
	Grow = function(session)
		scaleMass(session, GROWTH)
	end,
	Shrink = function(session)
		scaleMass(session, 1 / GROWTH)
	end,
	Respawn = function(session)
		SpawnService:Despawn(session)
		SpawnService:Spawn(session)
	end,
}

function DevService.Init(_self: any)
	if not RunService:IsStudio() then
		Remotes.DevCommand:Destroy()
		return
	end
	local limiter = RateLimiter.new(LIMIT.Rate, LIMIT.Burst)
	Remotes.DevCommand.OnServerEvent:Connect(function(player: Player, name: unknown)
		local session = PlayerService.Sessions[player]
		local command = if type(name) == "string" then COMMANDS[name] else nil
		if session and command and limiter:Allow(player) then
			command(session)
		end
	end)
end

return DevService
