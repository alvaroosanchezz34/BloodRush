--!strict
--[[
	FoodController
	The food as this client sees it.

	Bites wait until the screen reaches the moment in which they happened, because the
	other cells are drawn slightly in the past. The player's own bites are anticipated: a
	pellet goes away as soon as the predicted cell is over it, and comes back if the server
	does not confirm it. This is only about what is seen; the mass comes from the server.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local FoodCodec = require(Shared.Net.FoodCodec)
local CellMath = require(Shared.Simulation.CellMath)
local FoodField = require(Shared.Simulation.FoodField)
local Signal = require(Shared.Util.Signal)

local WorldController = require(script.Parent.WorldController)

-- How late a confirmation can be before a pellet comes back, in ticks. It leaves time to
-- send a lost message again.
local CONFIRMATION_TICKS = 20

local field = FoodField.new()
local waiting: { { Tick: number, Bites: { FoodCodec.Bite } } } = {} -- oldest first
local anticipated: { [number]: number } = {} -- by pellet: tick in which the server should give it
local covered: { number } = {} -- reused in every search
local checkedTick = 0

local FoodController = {
	Priority = 25,
	Field = field,
	Arrived = false, -- the server has sent the food
	PelletEaten = Signal.new(), -- (pellet, cell?) it leaves its place, still in Field.X and Field.Z
	PelletPlaced = Signal.new(), -- (pellet) it is in a new place, or back in the old one
}

local function onWorldEvent(kind: string, payload: any)
	if kind == "Food" then
		FoodCodec.decodeFood(payload, field)
		FoodController.Arrived = true
	elseif kind == "Bites" then
		local tick, bites = FoodCodec.decodeBites(payload)
		-- They are from the ticks since the previous snapshot. It is better to show them a
		-- little early than late, when the pellet would already be hidden under the cell.
		table.insert(waiting, { Tick = tick - Config.Net.SnapshotInterval, Bites = bites })
	end
end

local function eat(pellet: number, cell: WorldController.Cell?)
	field:Remove(pellet)
	FoodController.PelletEaten:Fire(pellet, cell)
end

local function place(pellet: number, x: number, z: number)
	anticipated[pellet] = nil
	field:Place(pellet, x, z)
	FoodController.PelletPlaced:Fire(pellet)
end

local function applyBites(now: number)
	local group = waiting[1]
	while group and group.Tick <= now do
		table.remove(waiting, 1)
		for _, bite in group.Bites do
			if field:Has(bite.Pellet) then
				eat(bite.Pellet, WorldController.Cells[bite.CellId])
			end
			place(bite.Pellet, bite.X, bite.Z)
		end
		group = waiting[1]
	end
end

-- On every tick, the same search that the server will do on the next one.
local function anticipateBites()
	local own, prediction = WorldController.Own, WorldController.Prediction
	if own == nil or prediction:Tick() == checkedTick then
		return
	end
	checkedTick = prediction:Tick()
	local x, z = prediction:Newest()
	for index = 1, field:Find(x, z, CellMath.radius(prediction.Mass), covered) do
		anticipated[covered[index]] = checkedTick + 1
		eat(covered[index], own)
	end
end

local function restoreUnconfirmed(now: number)
	for pellet, tick in anticipated do
		if now > tick + CONFIRMATION_TICKS then
			place(pellet, field.X[pellet], field.Z[pellet])
		end
	end
end

function FoodController.Init(_self: any)
	Shared.Remotes.WorldEvent.OnClientEvent:Connect(onWorldEvent)
end

function FoodController.Update(_self: any, _dt: number)
	local now = WorldController.DrawTick
	applyBites(now)
	anticipateBites()
	restoreUnconfirmed(now)
end

return FoodController
