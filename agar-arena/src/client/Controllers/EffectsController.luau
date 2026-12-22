--!strict
--[[
	EffectsController
	Splashes, bursts and ripples for what matters: somebody is absorbed, a crystal breaks,
	the crown changes hands. They are made of a few discs that are used again and again.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local ArenaBlueprint = require(script.Parent.Parent.View.ArenaBlueprint)
local Canvas = require(script.Parent.Parent.View.Canvas)
local Marks = require(script.Parent.Parent.View.Marks)
local Shape = require(script.Parent.Parent.View.Shape)
local Wear = require(script.Parent.Parent.View.Wear)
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

-- The bursts that players can wear (Config.Bursts).
local MAX_BURST_SHAPES = 260
local BURST_LEVELS = 12
local MIN_MARK, MAX_MARK = 1.5, 12 -- studs
local SMALL_SHARE = 0.4 -- marks of the smallest burst, compared with those of a big one
local BIG_RADIUS = 30
local RING_SECONDS = 0.13 -- between two rings
local RIPPLE_CLARITY, RING_CLARITY = 0.7, 0.82 -- transparency at the beginning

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
	Clarity: number, -- transparency at the beginning
	Age: number, -- below 0 it has not started yet
	Life: number,
}

local folder = Instance.new("Folder")
folder.Name = "Effects"

local canvas = Canvas.new()
local drops: { Drop } = {}
local ripples: { Ripple } = {}
local nextDrop, nextRipple = 1, 1
local marks = Marks.new(folder, MAX_BURST_SHAPES, BURST_LEVELS, 0)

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

-- A circle that grows and fades on the floor. The ones of a burst are very clear, and start
-- `delay` seconds from now.
function EffectsController.Ripple(
	_self: any,
	x: number,
	z: number,
	from: number,
	to: number,
	color: Color3,
	delay: number?
)
	if not canvas:Shows(x, z, to) then
		return
	end
	local ripple = ripples[nextRipple]
	nextRipple = nextRipple % MAX_RIPPLES + 1
	ripple.X, ripple.Z = x, z
	ripple.From, ripple.To = from, to
	ripple.Color = color
	ripple.Clarity = if delay then RING_CLARITY else RIPPLE_CLARITY
	ripple.Age, ripple.Life = -(delay or 0), 0.6
end

-- One of the bursts of Config.Bursts, where a cell of `radius` was. `color` is its colour.
function EffectsController.Burst(self: any, index: number, x: number, z: number, radius: number, color: Color3)
	local burst = Config.Bursts[index]
	local reach = radius * burst.Reach
	if not canvas:Shows(x, z, reach) then
		return
	end
	local share = SMALL_SHARE + (1 - SMALL_SHARE) * math.min(radius / BIG_RADIUS, 1)
	local count = math.ceil(burst.Count * share * QualityController.Current.Particles)
	for order = 1, count do
		local angle = FULL_TURN * (order + 0.7 * math.random()) / count
		local start = radius * 0.4 * math.random()
		-- It slows down until it stops there.
		local speed = (reach * (0.55 + 0.45 * math.random()) - start) * Marks.DRAG
		marks:Add({
			Glyph = burst.Glyph,
			Color = if #burst.Colors > 0 then burst.Colors[order % #burst.Colors + 1] else color,
			X = x + start * math.cos(angle),
			Z = z + start * math.sin(angle),
			VX = speed * math.cos(angle),
			VZ = speed * math.sin(angle),
			Size = math.clamp(radius * burst.Size, MIN_MARK, MAX_MARK) * (0.75 + 0.5 * math.random()),
			Angle = 0.6 * (math.random() - 0.5),
			Spin = 2 * (math.random() - 0.5),
			Seconds = burst.Seconds * (0.8 + 0.4 * math.random()),
		})
	end
	for order, ringColor in burst.Rings do
		self:Ripple(x, z, radius * 0.5, math.max(reach, radius + 4), ringColor, (order - 1) * RING_SECONDS)
	end
end

local function colorOf(cell: WorldController.Cell): Color3
	return Wear.tint(cell.Contender)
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
	local burst = if eater then eater.Contender.Outfit.Burst else 0
	if burst > 0 then
		EffectsController:Burst(burst, prey.X, prey.Z, prey.Radius, colorOf(prey))
	else
		EffectsController:Splash(prey.X, prey.Z, prey.Radius, colorOf(prey), 8 + prey.Radius / 2)
	end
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
			Clarity = 1,
			Age = 0,
			Life = 0,
		}
	end
	WorldController.Entered:Connect(function()
		marks:Clear(canvas)
	end)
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
			elseif progress >= 0 then
				local eased = 1 - (1 - progress) ^ 2
				local radius = ripple.From + (ripple.To - ripple.From) * eased
				ripple.Shape:Paint(ripple.Color, ripple.Clarity + (1 - ripple.Clarity) * progress)
				ripple.Shape:Disc(canvas, RIPPLE_HEIGHT, ripple.X, ripple.Z, radius, QualityController.Current.Discs)
			end
		end
	end
end

function EffectsController.Update(_self: any, dt: number)
	canvas:Begin(CameraController)
	updateDrops(dt, CellViewController.Top)
	marks:Draw(canvas, dt, CellViewController.Top + canvas.Step)
	updateRipples(dt)
	canvas:Flush()
end

return EffectsController
