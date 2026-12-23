--!strict
--[[
	ContestService
	Who is winning. Once per second it orders everybody in each arena by mass, decides who
	wears the crown and sends the ranking to each client with its own place (RankingCodec):

	  WorldEvent "Ranking", buffer
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local RankingCodec = require(Shared.Net.RankingCodec)
local Body = require(Shared.Simulation.Body)

local ArenaWorld = require(script.Parent.Parent.World.ArenaWorld)
local PlayerService = require(script.Parent.PlayerService)
local RosterService = require(script.Parent.RosterService)
local SimulationService = require(script.Parent.SimulationService)

type Arena = SimulationService.Arena
type Colony = ArenaWorld.Colony

local RANKING = Config.Contest.Ranking
local KING = Config.Contest.King
local UPDATE_TICKS = math.round(RANKING.Seconds * Config.Net.TickRate)

-- Those who are not playing keep watching the same player until it is this small compared
-- with the first one: changing all the time would be dizzying.
local FEATURED_SHARE = 0.6

local ContestService = {
	Priority = 50,
}

local function isAhead(a: Colony, b: Colony): boolean
	if a.Mass ~= b.Mass then
		return a.Mass > b.Mass
	end
	return a.Owner < b.Owner
end

local function crown(arena: Arena, first: Colony?)
	local king: Colony? = arena.World.Colonies[arena.King]
	if king and king.Mass < KING.MinMass then
		king = nil
	end
	if first and first ~= king and first.Mass >= KING.MinMass then
		if king == nil or first.Mass > king.Mass * KING.Margin then
			king = first
		end
	end
	arena.King = if king then king.Owner else 0
	if king then
		king.KingSeconds += RANKING.Seconds
	end
end

local function feature(arena: Arena, first: Colony?)
	local featured = arena.World.Colonies[arena.Featured]
	if first == nil then
		arena.Featured = 0
	elseif featured == nil or featured.Mass < first.Mass * FEATURED_SHARE then
		arena.Featured = first.Owner
	end
end

type Place = { X: number, Z: number }

-- Where those who go with a player are: the ones of their team, and the ones of their group.
local function friendsOf(arena: Arena, contender: RosterService.Contender): ({ Place }, { RankingCodec.Companion })
	local allies: { Place }, companions: { RankingCodec.Companion } = {}, {}
	local party = if arena.Ground.Rules.ShowsParty then contender.Party else 0
	if contender.Team > 0 or party > 0 then
		for owner, colony in arena.World.Colonies do
			local other = RosterService.Contenders[owner]
			if owner == contender.Owner then
				continue
			elseif party > 0 and other and other.Party == party then
				local x, z = Body.center(colony)
				table.insert(companions, { Owner = owner, X = x, Z = z })
			elseif contender.Team > 0 and colony.Team == contender.Team then
				local x, z = Body.center(colony)
				table.insert(allies, { X = x, Z = z })
			end
		end
	end
	return allies, companions
end

-- Sends the ranking to everybody in an arena, or only to one of them.
local function send(arena: Arena, order: { Colony }, only: PlayerService.Session?)
	local world = arena.World
	local top, placeOf, teams = {}, {}, table.create(arena.Ground.Rules.Teams, 0)
	for place, colony in order do
		placeOf[colony.Owner] = place
		if place <= RANKING.Places then
			table.insert(top, { Owner = colony.Owner, Mass = colony.Mass })
		end
		if colony.Team > 0 then
			teams[colony.Team] += colony.Mass
		end
	end
	local king, kingX, kingZ = world.Colonies[arena.King], 0, 0
	if king then
		kingX, kingZ = Body.center(king)
	end
	for _, session in PlayerService.Sessions do
		local contender = session.Contender
		if session.Ready and contender.Arena == arena.Index and (only == nil or only == session) then
			local allies, companions = friendsOf(arena, contender)
			local ranking = RankingCodec.encode({
				Place = placeOf[contender.Owner] or 0,
				Total = #order,
				King = arena.King,
				KingX = kingX,
				KingZ = kingZ,
				Teams = teams,
				Allies = allies,
				Companions = companions,
				Top = top,
			})
			PlayerService:Tell(session, "Ranking", ranking)
		end
	end
end

local function orderOf(arena: Arena): { Colony }
	local order: { Colony } = {}
	for _, colony in arena.World.Colonies do
		table.insert(order, colony)
	end
	table.sort(order, isAhead)
	return order
end

function ContestService.Update(_self: any, arena: Arena)
	local order = orderOf(arena)
	crown(arena, order[1])
	feature(arena, order[1])
	for place, colony in order do
		colony.BestPlace = if colony.BestPlace == 0 then place else math.min(colony.BestPlace, place)
	end
	send(arena, order)
end

function ContestService.Init(self: any)
	SimulationService.Ticked:Connect(function(arena: Arena)
		if arena.World.Tick % UPDATE_TICKS == 0 then
			self:Update(arena)
		end
	end)
	PlayerService.SessionEntered:Connect(function(session: PlayerService.Session)
		local arena = SimulationService:Of(session)
		send(arena, orderOf(arena), session)
	end)
end

return ContestService
