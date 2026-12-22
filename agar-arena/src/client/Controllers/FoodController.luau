--!strict
--[[
	FoodController
	The food and the thrown mass as this client sees them.

	What the player does is anticipated: a pellet goes away as soon as a predicted cell is
	over it, and the mass that they throw flies at once. If the server does not confirm it,
	it is undone. This is only about what is seen; the mass comes from the server.

	When the border closes in, the food that it leaves outside goes away. The server does the
	same with its own and does not tell anybody (see ArenaWorld).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local EventCodec = require(Shared.Net.EventCodec)
local CellId = require(Shared.Simulation.CellId)
local Signal = require(Shared.Util.Signal)

local EventController = require(script.Parent.EventController)
local WorldController = require(script.Parent.WorldController)

type Event = EventCodec.Event

-- Thrown mass on its way.
export type Flight = {
	Pellet: number?, -- nil until the server says which one it is
	Tick: number, -- when it was thrown
	CellId: number, -- 0 when nobody has thrown it
	Crystal: number, -- where it ends, or 0
	FromX: number,
	FromZ: number,
	X: number, -- destination
	Z: number,
	Age: number, -- seconds
}

local FLIGHT_SECONDS = Config.Cell.Throw.FlightTicks / Config.Net.TickRate

-- How late a confirmation can be before something is undone, in ticks. It leaves time to
-- send a lost message again.
local CONFIRMATION_TICKS = 20

local TRIM_TICKS = 10 -- between two looks at what the border has passed over

local field = EventController.Food
local flights: { Flight } = {}
local changedTicks: { [number]: number } = {} -- by pellet: when it was thrown for the last time
local anticipated: { [number]: number } = {} -- by pellet: tick in which the server should give it
-- By pellet: it was anticipated and the server did not give it. It is probably at the very
-- edge of a cell, where it would appear and disappear all the time.
local doubtful: { [number]: boolean } = {}
local covered: { number } = {} -- reused in every search
local checkedTick = 0
local trimmedTick = 0

local FoodController = {
	Priority = 25,
	FLIGHT_SECONDS = FLIGHT_SECONDS,
	Field = field,
	Flights = flights,
	PelletEaten = Signal.new(), -- (pellet, x, z, cell?) it leaves its place
	PelletPlaced = Signal.new(), -- (pellet, landed) it is in a new place, or back in the old one
	Cleared = Signal.new(), -- nothing of what was there has to be drawn any more
	FlightStarted = Signal.new(), -- (flight)
	FlightEnded = Signal.new(), -- (flight) it has landed, or somebody has eaten it
}

local function eat(pellet: number, cell: WorldController.Cell?)
	field:Remove(pellet)
	FoodController.PelletEaten:Fire(pellet, field.X[pellet], field.Z[pellet], cell)
end

local function place(pellet: number, x: number, z: number, landed: boolean)
	anticipated[pellet] = nil
	doubtful[pellet] = nil
	field:Place(pellet, x, z)
	FoodController.PelletPlaced:Fire(pellet, landed)
end

-- Position of a flight, from 0 to 1. It slows down as it arrives.
function FoodController.Progress(_self: any, flight: Flight): number
	local rest = 1 - math.min(flight.Age / FLIGHT_SECONDS, 1)
	return 1 - rest * rest
end

local function onBite(event: Event)
	if field:Has(event.Pellet) then
		eat(event.Pellet, WorldController.Cells[event.CellId])
	end
	place(event.Pellet, event.X, event.Z, false)
end

local function endFlight(index: number)
	local flight = flights[index]
	table.remove(flights, index)
	FoodController.FlightEnded:Fire(flight)
end

local function onEaten(event: Event)
	local pellet = event.Pellet
	if event.Tick < (changedTicks[pellet] or 0) then
		return -- it was about another one with the same number
	end
	anticipated[pellet] = nil
	if field:Has(pellet) then
		eat(pellet, WorldController.Cells[event.CellId])
		return
	end
	for index, flight in flights do
		if flight.Pellet == pellet then
			local progress = FoodController:Progress(flight)
			endFlight(index)
			FoodController.PelletEaten:Fire(
				pellet,
				flight.FromX + (flight.X - flight.FromX) * progress,
				flight.FromZ + (flight.Z - flight.FromZ) * progress,
				WorldController.Cells[event.CellId]
			)
			return
		end
	end
end

local function onThrow(event: Event)
	local pellet = event.Pellet
	changedTicks[pellet] = event.Tick
	anticipated[pellet] = nil
	if field:Has(pellet) then
		eat(pellet, nil) -- the oldest one gives its place to this one
	end
	if WorldController:IsMine(event.CellId) then
		for _, flight in flights do
			if flight.Pellet == nil and flight.CellId == event.CellId and flight.Tick == event.Tick then
				flight.Pellet = pellet
				flight.Crystal = event.Crystal
				flight.X, flight.Z = event.X, event.Z
				return
			end
		end
	end
	local flight: Flight = {
		Pellet = pellet,
		Tick = event.Tick,
		CellId = event.CellId,
		Crystal = event.Crystal,
		FromX = event.FromX,
		FromZ = event.FromZ,
		X = event.X,
		Z = event.Z,
		Age = math.max(WorldController.DrawTick - event.Tick, 0) / Config.Net.TickRate,
	}
	table.insert(flights, flight)
	FoodController.FlightStarted:Fire(flight)
end

local function onOwnThrown(slot: number, fromX: number, fromZ: number, x: number, z: number)
	local me = WorldController.Me
	if me then
		local flight: Flight = {
			Pellet = nil,
			Tick = WorldController.Prediction:Tick(),
			CellId = CellId.of(me.Owner, slot),
			Crystal = 0,
			FromX = fromX,
			FromZ = fromZ,
			X = x,
			Z = z,
			Age = 0,
		}
		table.insert(flights, flight)
		FoodController.FlightStarted:Fire(flight)
	end
end

local function updateFlights(dt: number)
	for index = #flights, 1, -1 do
		local flight = flights[index]
		flight.Age += dt
		local pellet = flight.Pellet
		if flight.Age >= FLIGHT_SECONDS then
			if pellet then
				endFlight(index)
				if flight.Crystal == 0 then
					place(pellet, flight.X, flight.Z, true)
				end
			elseif flight.Age >= FLIGHT_SECONDS + CONFIRMATION_TICKS / Config.Net.TickRate then
				endFlight(index) -- the server has not thrown it
			end
		end
	end
end

-- On every tick, the same search that the server will do when it gets there.
local function anticipateBites()
	local prediction = WorldController.Prediction
	if not WorldController.Playing or prediction:Tick() == checkedTick then
		return
	end
	checkedTick = prediction:Tick()
	for _, piece in prediction:Newest().Pieces do
		for index = 1, field:Find(piece.X, piece.Z, piece.Radius, covered) do
			local pellet = covered[index]
			if not doubtful[pellet] then
				anticipated[pellet] = checkedTick
				eat(pellet, WorldController.OwnCells[piece.Slot])
			end
		end
	end
end

local function restoreUnconfirmed(now: number)
	for pellet, tick in anticipated do
		if now > tick + CONFIRMATION_TICKS then
			place(pellet, field.X[pellet], field.Z[pellet], false)
			doubtful[pellet] = true
		end
	end
end

local function trim(now: number)
	local ground = WorldController.Ground
	if now > trimmedTick + TRIM_TICKS then
		trimmedTick = now
		local radius = ground:RadiusAt(now)
		if radius < ground.Rules.Radius then
			field:Trim(radius, function(pellet: number)
				eat(pellet)
			end)
		end
	end
end

function FoodController.Init(_self: any)
	EventController.Replaced:Connect(function()
		for _, known in { flights, changedTicks, anticipated, doubtful } :: { any } do
			table.clear(known)
		end
		FoodController.Cleared:Fire()
	end)
	EventController.Bite:Connect(onBite)
	EventController.Eaten:Connect(onEaten)
	EventController.Throw:Connect(onThrow)
	WorldController.OwnThrown:Connect(onOwnThrown)
end

function FoodController.Update(_self: any, dt: number)
	updateFlights(dt)
	anticipateBites()
	restoreUnconfirmed(WorldController.DrawTick)
	trim(WorldController.DrawTick)
end

return FoodController
