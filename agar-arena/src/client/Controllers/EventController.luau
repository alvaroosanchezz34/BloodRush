--!strict
--[[
	EventController
	Everything that happens in the arena, at the moment in which it has to be seen.

	The server tells it a little before the screen gets there, because the other cells are
	drawn slightly in the past: each event waits for its tick. What happens to the player's
	own cells is shown at once. It also keeps the food and the crystals, which only change
	because of these events, or all at once when the player goes to another arena and when a
	round starts.

	Every signal gives the event, with the fields that are listed in EventCodec. "Absorb" has
	two more: Cell, the one that has disappeared, and Eater. Any of them can be nil when it
	is not on this screen.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local ArenaCodec = require(Shared.Net.ArenaCodec)
local EventCodec = require(Shared.Net.EventCodec)
local Choices = require(Shared.Progress.Choices)
local CellId = require(Shared.Simulation.CellId)
local Crystals = require(Shared.Simulation.Crystals)
local FoodField = require(Shared.Simulation.FoodField)
local Signal = require(Shared.Util.Signal)

local onWorldEvent = require(script.Parent.Parent.Netcode.onWorldEvent)
local WorldController = require(script.Parent.WorldController)

type Event = EventCodec.Event

local food = FoodField.new()
local crystals = Crystals.new()
local waiting: { Event } = {} -- the oldest first

local EventController = {
	Priority = 22,
	Ready = false, -- the server has sent the arena
	Food = food,
	Crystals = crystals,
	Replaced = Signal.new(), -- the food and the crystals are others: all of them have changed
	Bite = Signal.new(),
	Eaten = Signal.new(),
	Throw = Signal.new(),
	Absorb = Signal.new(),
	Break = Signal.new(), -- the crystal can still be read from Crystals
	Grow = Signal.new(),
	Push = Signal.new(),
}

-- Changes the state and then tells the rest of the client.
local function release(event: Event)
	if event.Kind == "Absorb" then
		event.Cell = WorldController:Find(event.CellId)
		event.Eater = WorldController.Cells[event.By]
		WorldController:Remove(event.CellId, event.Tick)
	elseif event.Kind == "Break" then
		crystals:Break(event.Crystal)
	elseif event.Kind == "Grow" then
		crystals:Place(event.Crystal, event.X, event.Z)
	elseif event.Kind == "Push" then
		crystals:Push(event.Crystal, event.Tick, event.X, event.Z)
	end
	(EventController :: any)[event.Kind]:Fire(event)
end

-- Two cells of this player have joined. The prediction has already said so.
local function isKnown(event: Event): boolean
	return event.Kind == "Absorb" and WorldController:IsMine(event.CellId) and WorldController:IsMine(event.By)
end

-- True for what the player would notice late if it waited.
local function isUrgent(event: Event): boolean
	if event.Kind == "Absorb" then
		return WorldController:IsMine(event.CellId) or WorldController:IsMine(event.By)
	elseif event.Kind == "Break" or event.Kind == "Throw" then
		return WorldController:IsMine(event.CellId)
	end
	return false
end

function EventController.Init(_self: any)
	WorldController.Entered:Connect(function()
		table.clear(waiting)
		food:Clear()
		crystals:Clear()
		EventController.Ready = false
		EventController.Replaced:Fire()
	end)
	onWorldEvent("Arena", function(packet: buffer)
		table.clear(waiting) -- the arena already includes it
		ArenaCodec.decode(packet, food, crystals)
		EventController.Ready = true
		EventController.Replaced:Fire()
	end)
	onWorldEvent("Events", function(packet: buffer)
		if not EventController.Ready then
			return
		end
		for _, event in EventCodec.decode(packet) do
			if isUrgent(event) then
				if not isKnown(event) then
					release(event)
				end
			else
				table.insert(waiting, event)
			end
		end
	end)
	WorldController.OwnJoined:Connect(function(slot: number, intoSlot: number)
		local me = WorldController.Me :: Choices.Contender
		release({
			Kind = "Absorb",
			Tick = WorldController.Prediction:Tick(),
			CellId = CellId.of(me.Owner, slot),
			By = CellId.of(me.Owner, intoSlot),
		})
	end)
end

function EventController.Update(_self: any, _dt: number)
	local now = WorldController.DrawTick
	local count = 0
	for _, event in waiting do
		if event.Tick > now then
			break
		end
		count += 1
	end
	if count > 0 then
		local due = table.move(waiting, 1, count, 1, {})
		table.move(waiting, count + 1, #waiting + count, 1)
		for _, event in due do
			release(event)
		end
	end
end

return EventController
