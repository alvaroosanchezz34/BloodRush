--!strict
--[[
	SimulationService
	The server clock. On every tick it asks each pilot what its cells want to do, advances
	the world and, every few ticks, sends each ready client a snapshot with the cells that
	it can see.

	Clients only send intents (InputCodec), so position, speed and mass can never be
	dictated from outside.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local InputCodec = require(Shared.Net.InputCodec)
local SnapshotCodec = require(Shared.Net.SnapshotCodec)
local Sight = require(Shared.Simulation.Sight)
local RateLimiter = require(Shared.Util.RateLimiter)
local Signal = require(Shared.Util.Signal)
local Remotes = Shared.Remotes

local ArenaWorld = require(script.Parent.Parent.World.ArenaWorld)
local PlayerService = require(script.Parent.PlayerService)

local NET = Config.Net
local TICK_SECONDS = 1 / NET.TickRate

-- Whoever controls a colony: the inputs of a player or the brain of a wild cell. It
-- returns the place where to go and the actions for that tick.
export type Pilot = {
	Consume: (self: any, tick: number) -> (number, number, number),
	[any]: any,
}

local generator = Random.new()
local world = ArenaWorld.new(function()
	return generator:NextNumber()
end)
local pilots: { [number]: Pilot } = {} -- by owner
local inputLimiter = RateLimiter.new(NET.RateLimits.PlayerInput.Rate, NET.RateLimits.PlayerInput.Burst)
local visible: { any } = {} -- cells for one client; reused for every one

local SimulationService = {
	Priority = 20,
	World = world,
	Pilots = pilots,
	Featured = 0, -- owner that is watched by the players who are not playing
	Ticked = Signal.new(), -- the world has advanced one tick
	ColonyLost = Signal.new(), -- (death) see ArenaWorld
	SnapshotSent = Signal.new(), -- every client has been told about World.Tick
}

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

local function step()
	local tick = world.Tick + 1
	for owner, colony in world.Colonies do
		local pilot, intent = pilots[owner], colony.Intent
		if pilot then
			intent.X, intent.Z, intent.Actions = pilot:Consume(tick)
		end
	end
	world:Step()
	for _, death in world:TakeDeaths() do
		pilots[death.Colony.Owner] = nil
		SimulationService.ColonyLost:Fire(death)
	end
	SimulationService.Ticked:Fire()
end

local function sendSnapshot(session: PlayerService.Session)
	local owner = session.Contender.Owner
	local colony = world.Colonies[owner]
	local followed = colony or world.Colonies[session.Watching] or world.Colonies[SimulationService.Featured]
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
	for _, packet in SnapshotCodec.encode(world.Tick, lead, if followed then followed.Owner else 0, own, visible) do
		Remotes.Snapshot:FireClient(session.Player, packet)
	end
end

function SimulationService.Init(_self: any)
	Remotes.PlayerInput.OnServerEvent:Connect(onInput)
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
			step()
			if world.Tick % NET.SnapshotInterval == 0 then
				for _, session in PlayerService.Sessions do
					if session.Ready then
						sendSnapshot(session)
					end
				end
				SimulationService.SnapshotSent:Fire()
			end
		end
	end)
end

return SimulationService
