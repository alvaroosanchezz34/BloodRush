--!strict
--[[
	SimulationService
	The server clock and the arenas, one for each mode. On every tick it asks each pilot
	what its cells want to do, advances the arenas in which there is somebody and, every few
	ticks, sends each ready client a snapshot with the cells that it can see.

	All the arenas share the same tick, so a client keeps its clock when it changes. One with
	nobody in it stays as it was and costs nothing.

	Clients only send intents (InputCodec), so position, speed and mass can never be
	dictated from outside.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local InputCodec = require(Shared.Net.InputCodec)
local SnapshotCodec = require(Shared.Net.SnapshotCodec)
local Ground = require(Shared.Simulation.Ground)
local Sight = require(Shared.Simulation.Sight)
local RateLimiter = require(Shared.Util.RateLimiter)
local Signal = require(Shared.Util.Signal)
local Remotes = Shared.Remotes

local ArenaWorld = require(script.Parent.Parent.World.ArenaWorld)
local PlayerService = require(script.Parent.PlayerService)
local RosterService = require(script.Parent.RosterService)

local NET = Config.Net
local TICK_SECONDS = 1 / NET.TickRate

-- Whoever controls a colony: the inputs of a player or the brain of a wild cell. It
-- returns the place where to go and the actions for that tick.
export type Pilot = {
	Consume: (self: any, tick: number) -> (number, number, number),
	[any]: any,
}

export type Arena = {
	Index: number, -- in Config.Modes
	Ground: Ground.Ground,
	World: ArenaWorld.ArenaWorld,
	Pilots: { [number]: Pilot }, -- by owner
	Awake: boolean, -- there is some player in it
	King: number, -- owner that wears the crown; 0 when nobody does (see ContestService)
	Featured: number, -- owner that is watched by the players who are not playing
	-- The rounds change these three (see RoundService).
	Open: boolean, -- players can get in now
	Out: { [number]: boolean }, -- owners who cannot come back until the next round
	Refill: boolean, -- wild cells come back after being absorbed
}

local generator = Random.new()
local inputLimiter = RateLimiter.new(NET.RateLimits.PlayerInput.Rate, NET.RateLimits.PlayerInput.Burst)
local visible: { any } = {} -- cells for one client; reused for every one

local arenas: { Arena } = {}

local SimulationService = {
	Priority = 20,
	Arenas = arenas, -- in the order of Config.Modes
	Tick = 0,
	Woken = Signal.new(), -- (arena) somebody has arrived and it was empty
	Ticked = Signal.new(), -- (arena) it has advanced one tick
	ColonyLost = Signal.new(), -- (arena, death) see ArenaWorld
	SnapshotSent = Signal.new(), -- (arena) everybody in it has been told about this tick
}

for index in Config.Modes do
	local ground = Ground.new(index)
	arenas[index] = {
		Index = index,
		Ground = ground,
		World = ArenaWorld.new(ground, function()
			return generator:NextNumber()
		end),
		Pilots = {},
		Awake = false,
		King = 0,
		Featured = 0,
		Open = true,
		Out = {},
		Refill = true,
	}
end

-- The arena where a player or a contender is.
function SimulationService.Of(_self: any, session: PlayerService.Session): Arena
	return arenas[session.Contender.Arena]
end

local function onInput(player: Player, payload: unknown)
	if not inputLimiter:Allow(player) then
		return
	end
	local session = PlayerService.Sessions[player]
	local inputs = if session then session.Inputs else nil
	if inputs then
		local packet = InputCodec.decode(payload)
		if packet then
			inputs:Receive(packet)
		end
	end
end

local function step(arena: Arena, tick: number)
	local world, pilots = arena.World, arena.Pilots
	for owner, colony in world.Colonies do
		local pilot, intent = pilots[owner], colony.Intent
		if pilot then
			intent.X, intent.Z, intent.Actions = pilot:Consume(tick)
		end
	end
	world:Step(tick)
	for _, death in world:TakeDeaths() do
		pilots[death.Colony.Owner] = nil
		SimulationService.ColonyLost:Fire(arena, death)
	end
	SimulationService.Ticked:Fire(arena)
end

-- The cells of somebody of the same group. While they last, it is always the same one.
local function companionOf(arena: Arena, contender: RosterService.Contender): ArenaWorld.Colony?
	local companion: ArenaWorld.Colony? = nil
	if contender.Party > 0 then
		for owner, colony in arena.World.Colonies do
			local other = RosterService.Contenders[owner]
			if other and other.Party == contender.Party and (companion == nil or owner < companion.Owner) then
				companion = colony
			end
		end
	end
	return companion
end

local function sendSnapshot(arena: Arena, session: PlayerService.Session)
	local world, owner = arena.World, session.Contender.Owner
	local colony = world.Colonies[owner]
	-- Whoever is not playing watches somebody else.
	local followed = colony
		or companionOf(arena, session.Contender)
		or world.Colonies[session.Watching]
		or world.Colonies[arena.Featured]
	table.clear(visible)
	if followed then
		local x, z, viewHeight = Sight.of(followed.Pieces)
		if not colony then
			viewHeight = Sight.watching(viewHeight)
		end
		for _, cell in world.Cells do
			if cell.Owner ~= owner and Sight.covers(x, z, viewHeight, NET.SightMargin, cell :: any) then
				table.insert(visible, cell)
			end
		end
	end

	local lead = if session.Inputs then session.Inputs:TakeLead() else nil
	local own: any = if colony then { Body = colony, ShieldTicks = colony.ShieldTick - world.Tick } else nil
	local watched = if followed then followed.Owner else 0
	for _, packet in SnapshotCodec.encode(arena.Index, world.Tick, lead, watched, own, visible) do
		Remotes.Snapshot:FireClient(session.Player, packet)
	end
end

local function sendSnapshots()
	for _, session in PlayerService.Sessions do
		if session.Ready then
			sendSnapshot(SimulationService:Of(session), session)
		end
	end
	for _, arena in arenas do
		if arena.Awake then
			SimulationService.SnapshotSent:Fire(arena)
		end
	end
end

local function advance()
	local tick = SimulationService.Tick + 1
	SimulationService.Tick = tick
	for _, arena in arenas do
		arena.Awake = arena.Awake and PlayerService:Count(arena.Index) > 0
		if arena.Awake then
			step(arena, tick)
		end
	end
	if tick % NET.SnapshotInterval == 0 then
		sendSnapshots()
	end
end

function SimulationService.Init(self: any)
	Remotes.PlayerInput.OnServerEvent:Connect(onInput)
	PlayerService.SessionEntered:Connect(function(session: PlayerService.Session)
		local arena = self:Of(session)
		if not arena.Awake then
			arena.Awake = true
			arena.World.Tick = SimulationService.Tick
			SimulationService.Woken:Fire(arena)
		end
	end)
	PlayerService.SessionClosing:Connect(function(session: PlayerService.Session)
		inputLimiter:Forget(session.Player)
	end)
end

function SimulationService.Start(_self: any)
	local pending = 0 -- seconds not simulated yet
	RunService.Heartbeat:Connect(function(dt: number)
		-- After a long hitch the backlog is dropped instead of freezing the server further.
		pending = math.min(pending + dt, NET.MaxTicksPerFrame * TICK_SECONDS)
		while pending >= TICK_SECONDS do
			pending -= TICK_SECONDS
			advance()
		end
	end)
end

return SimulationService
