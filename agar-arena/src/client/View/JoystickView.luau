--!strict
--[[
	JoystickView
	Draws the touch joystick: a ring where the finger landed and a knob under the finger.
	It is only visible while it is being used.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Joystick = require(script.Parent.Parent.Input.Joystick)
local create = require(script.Parent.create)

local UI = Config.Theme.Ui
local KNOB_SIZE = 0.46 -- as a fraction of the ring
local FADE_RATE = 16 -- 1 / seconds
local RING_TRANSPARENCY = 0.82
local OUTLINE_TRANSPARENCY = 0.35
local KNOB_TRANSPARENCY = 0.25

local JoystickView = {}
JoystickView.__index = JoystickView

export type JoystickView = typeof(setmetatable(
	{} :: {
		_gui: ScreenGui,
		_ring: Frame,
		_outline: UIStroke,
		_knob: Frame,
		_opacity: number,
	},
	JoystickView
))

local function circle(name: string, color: Color3): Frame
	return create("Frame", {
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
	}, {
		create("UICorner", { CornerRadius = UDim.new(1, 0) }),
	})
end

function JoystickView.new(): JoystickView
	local ring = circle("Ring", UI.AccentStart)
	local outline = create("UIStroke", { Color = UI.AccentStart, Thickness = 2 })
	outline.Parent = ring
	local knob = circle("Knob", UI.Text)
	local gui = create("ScreenGui", {
		Name = "Joystick",
		ScreenInsets = Enum.ScreenInsets.None,
		ResetOnSpawn = false,
		Enabled = false,
		Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
	}, { ring, knob })
	return setmetatable({
		_gui = gui,
		_ring = ring,
		_outline = outline,
		_knob = knob,
		_opacity = 0,
	}, JoystickView)
end

function JoystickView.Update(self: JoystickView, joystick: Joystick.Joystick, dt: number)
	local target = if joystick.Active then 1 else 0
	self._opacity += (target - self._opacity) * (1 - math.exp(-FADE_RATE * dt))
	local visible = joystick.Active or self._opacity > 0.02
	self._gui.Enabled = visible
	if not visible then
		return
	end

	local diameter = joystick.Radius * 2
	-- Touch positions do not count the area behind the Roblox top bar; this container does.
	local origin = self._gui.AbsolutePosition
	self._ring.Size = UDim2.fromOffset(diameter, diameter)
	self._ring.Position = UDim2.fromOffset(joystick.OriginX - origin.X, joystick.OriginY - origin.Y)
	self._knob.Size = UDim2.fromOffset(diameter * KNOB_SIZE, diameter * KNOB_SIZE)
	self._knob.Position = UDim2.fromOffset(joystick.KnobX - origin.X, joystick.KnobY - origin.Y)

	self._ring.BackgroundTransparency = 1 - (1 - RING_TRANSPARENCY) * self._opacity
	self._outline.Transparency = 1 - (1 - OUTLINE_TRANSPARENCY) * self._opacity
	self._knob.BackgroundTransparency = 1 - (1 - KNOB_TRANSPARENCY) * self._opacity
end

return JoystickView
