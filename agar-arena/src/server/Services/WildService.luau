--!strict
--[[
	WildService
	Keeps enough wild cells in each arena (Population in Config.Modes; Config.Bots says how
	they are). One that is left over when players arrive does not vanish in front of
	anybody: it goes away the next time it is absorbed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Choices = require(Shared.Progress.Choices)
local Items = require(Shared.Progress.Items)

local WildBrain = require(script.Parent.Parent.World.WildBrain)
local PlayerService = require(script.Parent.PlayerService)
local RosterService = require(script.Parent.RosterService)
local RoundService = require(script.Parent.RoundService)
local SimulationService = require(script.Parent.SimulationService)

type Arena = SimulationService.Arena

local BOTS = Config.Bots
local TICK_RATE = Config.Net.TickRate
local CHECK_TICKS = 15

type Wild = { Contender: RosterService.Contender, SpawnTick: number }

local generator = Random.new()
local herds: { { Wild } } = {} -- by arena

local WildService = {
	Priority = 60,
}

local function random(): number
	return generator:NextNumber()
end

local function between(range: { Min: number, Max: number }): number
	return range.Min + (range.Max - range.Min) * random()
end

local function freeName(arena: Arena): string
	local used: { [string]: boolean } = {}
	for _, contender in RosterService:In(arena.Index) do
		used[contender.Name] = true
	end
	local names = BOTS.Names
	local first = math.floor(random() * #names)
	for offset = 1, #names do
		local name = names[(first + offset) % #names + 1]
		if not used[name] then
			return name
		end
	end
	return names[first + 1]
end

-- What the wild cells can wear: the simplest things that come in chests or with the level,
-- so that the best ones are only seen on players.
local wardrobe: { [string]: { number } } = {}
for _, kind in Items.KINDS do
	wardrobe[kind] = {}
end
for _, item in Items.All do
	local from = item.Unlock.Kind
	if (from == "Level" or from == "Chest") and item.Rarity <= BOTS.BestRarity then
		table.insert(wardrobe[item.Kind], item.Index)
	end
end

local function dress(contender: RosterService.Contender)
	local outfit = table.clone(contender.Outfit)
	for kind, share in BOTS.Wears :: { [string]: number } do
		local options = wardrobe[kind]
		if random() < share then
			(outfit :: any)[kind] = options[math.floor(random() * #options) + 1]
		end
	end
	RosterService:SetOutfit(contender, outfit :: Choices.Outfit)
end

-- How many wild cells there have to be in the arena or in each one of its teams.
local function wantedIn(arena: Arena, team: number): number
	local rules = arena.Ground.Rules
	local players = 0
	for _, session in PlayerService.Sessions do
		if session.Contender.Arena == arena.Index and session.Contender.Team == team then
			players += 1
		end
	end
	local size = rules.Population
	if rules.Teams > 0 then
		size = math.ceil(rules.Population / rules.Teams)
	end
	return math.max(size - players, 0)
end

local function countIn(herd: { Wild }, team: number): number
	local count = 0
	for _, wild in herd do
		if wild.Contender.Team == team then
			count += 1
		end
	end
	return count
end

local function spawn(arena: Arena, wild: Wild)
	local contender, rules = wild.Contender, arena.Ground.Rules
	-- As big as the players at the start, or more: from one to another they differ.
	local mass = rules.StartMass * (1 + (rules.WildMass - 1) * random())
	arena.World:AddColony(contender.Owner, math.round(mass), contender.Team)
	arena.Pilots[contender.Owner] = WildBrain.new(arena.World, contender.Owner, random) :: any
end

-- Adds the ones that are missing and takes out those that are left over. With `isStart`
-- all of them appear at once; otherwise, little by little.
local function check(arena: Arena, isStart: boolean)
	local herd, world, now = herds[arena.Index], arena.World, arena.World.Tick
	local teams = arena.Ground.Rules.Teams
	for team = math.min(teams, 1), teams do
		for _ = countIn(herd, team) + 1, wantedIn(arena, team) do
			local contender = RosterService:Add(freeName(arena), 0, arena.Index)
			dress(contender)
			local delay = random() * BOTS.RespawnSeconds.Min * TICK_RATE
			table.insert(herd, { Contender = contender, SpawnTick = now + math.round(delay) })
		end
	end
	for index = #herd, 1, -1 do
		local wild = herd[index]
		local owner, team = wild.Contender.Owner, wild.Contender.Team
		if world.Colonies[owner] == nil then
			if countIn(herd, team) > wantedIn(arena, team) then
				table.remove(herd, index)
				world:Forget(owner)
				RosterService:Remove(wild.Contender)
			elseif isStart or (arena.Refill and now >= wild.SpawnTick) then
				spawn(arena, wild)
			end
		end
	end
end

function WildService.Init(_self: any)
	if not BOTS.Enabled then
		return
	end
	for _, arena in SimulationService.Arenas do
		herds[arena.Index] = {}
	end
	-- Whoever arrives at an arena where there was nobody finds it full.
	for _, signal in { SimulationService.Woken, RoundService.Started } do
		signal:Connect(function(arena: Arena)
			check(arena, true)
		end)
	end
	SimulationService.Ticked:Connect(function(arena: Arena)
		if arena.World.Tick % CHECK_TICKS == 1 then
			check(arena, false)
		end
	end)
	SimulationService.ColonyLost:Connect(function(arena: Arena, death: any)
		for _, wild in herds[arena.Index] do
			if wild.Contender.Owner == death.Colony.Owner then
				wild.SpawnTick = arena.World.Tick + math.round(between(BOTS.RespawnSeconds) * TICK_RATE)
			end
		end
	end)
end

return WildService
