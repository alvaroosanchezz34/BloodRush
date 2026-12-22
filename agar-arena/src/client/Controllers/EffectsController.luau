--!strict
--[[
	EffectsController
	Splashes and ripples for what matters: somebody is absorbed, a crystal breaks, the crown
	changes hands. They are made of a few discs that are used again and again.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local ArenaBlueprint = require(script.Parent.Parent.View.ArenaBlueprint)
local Canvas = require(script.Parent.Parent.View.Canvas)
local Shape = require(script.Parent.Parent.View.Shape)
local CameraController = require(script.Parent.CameraController)
local CellViewController = require(script.Parent.CellViewController)
local EventController = require(script.Parent.EventController)
local FoodController = require(script.Parent.FoodController)
local QualityController = require(script.Parent.QualityController)
local RankingController = require(script.Parent.RankingController)
local WorldController = require(script.Parent.WorldController)

local THEME = Config.Theme
local MAX_DROPS = 160
local MAX_RIPPLES = 10
local DRAG = 4.5 -- 1 / seconds
local RIPPLE_HEIGHT = ArenaBlueprint.LEVEL / 2 -- between the food and the halos
local FULL_TURN = 2 * math.pi

type Drop = {
	Shape: Shape.Shape,
	X: number,
	Z: number,
	VX: number,
	VZ: number,
	Radius: number,
	Age: number,
	Life: number, -- seconds; 0 when it is not being used
}
type Ripple = {
	Shape: Shape.Shape,
	Color: Color3,
	X: number,
	Z: number,
	From: number, -- radius
	To: number,
	Age: number,
	Life: number,
}

local folder = Instance.new("Folder")
folder.Name = "Effects"

local canvas = Canvas.new()
local drops: { Drop } = {}
local ripples: { Ripple } = {}
local nextDrop, nextRipple = 1, 1

local EffectsController = {
	Priority = 48,
}

-- Throws drops in every direction from the edge of a circle. `size` is its radius.
function EffectsController.Splash(_self: any, x: number, z: number, size: number, color: Color3, count: number)
	if not canvas:Shows(x, z, size * 3) then
		return
	end
	for index = 1, math.ceil(count * QualityController.Current.Particles) do
		local drop = drops[nextDrop]
		if drop.Life > 0 then
			return -- all of them are flying
		end
		nextDrop = nextDrop % MAX_DROPS + 1
		local angle = FULL_TURN * (index + math.random()) / count
		local speed = (size * 2.2 + 18) * (0.6 + 0.8 * math.random())
		drop.X, drop.Z = x + size * 0.6 * math.cos(angle), z + size * 0.6 * math.sin(angle)
		drop.VX, drop.VZ = speed * DRAG / 3 * math.cos(angle), speed * DRAG / 3 * math.sin(angle)
		drop.Radius = (0.5 + size * 0.07) * (0.6 + 0.8 * math.random())
		drop.Age = 0
		drop.Life = 0.45 + 0.35 * math.random()
		drop.Shape:Paint(color)
	end
end

-- A circle that grows and fades on the floor.
function EffectsController.Ripple(_self: any, x: number, z: number, from: number, to: number, color: Color3)
	if not canvas:Shows(x, z, to) then
		return
	end
	local ripple = ripples[nextRipple]
	nextRipple = nextRipple % MAX_RIPPLES + 1
	ripple.X, ripple.Z = x, z
	ripple.From, ripple.To = from, to
	ripple.Color = color
	ripple.Age, ripple.Life = 0, 0.6
end

local function colorOf(cell: WorldController.Cell): Color3
	return THEME.Cells[cell.Contender.ColorIndex]
end

local function onAbsorb(event: any)
	local prey: WorldController.Cell?, eater: WorldController.Cell? = event.Cell, event.Eater
	if prey == nil then
		return
	end
	if eater and eater.Owner == prey.Owner then
		EffectsController:Ripple(eater.X, eater.Z, eater.Radius, eater.Radius * 1.5, colorOf(prey))
		return
	end
	EffectsController:Splash(prey.X, prey.Z, prey.Radius, colorOf(prey), 8 + prey.Radius / 2)
	if eater then
		EffectsController:Ripple(eater.X, eater.Z, eater.Radius, eater.Radius * 1.6 + 6, colorOf(eater))
	end
	if prey.IsOwn then
		CameraController:Shake(1.2)
	end
end

local function onBreak(event: any)
	local x, z = EventController.Crystals:At(event.Crystal, event.Tick)
	local radius = Config.Hazards.Crystals.Radius
	EffectsController:Splash(x, z, radius, THEME.Crystal.Outer, 16)
	EffectsController:Splash(x, z, radius * 0.6, THEME.Crystal.Inner, 10)
	EffectsController:Ripple(x, z, radius, radius * 4, THEME.Crystal.Outer)
	if WorldController:IsMine(event.CellId) then
		CameraController:Shake(2.2)
	end
end

local function onKingChanged(king: number)
	for _, cell in WorldController.Cells do
		if cell.Owner == king then
			EffectsController:Splash(cell.X, cell.Z, cell.Radius, THEME.Crown, 12)
		end
	end
end

function EffectsController.Init(_self: any)
	folder.Parent = Workspace
	for index = 1, MAX_DROPS do
		drops[index] = {
			Shape = Shape.new(folder, "Drop", true, true),
			X = 0,
			Z = 0,
			VX = 0,
			VZ = 0,
			Radius = 1,
			Age = 0,
			Life = 0,
		}
	end
	for index = 1, MAX_RIPPLES do
		ripples[index] = {
			Shape = Shape.new(folder, "Ripple", true),
			Color = THEME.Ui.Text,
			X = 0,
			Z = 0,
			From = 0,
			To = 0,
			Age = 0,
			Life = 0,
		}
	end
	EventController.Absorb:Connect(onAbsorb)
	EventController.Break:Connect(onBreak)
	EventController.Grow:Connect(function(event: any)
		local radius = Config.Hazards.Crystals.Radius
		EffectsController:Ripple(event.X, event.Z, radius * 0.5, radius * 2.4, THEME.Crystal.Outer)
	end)
	FoodController.FlightEnded:Connect(function(flight: FoodController.Flight)
		if flight.Crystal ~= 0 then
			EffectsController:Splash(flight.X, flight.Z, 2, THEME.Crystal.Outer, 6)
		end
	end)
	WorldController.CellAdded:Connect(function(cell: WorldController.Cell)
		if cell.Shielded then
			EffectsController:Ripple(cell.X, cell.Z, cell.Radius, cell.Radius * 5 + 10, colorOf(cell))
		end
	end)
	RankingController.KingChanged:Connect(onKingChanged)
end

local function updateDrops(dt: number, height: number)
	local slow = math.exp(-DRAG * dt)
	for _, drop in drops do
		if drop.Life > 0 then
			drop.Age += dt
			local rest = 1 - drop.Age / drop.Life
			if rest <= 0 then
				drop.Life = 0
				drop.Shape:Hide(canvas)
			else
				drop.X += drop.VX * dt
				drop.Z += drop.VZ * dt
				drop.VX *= slow
				drop.VZ *= slow
				drop.Shape:Disc(canvas, height, drop.X, drop.Z, drop.Radius * rest)
			end
		end
	end
end

local function updateRipples(dt: number)
	for _, ripple in ripples do
		if ripple.Life > 0 then
			ripple.Age += dt
			local progress = ripple.Age / ripple.Life
			if progress >= 1 then
				ripple.Life = 0
				ripple.Shape:Hide(canvas)
			else
				local eased = 1 - (1 - progress) ^ 2
				local radius = ripple.From + (ripple.To - ripple.From) * eased
				ripple.Shape:Paint(ripple.Color, 0.7 + 0.3 * progress)
				ripple.Shape:Disc(canvas, RIPPLE_HEIGHT, ripple.X, ripple.Z, radius, QualityController.Current.Discs)
			end
		end
	end
end

function EffectsController.Update(_self: any, dt: number)
	canvas:Begin(CameraController)
	updateDrops(dt, CellViewController.Top)
	updateRipples(dt)
	canvas:Flush()
end

return EffectsController
