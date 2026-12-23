--!strict
--[[
	LifeService
	What happens when a player loses all their cells or the round ends: who gets the merit,
	what that life was worth and what its player is told.

	WorldEvent messages:
	  "KingFell", { By, King }   to the arena, when the king is absorbed (both are owners)
	  "LifeOver", Summary        to the player whose life has ended
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Levels = require(Shared.Progress.Levels)
local Log = require(Shared.Util.Log)
local RateLimiter = require(Shared.Util.RateLimiter)

local Economy = require(script.Parent.Parent.Progress.Economy)
local ArenaWorld = require(script.Parent.Parent.World.ArenaWorld)
local PlayerService = require(script.Parent.PlayerService)
local ProgressService = require(script.Parent.ProgressService)
local RosterService = require(script.Parent.RosterService)
local RoundService = require(script.Parent.RoundService)
local SimulationService = require(script.Parent.SimulationService)

type Arena = SimulationService.Arena
type Session = PlayerService.Session

export type Summary = {
	By: number, -- owner of who absorbed the last cell; 0 when the round ended
	Life: Levels.Life,
	Outcome: Economy.Outcome,
}

local SAME = Config.Contest.SamePlayer

local log = Log.new("LifeService")

-- How often absorbing each player, by user, is a merit for the player of a session.
local merits: { [Session]: RateLimiter.RateLimiter } = {}

local LifeService = {
	Priority = 35,
}

local function describe(arena: Arena, colony: ArenaWorld.Colony): Levels.Life
	return {
		Mode = arena.Index,
		BestMass = colony.BestMass,
		Pellets = colony.Pellets,
		Players = colony.Players,
		Wild = colony.Wild,
		Seconds = (arena.World.Tick - colony.BornTick) / Config.Net.TickRate,
		KingSeconds = colony.KingSeconds,
		Dethroned = colony.Dethroned,
		BestPlace = colony.BestPlace,
	}
end

-- Whether absorbing a player has some merit: not when they are of the same group, nor when
-- it is the same one again and again.
local function isMerit(winner: Session, loser: RosterService.Contender): boolean
	local party = winner.Contender.Party
	if party > 0 and party == loser.Party then
		return false
	end
	local limiter: RateLimiter.RateLimiter = merits[winner] or RateLimiter.new(1 / SAME.Seconds, SAME.Times)
	merits[winner] = limiter
	return limiter:Allow(loser.UserId)
end

local function giveMerit(arena: Arena, loser: number, winner: number)
	local colony, session = arena.World.Colonies[winner], PlayerService:Of(winner)
	local contender = RosterService.Contenders[loser]
	local isWild, isKing = contender ~= nil and contender.UserId == 0, arena.King == loser
	if colony and session and contender and (isWild or isMerit(session, contender)) then
		if isWild then
			colony.Wild += 1
		else
			colony.Players += 1
		end
		if isKing then
			colony.Dethroned += 1
		end
	end
	if isKing then
		PlayerService:Announce(arena.Index, "KingFell", { By = winner, King = loser })
	end
end

local function count(session: Session, life: Levels.Life, by: number)
	local outcome = ProgressService:AddLife(session, life)
	PlayerService:Tell(session, "LifeOver", { By = by, Life = life, Outcome = outcome })
end

-- Takes the cells of the player out of their arena. Returns that life, or nil when they had
-- none.
local function takeOut(session: Session): Levels.Life?
	local arena, owner = SimulationService:Of(session), session.Contender.Owner
	local colony = arena.World.Colonies[owner]
	if colony == nil then
		return nil
	end
	local life = describe(arena, colony)
	arena.World:RemoveColony(owner)
	arena.Pilots[owner] = nil
	session.Inputs = nil
	return life
end

-- Ends the life of a player who is leaving, if they have one: it counts, but nobody has to
-- be told.
function LifeService.Finish(_self: any, session: Session)
	local life = takeOut(session)
	if life then
		ProgressService:AddLife(session, life)
	end
end

function LifeService.Init(self: any)
	SimulationService.ColonyLost:Connect(function(arena: Arena, death: ArenaWorld.Death)
		local owner = death.Colony.Owner
		giveMerit(arena, owner, death.By)
		local session = PlayerService:Of(owner)
		if session then
			session.Inputs = nil
			session.Watching = death.By
			local life = describe(arena, death.Colony)
			life.Round = RoundService:Judge(arena)
			count(session, life, death.By)
			log:info(string.format("%s was absorbed with %.0f of mass", session.Player.Name, life.BestMass))
		end
	end)
	RoundService.Ended:Connect(function(arena: Arena, results: { RoundService.Result })
		for _, result in results do
			local life = takeOut(result.Session) or Levels.emptyLife(arena.Index)
			life.Round = result.Round
			count(result.Session, life, 0)
		end
	end)
	PlayerService.SessionLeaving:Connect(function(session: Session)
		self:Finish(session)
		SimulationService:Of(session).World:Forget(session.Contender.Owner)
	end)
	PlayerService.SessionClosing:Connect(function(session: Session)
		self:Finish(session)
		merits[session] = nil
		SimulationService:Of(session).World:Forget(session.Contender.Owner)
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
