--!strict
--[[
	InputController
	Answers one question: which way does the player want to go? With a mouse the cell goes
	towards the cursor; with a touch screen a joystick appears under the finger. The scheme
	follows the device in use, so a tablet with a mouse works with both.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Signal = require(ReplicatedStorage.Shared.Util.Signal)

local Joystick = require(script.Parent.Parent.Input.Joystick)
local PointerAim = require(script.Parent.Parent.Input.PointerAim)
local CameraMath = require(script.Parent.Parent.View.CameraMath)
local JoystickView = require(script.Parent.Parent.View.JoystickView)

local joystick = Joystick.new()
local joystickView: JoystickView.JoystickView
local finger: InputObject? -- the touch that controls the joystick

local InputController = {
	Priority = 10,
	UsesTouch = false,
	SchemeChanged = Signal.new(), -- UsesTouch has a new value
	_enabled = false,
}

local function releaseJoystick()
	finger = nil
	joystick:End()
end

local function onTouchStarted(touch: InputObject, processed: boolean)
	-- `processed` means that the touch landed on a button or on the Roblox interface.
	if processed or finger or not InputController._enabled then
		return
	end
	finger = touch
	local screen = Workspace.CurrentCamera.ViewportSize
	joystick:Begin(touch.Position.X, touch.Position.Y, math.min(screen.X, screen.Y))
end

local function onTouchMoved(touch: InputObject)
	if touch == finger then
		joystick:Move(touch.Position.X, touch.Position.Y)
	end
end

local function onTouchEnded(touch: InputObject)
	if touch == finger then
		releaseJoystick()
	end
end

local function updateScheme()
	local usesTouch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	if usesTouch ~= InputController.UsesTouch then
		InputController.UsesTouch = usesTouch
		releaseJoystick()
		InputController.SchemeChanged:Fire()
	end
end

-- Turned on while the player has a cell to control.
function InputController.SetEnabled(self: any, enabled: boolean)
	self._enabled = enabled
	releaseJoystick()
end

-- Wanted direction for a cell at (x, z), as a vector of length 0 to 1.
function InputController.GetDirection(self: any, x: number, z: number, radius: number): (number, number)
	if self.UsesTouch then
		return joystick:Direction()
	end
	local camera = Workspace.CurrentCamera
	if not camera then
		return 0, 0
	end
	local cursor = UserInputService:GetMouseLocation()
	local cursorX, cursorZ = CameraMath.floorPoint(camera:ViewportPointToRay(cursor.X, cursor.Y))
	return PointerAim.direction(cursorX - x, cursorZ - z, radius)
end

function InputController.Init(_self: any)
	joystickView = JoystickView.new()
	UserInputService.TouchStarted:Connect(onTouchStarted)
	UserInputService.TouchMoved:Connect(onTouchMoved)
	UserInputService.TouchEnded:Connect(onTouchEnded)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateScheme)
	updateScheme()
end

function InputController.Update(_self: any, dt: number)
	joystickView:Update(joystick, dt)
end

return InputController
