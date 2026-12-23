--!strict
--[[
	RosterService
	Everybody who can be in an arena: one contender for each player in the server and one
	for each wild cell. It gives them the number that identifies their cells, a colour and,
	in the modes that have them, a team; and tells the rest of the server when somebody
	arrives, changes or leaves. The players of a group (see PartyService) share the team.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Choices = require(Shared.Progress.Choices)
local CellId = require(Shared.Simulation.CellId)
local Signal = require(Shared.Util.Signal)

export type Contender = Choices.Contender
type Unit = { Contender } -- who has to be in the same team

local contenders: { [number]: Contender } = {}
local lastOwner = 0

-- Colours that are given to whoever has not chosen one: the ones that everybody has.
local paints: { number } = {}
for index, paint in Config.Paints do
	if paint.Unlock.Kind == "Level" and paint.Unlock.Value <= 1 then
		table.insert(paints, index)
	end
end

local RosterService = {
	Priority = 5,
	Contenders = contenders, -- by owner
	Changed = Signal.new(), -- (contender) it is new or looks different
	Removed = Signal.new(), -- (contender)
}

-- The one that appears the fewest times in a count.
local function leastUsed(options: { number }, uses: { [number]: number }): number
	local best = options[1]
	for _, option in options do
		if (uses[option] or 0) < (uses[best] or 0) then
			best = option
		end
	end
	return best
end

local function freePaint(arena: number): number
	local uses: { [number]: number } = {}
	for _, contender in contenders do
		if contender.Arena == arena then
			uses[contender.Outfit.Paint] = (uses[contender.Outfit.Paint] or 0) + 1
		end
	end
	return leastUsed(paints, uses)
end

-- A player goes to the team with the fewest players and, among those, to the one with the
-- fewest members. The wild cells only look at the members.
local function freeTeam(arena: number, isPlayer: boolean): number
	local count = Config.Modes[arena].Teams
	if count == 0 then
		return 0
	end
	local uses: { [number]: number } = {}
	for _, contender in contenders do
		if contender.Arena == arena and contender.Team > 0 then
			local weight = if isPlayer and contender.UserId ~= 0 then 1000 else 1
			uses[contender.Team] = (uses[contender.Team] or 0) + weight
		end
	end
	local teams: { number } = {}
	for team = 1, count do
		teams[team] = team
	end
	return leastUsed(teams, uses)
end

-- The team where most of the group of a player is, or nil when nobody of it is in that arena.
local function teamOfParty(contender: Contender, arena: number): number?
	local uses: { [number]: number } = {}
	local best: number? = nil
	for _, other in contenders do
		if other ~= contender and other.Party == contender.Party and other.Arena == arena and other.Party > 0 then
			local team = other.Team
			uses[team] = (uses[team] or 0) + 1
			if best == nil or uses[team] > uses[best] or (uses[team] == uses[best] and team < best) then
				best = team
			end
		end
	end
	return best
end

-- Without an outfit, it has the first skin and a free colour.
function RosterService.Add(self: any, name: string, userId: number, arena: number, outfit: Choices.Outfit?): Contender
	repeat
		lastOwner = lastOwner % CellId.MAX_OWNER + 1
	until contenders[lastOwner] == nil
	local contender: Contender = {
		Owner = lastOwner,
		UserId = userId,
		Name = name,
		Arena = arena,
		Team = freeTeam(arena, userId ~= 0),
		Party = 0,
		Outfit = outfit or { Skin = 1, Paint = freePaint(arena), Hat = 0, Trail = 0, Burst = 0 },
	}
	contenders[lastOwner] = contender
	self.Changed:Fire(contender)
	return contender
end

function RosterService.SetOutfit(self: any, contender: Contender, outfit: Choices.Outfit)
	for kind, index in outfit :: any do
		if (contender.Outfit :: any)[kind] ~= index then
			contender.Outfit = outfit
			self.Changed:Fire(contender)
			return
		end
	end
end

-- Takes a contender to another arena, in silence: nobody there knows them yet.
function RosterService.Move(_self: any, contender: Contender, arena: number)
	contender.Arena, contender.Team = 0, 0 -- so that it does not count for itself
	contender.Team = teamOfParty(contender, arena) or freeTeam(arena, contender.UserId ~= 0)
	contender.Arena = arena
end

-- Puts a player in a group, or in none with 0. Their team stays (see Gather).
function RosterService.SetParty(self: any, contender: Contender, party: number)
	if contender.Party ~= party then
		contender.Party = party
		self.Changed:Fire(contender)
	end
end

function RosterService.SetTeam(self: any, contender: Contender, team: number)
	if contender.Team ~= team then
		contender.Team = team
		self.Changed:Fire(contender)
	end
end

-- Takes a player to the team of their group, if somebody of it is in the same arena.
function RosterService.Gather(self: any, contender: Contender)
	self:SetTeam(contender, teamOfParty(contender, contender.Arena) or contender.Team)
end

-- Shares out the players of an arena among its teams for a new round: first the biggest
-- groups, each one where there are fewer players, and in the end those who are alone.
function RosterService.Deal(self: any, arena: number)
	local count = Config.Modes[arena].Teams
	if count == 0 then
		return
	end
	local everybody = self:In(arena)
	table.sort(everybody, function(a: Contender, b: Contender)
		return a.Owner < b.Owner
	end)
	local units: { Unit } = {}
	local unitOf: { [number]: Unit } = {} -- by group
	for _, contender in everybody do
		local together: Unit? = unitOf[contender.Party]
		if contender.UserId == 0 then
			continue
		elseif together then
			table.insert(together, contender)
		else
			local unit: Unit = { contender }
			table.insert(units, unit)
			if contender.Party > 0 then
				unitOf[contender.Party] = unit
			end
		end
	end
	table.sort(units, function(a: Unit, b: Unit)
		return if #a ~= #b then #a > #b else a[1].Owner < b[1].Owner
	end)
	local players = table.create(count, 0)
	for _, unit in units do
		local team = unit[1].Team -- they stay there unless another one has fewer players
		for other = 1, count do
			if players[other] < players[team] then
				team = other
			end
		end
		players[team] += #unit
		for _, contender in unit do
			self:SetTeam(contender, team)
		end
	end
end

function RosterService.Remove(self: any, contender: Contender)
	if contenders[contender.Owner] == contender then
		contenders[contender.Owner] = nil
		self.Removed:Fire(contender)
	end
end

function RosterService.In(_self: any, arena: number): { Contender }
	local list: { Contender } = {}
	for _, contender in contenders do
		if contender.Arena == arena then
			table.insert(list, contender)
		end
	end
	return list
end

return RosterService
