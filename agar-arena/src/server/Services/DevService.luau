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
local Body = require(Shared.Simulation.Body)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = Shared.Remotes

local LifeService = require(script.Parent.LifeService)
local PlayerService = require(script.Parent.PlayerService)
local ProgressService = require(script.Parent.ProgressService)
local SimulationService = require(script.Parent.SimulationService)
local SpawnService = require(script.Parent.SpawnService)

type Session = PlayerService.Session

local GROWTH = 1.5
local LESSON = 500 -- experience
local LIMIT = Config.Net.RateLimits.DevCommand

local DevService = {
	Priority = 90,
}

local function scaleMass(session: Session, factor: number)
	local colony = SimulationService.World.Colonies[session.Contender.Owner]
	if colony then
		for _, piece in colony.Pieces do
			Body.setMass(piece, math.max(piece.Mass * factor, Config.Cell.StartMass))
		end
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
		LifeService:Finish(session)
		SpawnService:Spawn(session)
	end,
	-- As if a long life had ended.
	Learn = function(session)
		ProgressService:AddLife(session, {
			BestMass = 0,
			Pellets = 0,
			Players = LESSON / Config.Contest.Experience.PerPlayer,
			Wild = 0,
			Seconds = 0,
			KingSeconds = 0,
			Dethroned = 0,
			BestPlace = 0,
		})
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
