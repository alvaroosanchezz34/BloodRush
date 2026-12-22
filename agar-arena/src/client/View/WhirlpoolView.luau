--!strict
--[[
	WhirlpoolView
	A whirlpool on the floor of the arena: water that gets darker towards the eye, three
	arms that turn and drops that follow the current. The drops move at the speed at which
	a cell would be dragged, so its strength can be seen from the outside.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local ArenaBlueprint = require(script.Parent.ArenaBlueprint)
local Canvas = require(script.Parent.Canvas)
local Shape = require(script.Parent.Shape)

local WHIRLPOOLS = Config.Hazards.Whirlpools
local COLORS = Config.Theme.Whirlpool
local RADIUS = WHIRLPOOLS.Radius
local LOWEST = ArenaBlueprint.WHIRLPOOL_LEVEL * ArenaBlueprint.LEVEL
local LEVEL = ArenaBlueprint.LEVEL

local WATERS = 4 -- circles of water around the eye
local ARMS = 3
local ARM_PIECES = 14
local INNER, OUTER = 0.14, 0.94 -- where the arms begin and end, as fractions of the radius
local TWIST = 1.15 -- radians that the current turns each time that the distance halves
local TURN_SPEED = 0.55 -- radians per second
local DROPS = 9
local DROP_SECONDS = 5 -- from the edge to the eye

local WhirlpoolView = {}
WhirlpoolView.__index = WhirlpoolView

export type WhirlpoolView = typeof(setmetatable(
	{} :: {
		_waters: { Shape.Shape },
		_eye: Shape.Shape,
		_arms: { Shape.Shape },
		_drops: { Shape.Shape },
		_visible: boolean,
	},
	WhirlpoolView
))

function WhirlpoolView.new(parent: Instance): WhirlpoolView
	local waters: { Shape.Shape } = {}
	for index = 1, WATERS do
		waters[index] = Shape.new(parent, "Water", true)
		waters[index]:Paint(COLORS.Edge:Lerp(COLORS.Eye, (index - 1) / WATERS), 0.45)
	end
	local eye = Shape.new(parent, "Eye", true)
	eye:Paint(COLORS.Eye)
	local arms: { Shape.Shape } = {}
	for _ = 1, ARMS do
		for piece = 1, ARM_PIECES do
			local shape = Shape.new(parent, "Arm", false, true)
			shape:Paint(COLORS.ArmTip:Lerp(COLORS.Arm, (piece - 1) / (ARM_PIECES - 1)), 0.45)
			table.insert(arms, shape)
		end
	end
	local drops: { Shape.Shape } = {}
	for index = 1, DROPS do
		drops[index] = Shape.new(parent, "Drop", true, true)
		drops[index]:Paint(COLORS.Arm:Lerp(Color3.new(1, 1, 1), 0.45), 0.3)
	end
	return setmetatable({ _waters = waters, _eye = eye, _arms = arms, _drops = drops, _visible = false }, WhirlpoolView)
end

-- How much the current has turned when it gets to a fraction of the radius.
local function twist(fraction: number): number
	return -TWIST * math.log(1 / fraction, 2)
end

function WhirlpoolView._drawArms(self: WhirlpoolView, canvas: Canvas.Canvas, x: number, z: number, time: number)
	local height = LOWEST + (WATERS + 1) * LEVEL
	local index = 0
	for arm = 1, ARMS do
		local start = 2 * math.pi * arm / ARMS - time * TURN_SPEED
		for piece = 1, ARM_PIECES do
			index += 1
			-- Each piece goes from one point of the spiral to the next one.
			local from = OUTER * (INNER / OUTER) ^ ((piece - 1) / ARM_PIECES)
			local to = OUTER * (INNER / OUTER) ^ (piece / ARM_PIECES)
			local fromAngle, toAngle = start + twist(from), start + twist(to)
			local fromX, fromZ = from * math.cos(fromAngle), from * math.sin(fromAngle)
			local toX, toZ = to * math.cos(toAngle), to * math.sin(toAngle)
			local dx, dz = toX - fromX, toZ - fromZ
			local length = math.sqrt(dx * dx + dz * dz)
			self._arms[index]:Box(
				canvas,
				height + (index % 2) * LEVEL / 2,
				x + (fromX + toX) / 2 * RADIUS,
				z + (fromZ + toZ) / 2 * RADIUS,
				(0.012 + 0.03 * from) * RADIUS,
				length * 1.06 * RADIUS,
				math.atan2(dz, dx) + math.pi / 2
			)
		end
	end
end

function WhirlpoolView._drawDrops(self: WhirlpoolView, canvas: Canvas.Canvas, x: number, z: number, time: number)
	local height = LOWEST + (WATERS + 2) * LEVEL
	for index, drop in self._drops do
		local progress = (time / DROP_SECONDS + index / DROPS) % 1
		-- Slow at the edge and fast near the eye, like the pull.
		local fraction = math.max(1 - progress ^ 0.6 * 0.9, 0.05)
		local angle = index * 2.4 + twist(fraction) - time * TURN_SPEED
		local size = 0.9 * math.min(progress * 6, (1 - progress) * 5, 1)
		drop:Disc(
			canvas,
			height,
			x + fraction * RADIUS * math.cos(angle),
			z + fraction * RADIUS * math.sin(angle),
			math.max(size, 0.03)
		)
	end
end

function WhirlpoolView.Hide(self: WhirlpoolView, canvas: Canvas.Canvas)
	self._visible = false
	self._eye:Hide(canvas)
	for _, shapes in { self._waters, self._arms, self._drops } do
		for _, shape in shapes do
			shape:Hide(canvas)
		end
	end
end

function WhirlpoolView.Draw(
	self: WhirlpoolView,
	canvas: Canvas.Canvas,
	x: number,
	z: number,
	time: number,
	discs: number
)
	if not canvas:Shows(x, z, RADIUS) then
		if self._visible then
			self:Hide(canvas)
		end
		return
	end
	self._visible = true
	for index, water in self._waters do
		local size = 1 - (index - 1) * 0.21
		local breath = 1 + 0.012 * math.sin(time * 1.3 + index)
		water:Disc(canvas, LOWEST + (index - 1) * LEVEL, x, z, RADIUS * size * breath, discs)
	end
	self._eye:Disc(canvas, LOWEST + WATERS * LEVEL, x, z, RADIUS * 0.13, discs)
	self:_drawArms(canvas, x, z, time)
	self:_drawDrops(canvas, x, z, time)
end

return WhirlpoolView
