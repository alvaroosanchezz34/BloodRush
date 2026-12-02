--!strict
--[[
	InputController
	Turns raw keyboard / mouse / gamepad input into logical actions (InputConfig) and
	look angles. Gameplay code never reads raw keys.

	  InputController:IsHeld("Jump")         -> boolean
	  InputController:ConsumePress("Jump")   -> true once per physical press
	  InputController:GetMoveVector()        -> Vector2 (X = right, Y = forward), |v| <= 1
	  InputController:GetLook()              -> yaw, pitch (radians)
	  InputController:AddLook(yaw, pitch)    -> used by recoil (Milestone 3)

	Look angles accumulate in a render-step callback at Enum.RenderPriority.Input, so the
	camera (RenderPriority.Camera) always sees this frame's mouse movement.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local InputConfig = require(Shared:WaitForChild("Config"):WaitForChild("InputConfig") :: ModuleScript)
local MovementConfig = require(Shared.Config:WaitForChild("MovementConfig") :: ModuleScript)

local InputController = {
	Priority = 10,
}

local keyActions: { [EnumItem]: { string } } = {} -- KeyCode / UserInputType -> actions
local held: { [string]: number } = {} -- action -> number of bound inputs currently down
local presses: { [string]: number } = {} -- action -> presses not yet consumed
local moveKeys: { [EnumItem]: Vector2 } = {}
local leftStick = Vector2.zero
local rightStick = Vector2.zero
local yaw = 0
local pitch = 0

local function register(input: EnumItem, action: string)
	local list = keyActions[input]
	if list == nil then
		list = {}
		keyActions[input] = list
	end
	table.insert(list, action)
end

local function inputKey(input: InputObject): EnumItem
	-- Keyboard and gamepad inputs are identified by KeyCode, mouse buttons by UserInputType.
	local inputType = input.UserInputType
	if inputType == Enum.UserInputType.Keyboard or string.sub(inputType.Name, 1, 7) == "Gamepad" then
		return input.KeyCode
	end
	return inputType
end

local function applyDeadzone(stick: Vector2): Vector2
	local look = InputConfig.Look
	local magnitude = stick.Magnitude
	if magnitude < look.GamepadDeadzone then
		return Vector2.zero
	end
	local scaled = math.clamp((magnitude - look.GamepadDeadzone) / (1 - look.GamepadDeadzone), 0, 1)
	return stick / magnitude * scaled
end

local function releaseAll()
	table.clear(held)
	leftStick = Vector2.zero
	rightStick = Vector2.zero
end

local function onInputBegan(input: InputObject, gameProcessed: boolean)
	if gameProcessed then
		return -- typing in chat, clicking UI, etc.
	end
	local actions = keyActions[inputKey(input)]
	if actions then
		for _, action in actions do
			held[action] = (held[action] or 0) + 1
			presses[action] = (presses[action] or 0) + 1
		end
	end
end

local function onInputEnded(input: InputObject, _gameProcessed: boolean)
	local actions = keyActions[inputKey(input)]
	if actions then
		for _, action in actions do
			local count = (held[action] or 0) - 1
			held[action] = if count > 0 then count else nil
		end
	end
	if input.KeyCode == Enum.KeyCode.Thumbstick1 then
		leftStick = Vector2.zero
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		rightStick = Vector2.zero
	end
end

local function onInputChanged(input: InputObject, _gameProcessed: boolean)
	if input.KeyCode == Enum.KeyCode.Thumbstick1 then
		leftStick = applyDeadzone(Vector2.new(input.Position.X, input.Position.Y))
	elseif input.KeyCode == Enum.KeyCode.Thumbstick2 then
		rightStick = applyDeadzone(Vector2.new(input.Position.X, input.Position.Y))
	end
end

local function updateLook(dt: number)
	local look = InputConfig.Look
	local invert = if look.InvertY then -1 else 1
	local maxPitch = math.rad(MovementConfig.Camera.MaxPitchDegrees)

	if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
		local delta = UserInputService:GetMouseDelta()
		yaw -= math.rad(delta.X * look.MouseSensitivity)
		pitch -= math.rad(delta.Y * look.MouseSensitivity) * invert
	end

	if rightStick.Magnitude > 0 then
		local magnitude = rightStick.Magnitude
		local curved = rightStick / magnitude * (magnitude ^ look.GamepadExponent)
		local speed = math.rad(look.GamepadSpeed) * dt
		yaw -= curved.X * speed
		pitch += curved.Y * speed * invert
	end

	pitch = math.clamp(pitch, -maxPitch, maxPitch)
	yaw %= 2 * math.pi
end

function InputController.Init(_self)
	for action, binding in InputConfig.Actions do
		for _, key in binding.Keys do
			register(key, action)
		end
		for _, inputType in binding.Inputs do
			register(inputType, action)
		end
	end
	local directions = {
		Forward = Vector2.new(0, 1),
		Back = Vector2.new(0, -1),
		Left = Vector2.new(-1, 0),
		Right = Vector2.new(1, 0),
	}
	for direction, keys in InputConfig.MoveKeys do
		for _, key in keys do
			moveKeys[key] = directions[direction]
		end
	end

	UserInputService.InputBegan:Connect(onInputBegan)
	UserInputService.InputEnded:Connect(onInputEnded)
	UserInputService.InputChanged:Connect(onInputChanged)
	-- Alt-tab while holding a key would otherwise leave the action stuck down.
	UserInputService.WindowFocusReleased:Connect(releaseAll)
end

function InputController.Start(_self)
	-- Start looking the way the camera already faces.
	local camera = workspace.CurrentCamera
	if camera then
		local look = camera.CFrame.LookVector
		yaw = math.atan2(-look.X, -look.Z)
	end
	RunService:BindToRenderStep("BloodRushLook", Enum.RenderPriority.Input.Value, updateLook)
	Players.LocalPlayer.CharacterAdded:Connect(function()
		pitch = 0
	end)
end

function InputController.IsHeld(_self, action: string): boolean
	return (held[action] or 0) > 0
end

function InputController.ConsumePress(_self, action: string): boolean
	local count = presses[action]
	if count and count > 0 then
		presses[action] = 0
		return true
	end
	return false
end

function InputController.GetMoveVector(_self): Vector2
	local keyboard = Vector2.zero
	for key, direction in moveKeys do
		if UserInputService:IsKeyDown(key :: Enum.KeyCode) then
			keyboard += direction
		end
	end
	local combined = keyboard + leftStick
	if combined.Magnitude > 1 then
		combined = combined.Unit
	end
	return combined
end

function InputController.GetLook(_self): (number, number)
	return yaw, pitch
end

function InputController.SetYaw(_self, newYaw: number)
	yaw = newYaw % (2 * math.pi)
	pitch = 0
end

function InputController.AddLook(_self, yawDelta: number, pitchDelta: number)
	local maxPitch = math.rad(MovementConfig.Camera.MaxPitchDegrees)
	yaw = (yaw + yawDelta) % (2 * math.pi)
	pitch = math.clamp(pitch + pitchDelta, -maxPitch, maxPitch)
end

return InputController
