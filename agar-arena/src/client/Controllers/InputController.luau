--!strict
--[[
	InputController
	Answers two questions: where does the player want to go and what do they want to do?
	With a mouse the cells go towards the cursor; with a touch screen a joystick appears
	under the finger and there are buttons for the actions. The scheme follows the device
	in use, so a tablet with a mouse works with both.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Body = require(Shared.Simulation.Body)
local Intent = require(Shared.Simulation.Intent)
local Signal = require(Shared.Util.Signal)

local Joystick = require(script.Parent.Parent.Input.Joystick)
local CameraMath = require(script.Parent.Parent.View.CameraMath)
local JoystickView = require(script.Parent.Parent.View.JoystickView)

local CELL = Config.Cell

-- With the joystick, how far beyond the farthest cell the group is told to go.
local GROUP_REACH = 1.5

local joystick = Joystick.new()
local joystickView: JoystickView.JoystickView
local finger: InputObject? -- the touch that controls the joystick

local holders: { [any]: boolean } = {} -- keys and buttons that are asking to throw mass

local InputController = {
	Priority = 10,
	UsesTouch = false,
	SchemeChanged = Signal.new(), -- UsesTouch has a new value
	_enabled = false,
	_pressed = 0, -- actions to do once
}

local function releaseAll()
	finger = nil
	joystick:End()
	table.clear(holders)
	InputController._pressed = 0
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
		finger = nil
		joystick:End()
	end
end

-- The key or mouse button of an input, as it is written in Config.Input.
local function keyOf(input: InputObject): EnumItem
	return if input.UserInputType == Enum.UserInputType.Keyboard then input.KeyCode else input.UserInputType
end

local function onInputBegan(input: InputObject, processed: boolean)
	local key = keyOf(input)
	if processed or not InputController._enabled then
		return
	elseif table.find(Config.Input.Split, key) then
		InputController:Press(Intent.SPLIT)
	elseif table.find(Config.Input.Throw, key) then
		InputController:Press(Intent.THROW) -- once at least, however short the press is
		InputController:Hold(key, true)
	end
end

local function onInputEnded(input: InputObject)
	InputController:Hold(keyOf(input), false)
end

local function updateScheme()
	local usesTouch = UserInputService.PreferredInput == Enum.PreferredInput.Touch
	if usesTouch ~= InputController.UsesTouch then
		InputController.UsesTouch = usesTouch
		releaseAll()
		InputController.SchemeChanged:Fire()
	end
end

-- Turned on while the player has cells to control.
function InputController.SetEnabled(self: any, enabled: boolean)
	self._enabled = enabled
	releaseAll()
end

-- Asks for an action once.
function InputController.Press(self: any, action: number)
	if self._enabled then
		self._pressed = bit32.bor(self._pressed, action)
	end
end

-- Throws mass for as long as `holder`, a key or a button, is pressed.
function InputController.Hold(self: any, holder: any, held: boolean)
	if held and self._enabled then
		holders[holder] = true
	else
		holders[holder] = nil
	end
end

-- The actions to do once, which are forgotten, and the ones to repeat.
function InputController.TakeActions(self: any): (number, number)
	local pressed = self._pressed
	self._pressed = 0
	return pressed, if next(holders) then Intent.THROW else 0
end

local function joystickTarget(body: Body.Body): (number, number)
	local directionX, directionY = joystick:Direction()
	local throttle = math.sqrt(directionX * directionX + directionY * directionY)
	local x, z = Body.center(body)
	if throttle < 1e-3 then
		return x, z
	end
	local reach, radius = 0, 0
	for _, piece in body.Pieces do
		reach = math.max(reach, math.sqrt((piece.X - x) ^ 2 + (piece.Z - z) ^ 2))
		radius = math.max(radius, piece.Radius)
	end
	-- The distance at which a cell goes at this fraction of its speed (see Body).
	local distance = radius * (CELL.Deadzone + throttle * (CELL.FullSpeed - CELL.Deadzone))
	distance += throttle * GROUP_REACH * reach
	return x + directionX / throttle * distance, z + directionY / throttle * distance
end

-- Place of the arena where these cells have to go.
function InputController.GetTarget(self: any, body: Body.Body): (number, number)
	local camera = Workspace.CurrentCamera
	if self.UsesTouch or not camera then
		return joystickTarget(body)
	end
	local cursor = UserInputService:GetMouseLocation()
	return CameraMath.floorPoint(camera:ViewportPointToRay(cursor.X, cursor.Y))
end

function InputController.Init(_self: any)
	joystickView = JoystickView.new()
	UserInputService.TouchStarted:Connect(onTouchStarted)
	UserInputService.TouchMoved:Connect(onTouchMoved)
	UserInputService.TouchEnded:Connect(onTouchEnded)
	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputEnded:Connect(onInputEnded)
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateScheme)
	updateScheme()
end

function InputController.Update(_self: any, dt: number)
	joystickView:Update(joystick, dt)
end

return InputController
