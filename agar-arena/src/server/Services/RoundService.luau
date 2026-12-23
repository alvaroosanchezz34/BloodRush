--!strict
--[[
	RoundService
	The modes with an end (Config.Modes, Round). An arena with rounds goes through these
	states:

	  Gathering   nobody can get in yet; it starts a while after somebody wants to
	  Playing     until the time is over or somebody has already won
	  Over        the result stays for a moment, and the next one starts

	WorldEvent "Round", State   to everybody in the arena when something changes, and to
	                            whoever arrives
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Modes = require(Shared.Config.Modes)
local Levels = require(Shared.Progress.Levels)
local Signal = require(Shared.Util.Signal)

local ArenaWorld = require(script.Parent.Parent.World.ArenaWorld)
local PlayerService = require(script.Parent.PlayerService)
local RosterService = require(script.Parent.RosterService)
local SimulationService = require(script.Parent.SimulationService)
local SpawnService = require(script.Parent.SpawnService)

type Arena = SimulationService.Arena
type Session = PlayerService.Session

-- What the clients know about a round. Moments are ticks; 0 is "not known yet".
export type State = {
	State: string,
	StartTick: number, -- when the round started
	EndTick: number, -- when this state finishes
	CloseTick: number, -- when the border starts to move
	Winner: number, -- only when it is over: an owner or a team; 0 is nobody
	Masses: { number }?, -- of the teams, only when it is over
}

type Round = {
	Arena: Arena,
	Rules: Modes.Round,
	State: State,
	Started: number, -- how many colonies there were at the most
	Seconds: { [number]: number }, -- by owner, with cells during this round
	Teams: { [number]: number }, -- by owner, with which one
}

export type Result = { Session: Session, Round: Levels.Round }

local TICK_RATE = Config.Net.TickRate

local rounds: { [number]: Round } = {} -- by arena; the ones that never end have none

local RoundService = {
	Priority = 33,
	Started = Signal.new(), -- (arena) everything is new; whoever was waiting is already in
	Ended = Signal.new(), -- (arena, { Result }) for each player who has something to see
}

local function tell(round: Round)
	PlayerService:Announce(round.Arena.Index, "Round", round.State)
end

local function change(round: Round, state: string, seconds: number)
	local now = SimulationService.Tick
	round.State.State = state
	round.State.EndTick = if seconds > 0 then now + math.round(seconds * TICK_RATE) else 0
	round.State.Winner, round.State.Masses = 0, nil
	-- In the modes in which nobody comes back, it is only possible to get in at the start.
	round.Arena.Open = state == "Playing"
	round.Arena.Refill = not (state == "Playing" and round.Rules.LastStanding)
end

local function start(round: Round)
	local arena, now = round.Arena, SimulationService.Tick
	arena.World:Reset()
	table.clear(arena.Pilots)
	table.clear(arena.Out)
	table.clear(round.Seconds)
	table.clear(round.Teams)
	arena.King, arena.Featured = 0, 0
	round.Started = 0
	change(round, "Playing", round.Rules.Seconds)
	round.State.StartTick = now
	local closing = round.Rules.Closing
	round.State.CloseTick = if closing then now + math.round(closing.AfterSeconds * TICK_RATE) else 0
	arena.Ground.CloseTick = if closing then round.State.CloseTick else math.huge
	RosterService:Deal(arena.Index)
	tell(round)
	SpawnService:Release(arena)
	RoundService.Started:Fire(arena)
end

local function isWanted(arena: Arena): boolean
	for _, session in PlayerService.Sessions do
		if session.Waiting and session.Contender.Arena == arena.Index then
			return true
		end
	end
	return false
end

-- A round with a border that has already closed, or without most of its crystals, is no
-- place to wait: everything is as it was at the beginning.
local function gather(round: Round)
	local arena = round.Arena
	arena.World:Reset()
	table.clear(arena.Pilots)
	arena.King, arena.Featured = 0, 0
	arena.Ground.CloseTick = math.huge
	change(round, "Gathering", 0)
	round.State.CloseTick = 0
	tell(round)
	RoundService.Started:Fire(arena)
end

local function byMass(a: ArenaWorld.Colony, b: ArenaWorld.Colony): boolean
	return if a.Mass ~= b.Mass then a.Mass > b.Mass else a.Owner < b.Owner
end

-- Mass of each team, and the order in which they are.
local function weighTeams(arena: Arena): ({ number }, { number })
	local masses: { number }, order: { number } = {}, {}
	for team = 1, arena.Ground.Rules.Teams do
		masses[team], order[team] = 0, team
	end
	for _, colony in arena.World.Colonies do
		masses[colony.Team] += colony.Mass
	end
	table.sort(order, function(a, b)
		return if masses[a] ~= masses[b] then masses[a] > masses[b] else a < b
	end)
	return masses, order
end

local function finish(round: Round)
	local arena, rules = round.Arena, round.Rules
	local results: { Result } = {}
	local winner, masses = 0, nil
	if arena.Ground.Rules.Teams > 0 then
		local order: { number }
		masses, order = weighTeams(arena)
		winner = order[1]
		for _, session in PlayerService.Sessions do
			local contender = session.Contender
			local seconds = round.Seconds[contender.Owner]
			if contender.Arena == arena.Index and seconds then
				local place = table.find(order, contender.Team) :: number
				local share = math.min(seconds / (rules.Seconds / 2), 1)
				local prize = math.round((rules.Prizes[place] or 0) * share)
				table.insert(results, { Session = session, Round = { Place = place, Prize = prize } })
			end
		end
	else
		local order: { ArenaWorld.Colony } = {}
		for _, colony in arena.World.Colonies do
			table.insert(order, colony)
		end
		table.sort(order, byMass)
		winner = if order[1] then order[1].Owner else 0
		for place, colony in order do
			local session = PlayerService:Of(colony.Owner)
			if session then
				local prize = rules.Prizes[place] or 0
				table.insert(results, { Session = session, Round = { Place = place, Prize = prize } })
			end
		end
	end
	change(round, "Over", rules.PauseSeconds)
	round.State.Winner, round.State.Masses = winner, masses
	tell(round)
	RoundService.Ended:Fire(arena, results)
end

-- Whether there is nothing left to decide. In a round that has just begun there can be a
-- single cell: the others may still arrive.
local function isDecided(round: Round): boolean
	local alive, players = 0, 0
	for owner in round.Arena.World.Colonies do
		alive += 1
		if PlayerService:Of(owner) then
			players += 1
		end
	end
	round.Started = math.max(round.Started, alive)
	if SimulationService.Tick < round.State.StartTick + round.Rules.JoinSeconds * TICK_RATE then
		return alive <= 1 and round.Started > 1
	end
	return alive <= 1 or players == 0
end

local function countSeconds(round: Round)
	for owner, colony in round.Arena.World.Colonies do
		round.Seconds[owner] = (round.Seconds[owner] or 0) + 1
		round.Teams[owner] = colony.Team
	end
end

local function update(round: Round)
	local arena, rules, state = round.Arena, round.Rules, round.State
	local now = SimulationService.Tick
	local isLate = state.EndTick > 0 and now >= state.EndTick
	if state.State == "Playing" then
		if now % TICK_RATE == 0 then
			countSeconds(round)
		end
		arena.Open = now < state.StartTick + rules.JoinSeconds * TICK_RATE
		if isLate or (rules.LastStanding and isDecided(round)) then
			finish(round)
		end
	elseif state.State == "Over" then
		if isLate then
			if rules.GatherSeconds == 0 or isWanted(arena) then
				start(round)
			else
				gather(round)
			end
		end
	elseif isLate then
		if isWanted(arena) then
			start(round)
		else
			gather(round) -- whoever wanted to play has left
		end
	elseif state.EndTick == 0 and isWanted(arena) then
		change(round, "Gathering", rules.GatherSeconds)
		tell(round)
	end
end

-- What the round is worth for somebody who has just been absorbed, or nil when they can
-- come back.
function RoundService.Judge(_self: any, arena: Arena): Levels.Round?
	local round = rounds[arena.Index]
	if round == nil or not round.Rules.LastStanding or round.State.State ~= "Playing" then
		return nil
	end
	local place = 1
	for _ in arena.World.Colonies do
		place += 1
	end
	return { Place = place, Prize = round.Rules.Prizes[place] or 0 }
end

-- Whether a player can still go to another team: once they have played in this round, they
-- would be choosing the one that is winning.
function RoundService.CanChangeTeam(_self: any, session: Session): boolean
	local arena, owner = SimulationService:Of(session), session.Contender.Owner
	local round = rounds[arena.Index]
	return session.Contender.Team > 0
		and arena.World.Colonies[owner] == nil
		and (round == nil or round.Seconds[owner] == nil)
end

-- Goes on to the next state at once. Only to test the game.
function RoundService.Skip(_self: any, arena: Arena)
	local round = rounds[arena.Index]
	if round then
		round.State.EndTick = SimulationService.Tick
		tell(round)
	end
end

function RoundService.Init(_self: any)
	for _, arena in SimulationService.Arenas do
		local rules = arena.Ground.Rules.Round
		if rules then
			rounds[arena.Index] = {
				Arena = arena,
				Rules = rules,
				State = { State = "Gathering", StartTick = 0, EndTick = 0, CloseTick = 0, Winner = 0 },
				Started = 0,
				Seconds = {},
				Teams = {},
			}
		end
	end
	SimulationService.Woken:Connect(function(arena: Arena)
		local round = rounds[arena.Index]
		if round then
			if round.Rules.GatherSeconds == 0 then
				start(round)
			else
				gather(round)
			end
		end
	end)
	SimulationService.Ticked:Connect(function(arena: Arena)
		local round = rounds[arena.Index]
		if round then
			update(round)
		end
	end)
	SimulationService.ColonyLost:Connect(function(arena: Arena, death: ArenaWorld.Death)
		local round = rounds[arena.Index]
		if round and round.Rules.LastStanding and round.State.State == "Playing" then
			arena.Out[death.Colony.Owner] = true
		end
	end)
	PlayerService.SessionEntered:Connect(function(session: Session)
		local contender = session.Contender
		local round = rounds[contender.Arena]
		if round then
			-- Whoever comes back goes on with the team with which they have already played.
			RosterService:SetTeam(contender, round.Teams[contender.Owner] or contender.Team)
			PlayerService:Tell(session, "Round", round.State)
		end
	end)
end

return RoundService
