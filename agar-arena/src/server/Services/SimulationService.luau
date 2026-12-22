--!strict
--[[
	SimulationService
	The server clock. On every tick it takes one input per player, advances the world and,
	every few ticks, sends each ready client a snapshot of the result.

	Clients only send directions (InputCodec), so position, speed and mass can never be
	dictated from outside.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local InputCodec = require(Shared.Net.InputCodec)
local SnapshotCodec = require(Shared.Net.SnapshotCodec)
local RateLimiter = require(Shared.Util.RateLimiter)
local Signal = require(Shared.Util.Signal)
local Remotes = Shared.Remotes

local ArenaWorld = require(script.Parent.Parent.World.ArenaWorld)
local PlayerService = require(script.Parent.PlayerService)

local NET = Config.Net
local TICK_SECONDS = 1 / NET.TickRate

local generator = Random.new()
local world = ArenaWorld.new(function()
	return generator:NextNumber()
end)
local inputLimiter = RateLimiter.new(NET.RateLimits.PlayerInput.Rate, NET.RateLimits.PlayerInput.Burst)

local SimulationService = {
	Priority = 20,
	World = world,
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
	for _, session in PlayerService.Sessions do
		local cell, inputs = session.Cell, session.Inputs
		if cell and inputs then
			cell.InputX, cell.InputZ = inputs:Consume(world.Tick + 1)
		end
	end
	world:Step(TICK_SECONDS)
end

local function broadcast()
	for player, session in PlayerService.Sessions do
		if session.Ready then
			local lead = if session.Inputs then session.Inputs:TakeLead() else nil
			local packet = SnapshotCodec.encode(world.Tick, lead, session.Cell, world.Cells :: { any })
			Remotes.Snapshot:FireClient(player, packet)
		end
	end
	SimulationService.SnapshotSent:Fire()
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
				broadcast()
			end
		end
	end)
end

return SimulationService
