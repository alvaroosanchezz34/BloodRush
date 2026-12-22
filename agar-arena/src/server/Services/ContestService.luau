--!strict
--[[
	ContestService
	Who is winning. Once per second it orders everybody by mass, decides who wears the
	crown and sends the ranking to each client with its own place (see RankingCodec):

	  WorldEvent "Ranking", buffer
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local RankingCodec = require(Shared.Net.RankingCodec)
local Body = require(Shared.Simulation.Body)

local ArenaWorld = require(script.Parent.Parent.World.ArenaWorld)
local PlayerService = require(script.Parent.PlayerService)
local SimulationService = require(script.Parent.SimulationService)

type Colony = ArenaWorld.Colony

local RANKING = Config.Contest.Ranking
local KING = Config.Contest.King
local UPDATE_TICKS = math.round(RANKING.Seconds * Config.Net.TickRate)

-- Those who are not playing keep watching the same player until it is this small compared
-- with the first one: changing all the time would be dizzying.
local FEATURED_SHARE = 0.6

local world = SimulationService.World

local ContestService = {
	Priority = 50,
	King = 0, -- owner that wears the crown; 0 when nobody does
}

local function isAhead(a: Colony, b: Colony): boolean
	if a.Mass ~= b.Mass then
		return a.Mass > b.Mass
	end
	return a.Owner < b.Owner
end

function ContestService._crown(self: any, first: Colony?)
	local king: Colony? = world.Colonies[self.King]
	if king and king.Mass < KING.MinMass then
		king = nil
	end
	if first and first ~= king and first.Mass >= KING.MinMass then
		if king == nil or first.Mass > king.Mass * KING.Margin then
			king = first
		end
	end
	self.King = if king then king.Owner else 0
	if king then
		king.KingSeconds += RANKING.Seconds
	end
end

function ContestService._feature(_self: any, first: Colony?)
	local featured = world.Colonies[SimulationService.Featured]
	if first == nil then
		SimulationService.Featured = 0
	elseif featured == nil or featured.Mass < first.Mass * FEATURED_SHARE then
		SimulationService.Featured = first.Owner
	end
end

function ContestService.Update(self: any)
	local order: { Colony } = {}
	for _, colony in world.Colonies do
		table.insert(order, colony)
	end
	table.sort(order, isAhead)
	self:_crown(order[1])
	self:_feature(order[1])

	local top, placeOf = {}, {}
	for place, colony in order do
		placeOf[colony.Owner] = place
		colony.BestPlace = if colony.BestPlace == 0 then place else math.min(colony.BestPlace, place)
		if place <= RANKING.Places then
			table.insert(top, { Owner = colony.Owner, Mass = colony.Mass })
		end
	end
	local king, kingX, kingZ = world.Colonies[self.King], 0, 0
	if king then
		kingX, kingZ = Body.center(king)
	end
	for _, session in PlayerService.Sessions do
		if session.Ready then
			local ranking = RankingCodec.encode({
				Place = placeOf[session.Contender.Owner] or 0,
				Total = #order,
				King = self.King,
				KingX = kingX,
				KingZ = kingZ,
				Top = top,
			})
			PlayerService:Tell(session, "Ranking", ranking)
		end
	end
end

function ContestService.Init(self: any)
	SimulationService.Ticked:Connect(function()
		if world.Tick % UPDATE_TICKS == 0 then
			self:Update()
		end
	end)
end

return ContestService
