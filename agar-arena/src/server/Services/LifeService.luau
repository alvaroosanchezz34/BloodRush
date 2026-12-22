--!strict
--[[
	LifeService
	What happens when somebody loses all their cells: who gets the merit, what that life
	was worth and what its player is told.

	WorldEvent messages:
	  "KingFell", { By, King }   to everybody, when the king is absorbed (both are owners)
	  "LifeOver", Summary        to the player whose life has ended
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Levels = require(Shared.Progress.Levels)
local Log = require(Shared.Util.Log)

local ArenaWorld = require(script.Parent.Parent.World.ArenaWorld)
local ContestService = require(script.Parent.ContestService)
local PlayerService = require(script.Parent.PlayerService)
local ProgressService = require(script.Parent.ProgressService)
local RosterService = require(script.Parent.RosterService)
local SimulationService = require(script.Parent.SimulationService)

export type Summary = {
	By: number, -- owner of who absorbed the last cell
	Life: Levels.Life,
	Earned: number, -- experience
	Record: boolean, -- it is the biggest mass of this player so far
}

local log = Log.new("LifeService")
local world = SimulationService.World

local LifeService = {
	Priority = 35,
}

local function describe(colony: ArenaWorld.Colony): Levels.Life
	return {
		BestMass = colony.BestMass,
		Pellets = colony.Pellets,
		Players = colony.Players,
		Wild = colony.Wild,
		Seconds = (world.Tick - colony.BornTick) / Config.Net.TickRate,
		KingSeconds = colony.KingSeconds,
		Dethroned = colony.Dethroned,
		BestPlace = colony.BestPlace,
	}
end

local function giveMerit(loser: number, winner: number)
	local colony = world.Colonies[winner]
	local contender = RosterService.Contenders[loser]
	if colony and contender then
		if contender.UserId == 0 then
			colony.Wild += 1
		else
			colony.Players += 1
		end
	end
	if ContestService.King == loser then
		if colony then
			colony.Dethroned += 1
		end
		PlayerService:Announce("KingFell", { By = winner, King = loser })
	end
end

-- Takes the player out of the arena, if they are in it, and counts that life.
function LifeService.Finish(_self: any, session: PlayerService.Session)
	local owner = session.Contender.Owner
	local colony = world.Colonies[owner]
	if colony then
		world:RemoveColony(owner)
		SimulationService.Pilots[owner] = nil
		session.Inputs = nil
		ProgressService:AddLife(session, describe(colony))
	end
end

function LifeService.Init(self: any)
	SimulationService.ColonyLost:Connect(function(death: ArenaWorld.Death)
		local owner = death.Colony.Owner
		giveMerit(owner, death.By)
		local session = PlayerService:Of(owner)
		if session then
			session.Inputs = nil
			session.Watching = death.By
			local life = describe(death.Colony)
			local earned, record = ProgressService:AddLife(session, life)
			PlayerService:Tell(session, "LifeOver", { By = death.By, Life = life, Earned = earned, Record = record })
			log:info(string.format("%s was absorbed with %.0f of mass", session.Player.Name, life.BestMass))
		end
	end)
	PlayerService.SessionClosing:Connect(function(session: PlayerService.Session)
		self:Finish(session)
		world:Forget(session.Contender.Owner)
	end)
	-- When the server closes, the lives that are still going on count too.
	game:BindToClose(function()
		for _, session in PlayerService.Sessions do
			self:Finish(session)
		end
		ProgressService:Close()
	end)
end

return LifeService
