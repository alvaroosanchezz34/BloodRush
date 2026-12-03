--!strict
--[[
	MovementController
	Roblox adapter for MovementCore. Each RunService.PreSimulation it:
	  1. reconciles the simulated velocity with what physics actually did (walls, ceilings),
	  2. builds the Input from InputController and the Environment from world queries,
	  3. runs MovementCore.step,
	  4. writes the resulting velocity to the HumanoidRootPart.

	The character (built by PlayerService from MovementConfig.Character) is a hovering
	body: the Humanoid state machine is disabled, a VectorForce cancels Workspace.Gravity
	(MovementCore owns gravity), an AlignOrientation keeps it upright and facing the
	camera yaw, and a hover correction keeps the root at its step height above the
	ground so small steps and slopes are climbed without snagging.

	Public:
	  MovementController.Events  Signal(name: string, value: number)
	  MovementController:GetState() -> MovementCore.State
	  MovementController:GetRoot() -> BasePart?
	  MovementController:GetWallNormal() -> Vector3?
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local MovementConfig = require(Shared:WaitForChild("Config"):WaitForChild("MovementConfig") :: ModuleScript)
local MovementCore = require(Shared:WaitForChild("Movement"):WaitForChild("MovementCore") :: ModuleScript)
local Remotes = require(Shared:WaitForChild("Remotes"):WaitForChild("Remotes") :: ModuleScript)
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal") :: ModuleScript)
local Cleanup = require(Shared.Util:WaitForChild("Cleanup") :: ModuleScript)
local Log = require(Shared.Util:WaitForChild("Log") :: ModuleScript)

local InputController = require(script.Parent:WaitForChild("InputController") :: ModuleScript)

local log = Log.new("Movement")
local player = Players.LocalPlayer

local CHARACTER = MovementConfig.Character
local ROOT_HALF = CHARACTER.RootSize / 2
local WALKABLE_NORMAL_Y = math.cos(math.rad(MovementConfig.Ground.MaxSlopeDegrees))
-- Velocity change larger than this between what we wrote and what physics produced
-- means a collision happened (wall, ceiling) and the simulation adopts physics' result.
local COLLISION_THRESHOLD = 0.5
local WALL_PROBE_DIRECTIONS = 8

local MovementController = {
	Priority = 20,
	Events = Signal.new(),
}

local state = MovementCore.newState()
local input = MovementCore.emptyInput()
local characterCleanup = Cleanup.new()

local root: BasePart? = nil
local upperCollider: BasePart? = nil
local align: AlignOrientation? = nil
local lastWritten: Vector3? = nil
local wallNormal: Vector3? = nil
local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude
local overlapParams = OverlapParams.new()
overlapParams.FilterType = Enum.RaycastFilterType.Exclude

-- Character setup -----------------------------------------------------------

local function disableDefaultControls()
	local ok, err = pcall(function()
		local playerScripts = player:WaitForChild("PlayerScripts")
		local playerModule = require(playerScripts:WaitForChild("PlayerModule") :: ModuleScript) :: any
		playerModule:GetControls():Disable()
	end)
	if not ok then
		log:warn("could not disable the default PlayerModule controls:", err)
	end
end

local function resetState(reason: string)
	MovementCore.reset(state)
	lastWritten = nil
	wallNormal = nil
	local currentRoot = root
	if currentRoot then
		currentRoot.AssemblyLinearVelocity = Vector3.zero
		local look = currentRoot.CFrame.LookVector
		InputController:SetYaw(math.atan2(-look.X, -look.Z))
	end
	log:debug("movement reset:", reason)
end

local function onCharacterAdded(character: Model)
	characterCleanup:Clean()
	root = nil

	local newRoot = character:WaitForChild("HumanoidRootPart", 10)
	local upper = character:WaitForChild("UpperCollider", 10)
	if not (newRoot and newRoot:IsA("BasePart") and upper and upper:IsA("BasePart")) then
		log:error("character is missing HumanoidRootPart/UpperCollider; is PlayerService running?")
		return
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = "MovementAttachment"
	attachment.Parent = newRoot
	characterCleanup:Add(attachment)

	-- MovementCore owns gravity, so cancel the engine's gravity on the whole assembly.
	local antiGravity = Instance.new("VectorForce")
	antiGravity.Name = "AntiGravity"
	antiGravity.Attachment0 = attachment
	antiGravity.RelativeTo = Enum.ActuatorRelativeTo.World
	antiGravity.ApplyAtCenterOfMass = true
	antiGravity.Force = Vector3.new(0, newRoot.AssemblyMass * workspace.Gravity, 0)
	antiGravity.Parent = newRoot
	characterCleanup:Add(antiGravity)

	local newAlign = Instance.new("AlignOrientation")
	newAlign.Name = "Upright"
	newAlign.Mode = Enum.OrientationAlignmentMode.OneAttachment
	newAlign.Attachment0 = attachment
	newAlign.RigidityEnabled = true
	local initialYaw = InputController:GetLook()
	newAlign.CFrame = CFrame.Angles(0, initialYaw, 0)
	newAlign.Parent = newRoot
	characterCleanup:Add(newAlign)

	characterCleanup:Add(workspace:GetPropertyChangedSignal("Gravity"):Connect(function()
		antiGravity.Force = Vector3.new(0, newRoot.AssemblyMass * workspace.Gravity, 0)
	end))

	raycastParams.FilterDescendantsInstances = { character }
	overlapParams.FilterDescendantsInstances = { character }

	root = newRoot
	upperCollider = upper
	align = newAlign
	resetState("spawn")
end

-- World queries --------------------------------------------------------------

local function hipHeight(crouched: boolean): number
	return if crouched then CHARACTER.CrouchStepHeight else CHARACTER.StepHeight
end

-- Returns the walkable ground hit (if any) and the distance from the root centre to it.
local function probeGround(currentRoot: BasePart, dt: number): (RaycastResult?, number)
	local target = ROOT_HALF + hipHeight(state.Crouched)
	local reach
	if state.Grounded then
		-- Stick to slopes and stairs; look further ahead at higher speeds.
		local speed = Vector3.new(state.Velocity.X, 0, state.Velocity.Z).Magnitude
		reach = target + MovementConfig.Ground.SnapDistance + speed * dt * 1.2
	else
		-- Look ahead by this step's fall so landing happens before the collider touches.
		reach = target + 0.15 + math.max(-state.Velocity.Y, 0) * dt
	end
	local radius = CHARACTER.GroundProbeRadius
	local result =
		workspace:Spherecast(currentRoot.Position, radius, Vector3.new(0, -(reach - radius), 0), raycastParams)
	if result and result.Normal.Y >= WALKABLE_NORMAL_Y then
		return result, result.Distance + radius
	end
	return nil, math.huge
end

local function probeWall(currentRoot: BasePart): Vector3?
	local reach = ROOT_HALF + MovementConfig.WallJump.DetectionDistance
	local origin = currentRoot.Position
	local best: RaycastResult? = nil
	for index = 0, WALL_PROBE_DIRECTIONS - 1 do
		local angle = index / WALL_PROBE_DIRECTIONS * 2 * math.pi
		local direction = Vector3.new(math.cos(angle), 0, math.sin(angle)) * reach
		local result = workspace:Raycast(origin, direction, raycastParams)
		if result and (best == nil or result.Distance < best.Distance) then
			best = result
		end
	end
	return if best then best.Normal else nil
end

local function canStand(currentRoot: BasePart): boolean
	-- Volume between the crouched top and the standing top.
	local rise = CHARACTER.StepHeight - CHARACTER.CrouchStepHeight
	local height = rise + CHARACTER.UpperColliderHeight
	local bottom = currentRoot.Position.Y + ROOT_HALF
	local center = Vector3.new(currentRoot.Position.X, bottom + height / 2, currentRoot.Position.Z)
	local size = Vector3.new(CHARACTER.RootSize - 0.1, height - 0.05, CHARACTER.RootSize - 0.1)
	return #workspace:GetPartBoundsInBox(CFrame.new(center), size, overlapParams) == 0
end

-- Simulation step -------------------------------------------------------------

local function step(dt: number)
	local currentRoot = root
	if currentRoot == nil or currentRoot.Parent == nil or dt <= 0 then
		return
	end

	if InputController:ConsumePress("Restart") then
		Remotes.event("RequestRestart"):FireServer()
	end

	-- 1. Reconcile with physics: adopt velocity changes caused by collisions.
	local actual = currentRoot.AssemblyLinearVelocity
	local written = lastWritten
	if written then
		local velocity = state.Velocity
		local actualFlat = Vector3.new(actual.X, 0, actual.Z)
		if (actualFlat - Vector3.new(written.X, 0, written.Z)).Magnitude > COLLISION_THRESHOLD then
			velocity = actualFlat + Vector3.new(0, velocity.Y, 0)
		end
		if not state.Grounded and math.abs(actual.Y - written.Y) > COLLISION_THRESHOLD then
			velocity = Vector3.new(velocity.X, actual.Y, velocity.Z)
		end
		state.Velocity = velocity
	end

	-- 2. Input in world space from the camera yaw.
	local yaw = InputController:GetLook()
	local forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	local right = Vector3.new(math.cos(yaw), 0, -math.sin(yaw))
	local move = InputController:GetMoveVector()
	input.Move = right * move.X + forward * move.Y
	input.Forward = forward
	input.JumpPressed = InputController:ConsumePress("Jump")
	input.JumpHeld = InputController:IsHeld("Jump")
	input.SlidePressed = InputController:ConsumePress("Slide")
	input.SlideHeld = InputController:IsHeld("Slide")
	input.DashPressed = InputController:ConsumePress("Dash")

	-- 3. Environment.
	local groundHit, groundDistance = probeGround(currentRoot, dt)
	wallNormal = if groundHit == nil then probeWall(currentRoot) else nil
	local environment = {
		Ground = if groundHit then { Normal = groundHit.Normal } else nil,
		WallNormal = wallNormal,
		CanStand = if state.Crouched then canStand(currentRoot) else true,
	}

	-- 4. Simulate.
	local result = MovementCore.step(state, input, environment, dt)

	-- 5. Apply.
	local currentUpper = upperCollider
	if currentUpper then
		currentUpper.CanCollide = not state.Crouched
	end

	local displacement = result.DisplacementVelocity
	local vertical = displacement.Y
	if state.Grounded and groundHit then
		local heightError = (ROOT_HALF + hipHeight(state.Crouched)) - groundDistance
		local hover = CHARACTER.HoverMaxSpeed
		vertical = if math.abs(heightError) < 0.01 then 0 else math.clamp(heightError / dt, -hover, hover)
	end
	local velocity = Vector3.new(displacement.X, vertical, displacement.Z)
	currentRoot.AssemblyLinearVelocity = velocity
	lastWritten = velocity

	local currentAlign = align
	if currentAlign then
		currentAlign.CFrame = CFrame.Angles(0, yaw, 0)
	end

	for _, event in result.Events do
		MovementController.Events:Fire(event.Name, event.Value)
	end
end

-- Lifecycle -------------------------------------------------------------------

function MovementController.Init(_self)
	Remotes.event("CharacterReset").OnClientEvent:Connect(function(reason: any)
		resetState(if type(reason) == "string" then reason else "server")
	end)
	player.CharacterAdded:Connect(onCharacterAdded)
	player.CharacterRemoving:Connect(function()
		characterCleanup:Clean()
		root = nil
		upperCollider = nil
		align = nil
	end)
end

function MovementController.Start(_self)
	disableDefaultControls()
	if player.Character then
		task.spawn(onCharacterAdded, player.Character)
	end
	RunService.PreSimulation:Connect(step)
end

function MovementController.GetState(_self)
	return state
end

function MovementController.GetRoot(_self): BasePart?
	return root
end

function MovementController.GetWallNormal(_self): Vector3?
	return wallNormal
end

-- Weapon recoil / explosion knockback, applied on the next simulation step.
function MovementController.AddVelocity(_self, impulse: Vector3)
	MovementCore.applyImpulse(state, impulse)
end

return MovementController
