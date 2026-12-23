--!strict
--[[
	InputController
	Answers two questions: where does the player want to go and what do they want to do?
	With a mouse the cells go towards the cursor; with a touch screen a joystick appears
	under the finger and there are buttons for the actions; with a gamepad its left stick
	moves them, or its cross, which is all that the remote control of a television has. The
	scheme follows the device in use, so a tablet with a mouse works with both.

	Everything that a gamepad does arrives here, also for the interface: see FocusController.
]]

local GuiService = game:GetService("GuiService")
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
local KeyView = require(script.Parent.Parent.View.KeyView)
local create = require(script.Parent.Parent.View.create)

local CELL = Config.Cell

export type Scheme = "Pointer" | "Touch" | "Gamepad"

local Key = Enum.KeyCode

local STICK = Config.Input.Stick
-- With a stick, how far beyond the farthest cell the group is told to go.
local GROUP_REACH = 1.5
local SCHEMES: { [Enum.PreferredInput]: Scheme } = {
	[Enum.PreferredInput.KeyboardAndMouse] = "Pointer",
	[Enum.PreferredInput.Touch] = "Touch",
	[Enum.PreferredInput.Gamepad] = "Gamepad",
	[Enum.PreferredInput.MicroGamepad] = "Gamepad",
}
-- What is taken from a gamepad. The rest of its buttons belong to Roblox.
local PAD: { Enum.KeyCode } = {
	Key.ButtonA,
	Key.ButtonB,
	Key.ButtonX,
	Key.ButtonY,
	Key.ButtonL1,
	Key.ButtonR1,
	Key.ButtonL2,
	Key.ButtonR2,
	Key.DPadUp,
	Key.DPadDown,
	Key.DPadLeft,
	Key.DPadRight,
}

local joystick = Joystick.new()
local joystickView: JoystickView.JoystickView
local finger: InputObject? -- the touch that controls the joystick

local holders: { [any]: boolean } = {} -- keys and buttons that are asking to throw mass
local held: { [Enum.KeyCode]: boolean } = {} -- buttons of the gamepad that are pressed
local leftStick: InputAction, rightStick: InputAction

local InputController = {
	Priority = 10,
	Scheme = "Pointer" :: Scheme,
	SchemeChanged = Signal.new(), -- Scheme has a new value
	ButtonPressed = Signal.new(), -- (key) a button of the gamepad
	Acted = Signal.new(), -- (action) the player has asked for one, see Intent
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

local function act(key: EnumItem)
	if not InputController._enabled then
		return
	elseif table.find(Config.Input.Split, key) then
		InputController:Press(Intent.SPLIT)
	elseif table.find(Config.Input.Throw, key) then
		InputController:Press(Intent.THROW) -- once at least, however short the press is
		InputController:Hold(key, true)
	end
end

-- The key or mouse button of an input, as it is written in Config.Input.
local function keyOf(input: InputObject): EnumItem
	return if input.UserInputType == Enum.UserInputType.Keyboard then input.KeyCode else input.UserInputType
end

local function onInputBegan(input: InputObject, processed: boolean)
	if not processed then
		act(keyOf(input))
	end
end

local function onInputEnded(input: InputObject)
	InputController:Hold(keyOf(input), false)
end

-- A button or a stick of the gamepad.
local function newAction(context: InputContext, key: Enum.KeyCode, kind: Enum.InputActionType): InputAction
	return create("InputAction", { Name = key.Name, Type = kind, Parent = context }, {
		create("InputBinding", { KeyCode = key }),
	})
end

local function listenToGamepad()
	local context: InputContext = create("InputContext", {
		Name = "Gamepad",
		-- Before the scripts for characters and cameras that Roblox puts in every game, which
		-- would use the same buttons. The menus of Roblox go first anyway.
		Priority = Enum.ContextActionPriority.High.Value,
		Sink = true,
	})
	leftStick = newAction(context, Key.Thumbstick1, Enum.InputActionType.Direction2D)
	rightStick = newAction(context, Key.Thumbstick2, Enum.InputActionType.Direction2D)
	for _, key in PAD do
		local action = newAction(context, key, Enum.InputActionType.Bool)
		action.Pressed:Connect(function()
			held[key] = true
			act(key)
			InputController.ButtonPressed:Fire(key)
		end)
		action.Released:Connect(function()
			held[key] = nil
			InputController:Hold(key, false)
		end)
	end
	context.Parent = ReplicatedStorage

	-- What is released while the menu of Roblox is open is not told to the game.
	GuiService.MenuOpened:Connect(function()
		context.Enabled = false -- this releases everything
		releaseAll()
	end)
	GuiService.MenuClosed:Connect(function()
		context.Enabled = true
	end)
end

-- Which one of those keys, from Config.Input, the player has to be told about. nil when there
-- is none for the device that they use.
local function chooseKey(keys: { EnumItem }): Enum.KeyCode?
	for _, key in keys do
		local isPad = table.find(PAD, key :: any) ~= nil or keys == Config.Input.Move
		local isKey = string.find(tostring(key), "^Enum.KeyCode") ~= nil
		if isKey and InputController.Scheme == (if isPad then "Gamepad" else "Pointer") then
			return key :: Enum.KeyCode
		end
	end
	return nil
end

local function updateScheme()
	local scheme: Scheme = SCHEMES[UserInputService.PreferredInput] or "Pointer"
	if scheme ~= InputController.Scheme then
		InputController.Scheme = scheme
		-- A gamepad that is turned off does not say that its buttons have been released.
		releaseAll()
		table.clear(held)
		KeyView.use(chooseKey)
		InputController.SchemeChanged:Fire()
	end
end

-- Whether a button of the gamepad is pressed right now.
function InputController.IsHeld(_self: any, key: Enum.KeyCode): boolean
	return held[key] == true
end

-- Where a stick of the gamepad points at, with a length from 0 to 1. Y grows downwards, like
-- the screen.
function InputController.GetStick(_self: any, isLeft: boolean): (number, number)
	local stick = (if isLeft then leftStick else rightStick):GetState() :: Vector2
	return Joystick.aim(stick.X, -stick.Y, STICK.Deadzone, STICK.Full)
end

-- The same, with the cross when the left stick is at rest.
local function padDirection(): (number, number)
	local x, y = InputController:GetStick(true)
	if x == 0 and y == 0 then
		x = (if held[Key.DPadRight] then 1 else 0) - (if held[Key.DPadLeft] then 1 else 0)
		y = (if held[Key.DPadDown] then 1 else 0) - (if held[Key.DPadUp] then 1 else 0)
	end
	return x, y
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
		self.Acted:Fire(action)
	end
end

-- Throws mass for as long as `holder`, a key or a button, is pressed.
function InputController.Hold(self: any, holder: any, isHeld: boolean)
	if isHeld and self._enabled then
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

local function stickTarget(body: Body.Body, directionX: number, directionY: number): (number, number)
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
	if self.Scheme == "Gamepad" then
		return stickTarget(body, padDirection())
	elseif self.Scheme == "Touch" or not camera then
		return stickTarget(body, joystick:Direction())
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
	listenToGamepad()
	UserInputService:GetPropertyChangedSignal("PreferredInput"):Connect(updateScheme)
	updateScheme()
	KeyView.use(chooseKey)
end

function InputController.Update(_self: any, dt: number)
	joystickView:Update(joystick, dt)
end

return InputController
