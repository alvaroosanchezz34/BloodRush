--!strict
--[[
	CrystalView
	A crystal seen from above: a twelve-pointed star of ice with a lighter hexagon inside
	and a dark heart. Three boxes turned 60 degrees make a hexagon. When the player is big
	enough to be shattered by it, it glows red.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)

local Canvas = require(script.Parent.Canvas)
local Shape = require(script.Parent.Shape)
local popIn = require(script.Parent.popIn)

local COLORS = Config.Theme.Crystal
local DANGER = Config.Theme.Ui.Danger
local RADIUS = Config.Hazards.Crystals.Radius

local APPEAR_SECONDS = 0.5
local VANISH_SECONDS = 0.12
local HIT_SECONDS = 0.3
local HIT_GROWTH = 0.14 -- how much it swells when it is hit
local SPIN = math.rad(7) -- per second
local ALERT_RATE = 5 -- 1 / seconds
local HEXAGON = math.sqrt(3) -- length of its boxes compared with their width

type Hexagon = { Shape.Shape }

local CrystalView = {}
CrystalView.__index = CrystalView

export type CrystalView = typeof(setmetatable(
	{} :: {
		Order: number,
		Id: number,
		_halo: Shape.Shape,
		_spikes: Hexagon,
		_outer: Hexagon,
		_inner: Hexagon,
		_heart: Shape.Shape,
		_age: number, -- since it appeared, or since it was broken
		_standing: boolean,
		_hit: number, -- from 1 to 0 after being hit
		_alert: number, -- from 0 to 1 when it is dangerous for the player
		_visible: boolean,
		_x: number,
		_z: number,
	},
	CrystalView
))

local function hexagon(parent: Instance, name: string, color: Color3, transparency: number): Hexagon
	local boxes: Hexagon = {}
	for index = 1, 3 do
		boxes[index] = Shape.new(parent, name, false)
		boxes[index]:Paint(color, transparency)
	end
	return boxes
end

function CrystalView.new(parent: Instance, index: number): CrystalView
	local heart = Shape.new(parent, "CrystalHeart", true)
	heart:Paint(COLORS.Heart)
	return setmetatable({
		Order = RADIUS,
		Id = index,
		_halo = Shape.new(parent, "CrystalHalo", true),
		_spikes = hexagon(parent, "CrystalSpikes", COLORS.Heart, 0.25),
		_outer = hexagon(parent, "CrystalOuter", COLORS.Outer, 0.2),
		_inner = hexagon(parent, "CrystalInner", COLORS.Inner, 0.15),
		_heart = heart,
		_age = APPEAR_SECONDS,
		_standing = false,
		_hit = 0,
		_alert = 0,
		_visible = false,
		_x = 0,
		_z = 0,
	}, CrystalView)
end

function CrystalView.Hit(self: CrystalView)
	self._hit = 1
end

-- `isDanger` is true when the player would be shattered by it.
function CrystalView.Animate(self: CrystalView, dt: number, standing: boolean, x: number, z: number, isDanger: boolean)
	self._age += dt
	if standing ~= self._standing then
		self._standing = standing
		self._age = 0
	end
	if standing then
		self._x, self._z = x, z
	end
	self._hit = math.max(self._hit - dt / HIT_SECONDS, 0)
	self._alert += ((if isDanger then 1 else 0) - self._alert) * (1 - math.exp(-ALERT_RATE * dt))
end

local function drawHexagon(
	boxes: Hexagon,
	canvas: Canvas.Canvas,
	height: number,
	x: number,
	z: number,
	radius: number,
	turn: number
)
	for index, box in boxes do
		box:Box(canvas, height, x, z, radius, radius * HEXAGON, turn + index * math.pi / 3)
	end
end

function CrystalView.Hide(self: CrystalView, canvas: Canvas.Canvas)
	self._visible = false
	self._halo:Hide(canvas)
	self._heart:Hide(canvas)
	for _, boxes in { self._spikes, self._outer, self._inner } do
		for _, box in boxes do
			box:Hide(canvas)
		end
	end
end

-- Draws it from `height` up, and returns the first height that is free above it.
function CrystalView.Draw(
	self: CrystalView,
	canvas: Canvas.Canvas,
	height: number,
	haloHeight: number,
	time: number,
	discs: number
): number
	local scale = if self._standing
		then popIn(self._age / APPEAR_SECONDS)
		else 1.25 * math.max(1 - self._age / VANISH_SECONDS, 0)
	local x, z = self._x, self._z
	if scale <= 0.01 or not canvas:Shows(x, z, RADIUS * 1.6) then
		if self._visible then
			self:Hide(canvas)
		end
		return height
	end
	self._visible = true

	local radius = RADIUS * scale * (1 + HIT_GROWTH * self._hit)
	local turn = time * SPIN + self.Id
	local glow = 1 + 0.05 * math.sin(time * 2.4 + self.Id)
	self._halo:Paint(COLORS.Outer:Lerp(DANGER, self._alert), 0.86 - 0.3 * self._alert)
	self._halo:Disc(canvas, haloHeight, x, z, radius * 1.35 * glow, discs)
	drawHexagon(self._spikes, canvas, height, x, z, radius * 1.12, turn + math.pi / 6)
	drawHexagon(self._outer, canvas, height + canvas.Step, x, z, radius, turn)
	drawHexagon(self._inner, canvas, height + 2 * canvas.Step, x, z, radius * 0.62, turn + math.pi / 6)
	self._heart:Disc(canvas, height + 3 * canvas.Step, x, z, radius * 0.24 * glow, 1)
	return height + 4 * canvas.Step
end

return CrystalView
