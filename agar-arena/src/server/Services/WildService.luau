--!strict
--[[
	WildService
	Keeps enough wild cells in the arena (Config.Bots). One that is left over when players
	arrive does not vanish in front of anybody: it goes away the next time it is absorbed.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)

local WildBrain = require(script.Parent.Parent.World.WildBrain)
local PlayerService = require(script.Parent.PlayerService)
local RosterService = require(script.Parent.RosterService)
local SimulationService = require(script.Parent.SimulationService)

local BOTS = Config.Bots
local TICK_RATE = Config.Net.TickRate
local CHECK_TICKS = 15

type Wild = { Contender: RosterService.Contender, SpawnTick: number }

local world = SimulationService.World
local generator = Random.new()
local creatures: { Wild } = {}

local WildService = {
	Priority = 60,
}

local function random(): number
	return generator:NextNumber()
end

local function between(range: { Min: number, Max: number }): number
	return range.Min + (range.Max - range.Min) * random()
end

local function freeName(): string
	local used: { [string]: boolean } = {}
	for _, contender in RosterService.Contenders do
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

-- Any skin that players unlock with their level: the others are trophies.
local function randomSkin(): number
	local skins: { number } = {}
	for index, skin in Config.Skins do
		if skin.Unlock.Kind == "Level" then
			table.insert(skins, index)
		end
	end
	return skins[math.floor(random() * #skins) + 1]
end

local function check()
	local players = PlayerService:Count()
	local wanted = math.clamp(BOTS.Total - players, 0, Config.Game.MaxPlayers - players)
	while #creatures < wanted do
		-- The first ones appear little by little, not all at once.
		local delay = random() * BOTS.RespawnSeconds.Min * TICK_RATE
		table.insert(creatures, {
			Contender = RosterService:Add(freeName(), 0, randomSkin()),
			SpawnTick = world.Tick + math.round(delay),
		})
	end
	for index = #creatures, 1, -1 do
		local creature = creatures[index]
		local owner = creature.Contender.Owner
		if world.Colonies[owner] == nil then
			if #creatures > wanted then
				table.remove(creatures, index)
				world:Forget(owner)
				RosterService:Remove(creature.Contender)
			elseif world.Tick >= creature.SpawnTick then
				world:AddColony(owner, math.round(between(BOTS.StartMass)))
				SimulationService.Pilots[owner] = WildBrain.new(world, owner, random) :: any
			end
		end
	end
end

function WildService.Init(_self: any)
	if not BOTS.Enabled then
		return
	end
	SimulationService.Ticked:Connect(function()
		if world.Tick % CHECK_TICKS == 1 then
			check()
		end
	end)
	SimulationService.ColonyLost:Connect(function(death: any)
		for _, creature in creatures do
			if creature.Contender.Owner == death.Colony.Owner then
				creature.SpawnTick = world.Tick + math.round(between(BOTS.RespawnSeconds) * TICK_RATE)
			end
		end
	end)
end

return WildService
