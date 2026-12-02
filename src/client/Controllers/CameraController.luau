--!strict
--[[
	CameraController
	First-person camera. Runs at Enum.RenderPriority.Camera, after InputController has
	accumulated this frame's look input.

	Feedback layers (all from MovementConfig.Camera, all subtle by design):
	  * speed-based FOV widening,
	  * roll while sliding and when touching a wall in the air,
	  * landing dip scaled by impact speed,
	  * smoothed eye height for crouching and step-ups (no camera pops).
	There is deliberately no head bob and no shake from movement.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MovementConfig = require(Shared:WaitForChild("Config"):WaitForChild("MovementConfig") :: ModuleScript)

local InputController = require(script.Parent:WaitForChild("InputController") :: ModuleScript)
local MovementController = require(script.Parent:WaitForChild("MovementController") :: ModuleScript)

local CAMERA = MovementConfig.Camera
local SLIDE = MovementConfig.Slide

local CameraController = {
	Priority = 30,
}

local eyeOffset = CAMERA.EyeHeight
local smoothedY: number? = nil
local fov = CAMERA.FieldOfView
local roll = 0
local landingDip = 0

-- Frame-rate independent exponential smoothing factor.
local function smoothing(rate: number, dt: number): number
	return 1 - math.exp(-rate * dt)
end

local function onMovementEvent(name: string, value: number)
	if name == "Land" or name == "LandHard" then
		local strength = math.clamp(value / CAMERA.LandingDipSpeedThreshold, 0, 1)
		landingDip = math.max(landingDip, CAMERA.LandingDipMax * strength)
	end
end

local function update(dt: number)
	local camera = workspace.CurrentCamera
	if camera == nil then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	UserInputService.MouseBehavior = Enum.MouseBehavior.LockCenter
	UserInputService.MouseIconEnabled = false

	local root = MovementController:GetRoot()
	if root == nil then
		return
	end
	local state = MovementController:GetState()
	local yaw, pitch = InputController:GetLook()

	-- Eye height: crouch transition and step smoothing.
	local targetOffset = CAMERA.EyeHeight + (if state.Crouched then SLIDE.CameraOffsetY else 0)
	eyeOffset += (targetOffset - eyeOffset) * smoothing(CAMERA.EyeSmoothing, dt)

	local rootY = root.Position.Y
	local currentSmoothedY = smoothedY
	if currentSmoothedY == nil or not state.Grounded or math.abs(rootY - currentSmoothedY) > 4 then
		smoothedY = rootY -- in the air the camera follows exactly; snaps on teleports
	else
		smoothedY = currentSmoothedY + (rootY - currentSmoothedY) * smoothing(CAMERA.EyeSmoothing, dt)
	end

	landingDip *= math.exp(-CAMERA.LandingDipRecovery * dt)

	-- Roll: slide tilt, or lean away from a wall while airborne.
	local targetRoll = 0
	if state.Mode == "Sliding" then
		targetRoll = math.rad(CAMERA.SlideTiltDegrees)
	else
		local wallNormal = MovementController:GetWallNormal()
		if wallNormal and not state.Grounded then
			local right = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
			targetRoll = math.rad(CAMERA.WallTiltDegrees) * -math.sign(wallNormal:Dot(right))
		end
	end
	roll += (targetRoll - roll) * smoothing(CAMERA.TiltSmoothing, dt)

	-- FOV widens with horizontal speed.
	local speed = Vector3.new(state.Velocity.X, 0, state.Velocity.Z).Magnitude
	local speedFactor =
		math.clamp((speed - CAMERA.SpeedFovMinSpeed) / (CAMERA.SpeedFovMaxSpeed - CAMERA.SpeedFovMinSpeed), 0, 1)
	local targetFov = CAMERA.FieldOfView + CAMERA.SpeedFovBonus * speedFactor
	fov += (targetFov - fov) * smoothing(CAMERA.FovSmoothing, dt)

	local position = Vector3.new(root.Position.X, (smoothedY :: number) + eyeOffset - landingDip, root.Position.Z)
	camera.CFrame = CFrame.new(position)
		* CFrame.Angles(0, yaw, 0)
		* CFrame.Angles(pitch, 0, 0)
		* CFrame.Angles(0, 0, roll)
	camera.FieldOfView = fov
end

function CameraController.Init(_self)
	MovementController.Events:Connect(onMovementEvent)
	Players.LocalPlayer.CharacterAdded:Connect(function()
		smoothedY = nil
		landingDip = 0
		roll = 0
	end)
end

function CameraController.Start(_self)
	RunService:BindToRenderStep("BloodRushCamera", Enum.RenderPriority.Camera.Value, update)
end

return CameraController
