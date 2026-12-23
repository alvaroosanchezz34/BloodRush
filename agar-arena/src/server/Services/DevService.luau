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
local Calendar = require(Shared.Economy.Calendar)
local Levels = require(Shared.Progress.Levels)
local Body = require(Shared.Simulation.Body)
local RateLimiter = require(Shared.Util.RateLimiter)
local Remotes = Shared.Remotes

local CupService = require(script.Parent.CupService)
local LifeService = require(script.Parent.LifeService)
local PlayerService = require(script.Parent.PlayerService)
local ProgressService = require(script.Parent.ProgressService)
local PurchaseService = require(script.Parent.PurchaseService)
local RoundService = require(script.Parent.RoundService)
local SimulationService = require(script.Parent.SimulationService)
local SpawnService = require(script.Parent.SpawnService)

type Session = PlayerService.Session

local GROWTH = 1.5
local LESSON = 500 -- experience
local WEALTH = 5000 -- sparks
local LIMIT = Config.Net.RateLimits.DevCommand

local DevService = {
	Priority = 90,
}

local function scaleMass(session: Session, factor: number)
	local colony = SimulationService:Of(session).World.Colonies[session.Contender.Owner]
	if colony then
		for _, piece in colony.Pieces do
			Body.setMass(piece, math.max(piece.Mass * factor, Config.Cell.StartMass))
		end
	end
end

local function change(session: Session, changes: any)
	local profile = ProgressService:Of(session)
	if profile then
		profile:Change(changes)
		ProgressService:Refresh(session)
	end
end

local COMMANDS: { [string]: (session: Session, value: unknown) -> () } = {
	Grow = function(session)
		scaleMass(session, GROWTH)
	end,
	Shrink = function(session)
		scaleMass(session, 1 / GROWTH)
	end,
	Respawn = function(session)
		LifeService:Finish(session)
		SpawnService:Ask(session)
	end,
	-- As if a long life had ended.
	Learn = function(session)
		local life = Levels.emptyLife(1)
		life.Players = LESSON / Config.Contest.Experience.PerPlayer
		ProgressService:AddLife(session, life)
	end,
	-- The round or the countdown ends now.
	Skip = function(session)
		RoundService:Skip(SimulationService:Of(session))
	end,
	Rich = function(session)
		change(session, { Sparks = WEALTH, Stock = { Ticket = 10 } })
	end,
	Tier = function(session)
		local month = Calendar.period("Month", os.time())
		change(session, { Month = { Period = month, Points = Config.Pass.Points } })
	end,
	-- As if they had won the cup of last week.
	Cup = function(session)
		CupService:Test(session)
	end,
	-- A product of the shop, without paying: the Id of a pack or "Pass".
	Purchase = function(session, name)
		if type(name) == "string" then
			PurchaseService:Test(session, name)
		end
	end,
}

function DevService.Init(_self: any)
	if not RunService:IsStudio() then
		Remotes.DevCommand:Destroy()
		return
	end
	local limiter = RateLimiter.new(LIMIT.Rate, LIMIT.Burst)
	Remotes.DevCommand.OnServerEvent:Connect(function(player: Player, name: unknown, value: unknown)
		local session = PlayerService.Sessions[player]
		local command = if type(name) == "string" then COMMANDS[name] else nil
		if session and command and limiter:Allow(player) then
			command(session, value)
		end
	end)
end

return DevService
