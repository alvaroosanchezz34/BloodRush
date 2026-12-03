--!strict
--[[
	PlayerService
	Character lifecycle and movement sanity checks.

	  * Builds StarterPlayer.StarterCharacter from MovementConfig.Character: a hovering
	    body (HumanoidRootPart cube + UpperCollider + Head) with the Humanoid state
	    machine disabled, so the client's MovementController fully owns locomotion.
	  * Spawns the character after the client reports ClientReady (CharacterAutoLoads is
	    off in default.project.json), so controllers are listening before it exists.
	  * Restart (RequestRestart) and falling below the kill height teleport the
	    character back to the spawn instantly; the client is told to reset its movement.
	  * Validates client-owned movement: displacement between checks must stay within
	    MovementConfig.Validation bounds, otherwise the character is put back.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")

local Shared = ReplicatedStorage.Shared
local MovementConfig = require(Shared.Config.MovementConfig)
local Remotes = require(Shared.Remotes.Remotes)
local RateLimiter = require(Shared.Util.RateLimiter)
local Log = require(Shared.Util.Log)
local Signal = require(Shared.Util.Signal)

local LevelService = require(script.Parent.LevelService)

local log = Log.new("PlayerService")

local CHARACTER = MovementConfig.Character
local VALIDATION = MovementConfig.Validation

type Tracked = {
	Root: BasePart,
	LastValid: Vector3,
	Elapsed: number,
	Grace: number,
}

local PlayerService = {
	Priority = 20,
	-- Fired after every server teleport to the spawn (spawn, restart, fall, death). Args: player, reason.
	Respawned = Signal.new(),
}

local tracked: { [Player]: Tracked } = {}
local spawned: { [Player]: boolean } = {}
local restartLimiter = RateLimiter.new(2, 3)

local function weld(part0: BasePart, part1: BasePart)
	local constraint = Instance.new("WeldConstraint")
	constraint.Part0 = part0
	constraint.Part1 = part1
	constraint.Parent = part1
end

local function buildStarterCharacter()
	local existing = StarterPlayer:FindFirstChild("StarterCharacter")
	if existing then
		existing:Destroy()
	end

	local physics = PhysicalProperties.new(CHARACTER.Density, 0, 0, 100, 100) -- frictionless: no wall sticking
	local rootHalf = CHARACTER.RootSize / 2

	local model = Instance.new("Model")
	model.Name = "StarterCharacter"

	local root = Instance.new("Part")
	root.Name = "HumanoidRootPart"
	root.Size = Vector3.one * CHARACTER.RootSize
	root.CFrame = CFrame.new(0, CHARACTER.StepHeight + rootHalf, 0)
	root.Transparency = 1
	root.CanCollide = true
	root.CustomPhysicalProperties = physics
	root.TopSurface = Enum.SurfaceType.Smooth
	root.BottomSurface = Enum.SurfaceType.Smooth
	root.Parent = model

	local upper = Instance.new("Part")
	upper.Name = "UpperCollider"
	upper.Size = Vector3.new(CHARACTER.RootSize, CHARACTER.UpperColliderHeight, CHARACTER.RootSize)
	upper.CFrame = root.CFrame * CFrame.new(0, rootHalf + CHARACTER.UpperColliderHeight / 2, 0)
	upper.Transparency = 1
	upper.CanCollide = true
	upper.Massless = true
	upper.CustomPhysicalProperties = physics
	upper.Parent = model
	weld(root, upper)

	local head = Instance.new("Part")
	head.Name = "Head"
	head.Size = Vector3.one
	head.CFrame = root.CFrame * CFrame.new(0, MovementConfig.Camera.EyeHeight, 0)
	head.Transparency = 1
	head.CanCollide = false
	head.Massless = true
	head.Parent = model
	weld(root, head)

	local humanoid = Instance.new("Humanoid")
	humanoid.EvaluateStateMachine = false -- MovementController drives the body
	humanoid.RequiresNeck = false
	humanoid.BreakJointsOnDeath = false
	humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	humanoid.Parent = model

	model.PrimaryPart = root
	model.Parent = StarterPlayer
end

local function spawnCFrame(): CFrame
	-- The level gives a ground point; lift the root to its standing hover height.
	return LevelService:GetSpawnCFrame() + Vector3.new(0, CHARACTER.StepHeight + CHARACTER.RootSize / 2, 0)
end

local function placeAtSpawn(player: Player, reason: string)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not (character and root and root:IsA("BasePart")) then
		return
	end
	character:PivotTo(spawnCFrame())
	root.AssemblyLinearVelocity = Vector3.zero
	tracked[player] = {
		Root = root,
		LastValid = root.Position,
		Elapsed = 0,
		Grace = VALIDATION.GraceAfterTeleport,
	}
	Remotes.event("CharacterReset"):FireClient(player, reason)
	PlayerService.Respawned:Fire(player, reason)
end

local function spawnCharacter(player: Player)
	local ok, err = pcall(function()
		player:LoadCharacterAsync()
	end)
	if not ok then
		log:error(`LoadCharacterAsync failed for {player.Name}:`, err)
		spawned[player] = nil
		return
	end
	placeAtSpawn(player, "Spawn")
	log:info(`{player.Name} spawned`)
end

local function respawn(player: Player, reason: string)
	if player.Character and player.Character.Parent then
		placeAtSpawn(player, reason)
	elseif spawned[player] then
		spawnCharacter(player)
	end
end

local function validate(dt: number)
	local killHeight = LevelService:GetKillHeight()
	for player, entry in tracked do
		local root = entry.Root
		if root.Parent == nil then
			tracked[player] = nil
			continue
		end
		local position = root.Position

		if position.Y < killHeight then
			respawn(player, "Fell")
			continue
		end

		if entry.Grace > 0 then
			-- After a server teleport the client may still report pre-teleport positions.
			entry.Grace -= dt
			if entry.Grace <= 0 then
				entry.LastValid = position
				entry.Elapsed = 0
			end
			continue
		end

		entry.Elapsed += dt
		if entry.Elapsed < VALIDATION.CheckInterval then
			continue
		end

		local delta = position - entry.LastValid
		local horizontal = Vector3.new(delta.X, 0, delta.Z).Magnitude
		local allowedHorizontal = VALIDATION.MaxHorizontalSpeed * entry.Elapsed + VALIDATION.ToleranceStuds
		local allowedVertical = VALIDATION.MaxVerticalSpeed * entry.Elapsed + VALIDATION.ToleranceStuds
		if horizontal > allowedHorizontal or math.abs(delta.Y) > allowedVertical then
			log:warn(
				string.format(
					"%s moved %.1f studs horizontally / %.1f vertically in %.2fs; correcting",
					player.Name,
					horizontal,
					delta.Y,
					entry.Elapsed
				)
			)
			local character = player.Character
			if character then
				character:PivotTo(CFrame.new(entry.LastValid) * root.CFrame.Rotation)
			end
			entry.Grace = VALIDATION.GraceAfterTeleport
			Remotes.event("CharacterReset"):FireClient(player, "Correction")
		else
			entry.LastValid = position
		end
		entry.Elapsed = 0
	end
end

function PlayerService.Init(_self)
	buildStarterCharacter()

	Remotes.event("ClientReady").OnServerEvent:Connect(function(player: Player)
		if spawned[player] then
			return
		end
		spawned[player] = true
		spawnCharacter(player)
	end)

	Remotes.event("RequestRestart").OnServerEvent:Connect(function(player: Player)
		if not restartLimiter:Allow(player) then
			return
		end
		respawn(player, "Restart")
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		tracked[player] = nil
		spawned[player] = nil
		restartLimiter:Forget(player)
	end)
end

-- Puts the player back at the spawn (used by CombatService after a death).
function PlayerService.Respawn(_self, player: Player, reason: string)
	respawn(player, reason)
end

function PlayerService.Start(_self)
	RunService.Heartbeat:Connect(validate)
end

return PlayerService
