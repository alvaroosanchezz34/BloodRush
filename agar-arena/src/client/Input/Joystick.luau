--!strict
--[[
	Joystick
	Logic of the touch joystick, in pixels and without instances. It appears wherever the
	finger lands. When the finger goes beyond the edge the whole joystick follows it, so
	changing direction never requires travelling back to the original point.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local JOYSTICK = Config.Input.Joystick

local Joystick = {}
Joystick.__index = Joystick

export type Joystick = typeof(setmetatable(
	{} :: {
		Active: boolean,
		Radius: number,
		OriginX: number,
		OriginY: number,
		KnobX: number,
		KnobY: number,
		_directionX: number,
		_directionY: number,
	},
	Joystick
))

function Joystick.new(): Joystick
	return setmetatable({
		Active = false,
		Radius = JOYSTICK.MinRadius,
		OriginX = 0,
		OriginY = 0,
		KnobX = 0,
		KnobY = 0,
		_directionX = 0,
		_directionY = 0,
	}, Joystick)
end

-- Takes the dead zone out of a stick: a vector whose length goes from 0 to 1 while that of
-- (x, y) goes from `deadzone` to `full`.
function Joystick.aim(x: number, y: number, deadzone: number, full: number): (number, number)
	local distance = math.sqrt(x * x + y * y)
	if distance <= deadzone then
		return 0, 0
	end
	local throttle = math.min((distance - deadzone) / (full - deadzone), 1)
	return x / distance * throttle, y / distance * throttle
end

-- `screenSize` is the shorter side of the screen.
function Joystick.Begin(self: Joystick, x: number, y: number, screenSize: number)
	self.Active = true
	self.Radius = math.clamp(screenSize * JOYSTICK.ScreenFraction, JOYSTICK.MinRadius, JOYSTICK.MaxRadius)
	self.OriginX, self.OriginY = x, y
	self.KnobX, self.KnobY = x, y
end

function Joystick.Move(self: Joystick, x: number, y: number)
	if not self.Active then
		return
	end
	self.KnobX, self.KnobY = x, y
	local dx, dy = x - self.OriginX, y - self.OriginY
	local distance = math.sqrt(dx * dx + dy * dy)
	if distance > self.Radius then
		local excess = 1 - self.Radius / distance
		self.OriginX += dx * excess
		self.OriginY += dy * excess
	end

	self._directionX, self._directionY = Joystick.aim(dx, dy, JOYSTICK.Deadzone * self.Radius, self.Radius)
end

function Joystick.End(self: Joystick)
	self.Active = false
	if not JOYSTICK.KeepDirectionOnRelease then
		self._directionX, self._directionY = 0, 0
	end
end

-- A vector of length 0 to 1; Y grows downwards, like the screen.
function Joystick.Direction(self: Joystick): (number, number)
	return self._directionX, self._directionY
end

return Joystick
