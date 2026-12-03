--!strict
--[[
	EnemyService
	Server-owned enemies: spawning, health, damage, death and AI.

	Every enemy is a Model tagged "Enemy" with attributes EnemyId, Archetype, Health,
	MaxHealth and State. Damageable parts are tagged "Hurtbox"; weak points are also
	tagged "Weakpoint" and carry a WeakpointMultiplier attribute.

	Physics: enemy assemblies are unanchored and server-owned (SetNetworkOwner(nil)),
	driven by a planar LinearVelocity and an AlignOrientation, so Roblox replication
	interpolates them smoothly on clients. Gravity is left to the engine.

	AI (state machine, one table per enemy, stepped on Heartbeat):
	  Idle -> Chase -> Windup -> Active -> Recover -> Chase
	  Staggered and Dead are reachable from any state.
	Numbers come from EnemyConfig; attack resolution is reported through AttackHit so
	CombatService (which owns player health) applies the damage.

	  EnemyService:GetEnemyFromPart(part) -> Model?
	  EnemyService:ApplyDamage(model, amount, isWeakpoint) -> (dealt, killed, interruptedAttack)
	  EnemyService:GetConfig(model) -> Types.EnemyConfig?
	  EnemyService:Spawn(archetype, groundPosition) -> Model
	  EnemyService.Died       Signal(model, archetype, position)
	  EnemyService.AttackHit  Signal(player, damage, model, attackId)
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local PhysicsService = game:GetService("PhysicsService")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local EnemyConfig = require(Shared.Config.EnemyConfig)
local Types = require(Shared.Types.Types)
local Signal = require(Shared.Util.Signal)
local CombatRules = require(Shared.Combat.CombatRules)
local CombatConfig = require(Shared.Config.CombatConfig)
local Log = require(Shared.Util.Log)
local Remotes = require(Shared.Remotes.Remotes)

local PlayerService = require(script.Parent.PlayerService)

local log = Log.new("EnemyService")

local ENEMY_TAG = "Enemy"
local HURTBOX_TAG = "Hurtbox"
local WEAKPOINT_TAG = "Weakpoint"
local TRAINING_RESPAWN_DELAY = 4
local MELEE_CONE_DOT = math.cos(math.rad(70))
local LUNGE_HIT_RADIUS = 4
-- Chasers stop this far from the player (centre to centre); a lunge stops on contact.
local STOP_DISTANCE = 5.5
local STAGGER_TIME = 0.7
local ENEMY_GROUP = "Enemies"
local PLAYER_GROUP = "Players"
-- Ground positions of the hub encounter in the Movement Lab.
local TRAINING_SPOTS = {
	Vector3.new(-22, 0, -8),
	Vector3.new(22, 0, -8),
	Vector3.new(0, 0, -30),
}

local BODY_COLOR = Color3.fromRGB(70, 58, 54)
local WINDUP_COLOR = Color3.fromRGB(230, 120, 40)
local PUMP_COLOR = Color3.fromRGB(196, 32, 36)

type AIState = "Idle" | "Chase" | "Windup" | "Active" | "Recover" | "Staggered"

type Brain = {
	Model: Model,
	Config: Types.EnemyConfig,
	Root: BasePart,
	Mover: LinearVelocity,
	Align: AlignOrientation,
	State: AIState,
	StateTime: number,
	Target: Player?,
	Attack: Types.EnemyAttackConfig?,
	AttackHitDone: boolean,
	LungeDirection: Vector3,
	Cooldowns: { [string]: number },
	RecentDamage: { { At: number, Amount: number } },
	Tinted: { BasePart },
}

local EnemyService = {
	Priority = 30,
	Died = Signal.new(),
	AttackHit = Signal.new(),
}

local nextId = 0
local brains: { [Model]: Brain } = {}
local folder: Folder? = nil
local encounterGeneration = 0

-- Construction ----------------------------------------------------------------------

local function part(model: Model, name: string, size: Vector3, cframe: CFrame, color: Color3): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Size = size
	p.CFrame = cframe
	p.Color = color
	p.Material = Enum.Material.Metal
	p.CanCollide = false
	p.Massless = true
	p.TopSurface = Enum.SurfaceType.Smooth
	p.BottomSurface = Enum.SurfaceType.Smooth
	p.Parent = model
	CollectionService:AddTag(p, HURTBOX_TAG)
	return p
end

local function weldTo(root: BasePart, other: BasePart)
	local weld = Instance.new("WeldConstraint")
	weld.Part0 = root
	weld.Part1 = other
	weld.Parent = other
end

-- Graybox SCRAPPER: hunched torso on two legs, long claw arms and an exposed red pump.
local function buildScrapper(ground: Vector3): (Model, Brain)
	local config = EnemyConfig.Scrapper
	nextId += 1
	local model = Instance.new("Model")
	model.Name = `Scrapper{nextId}`
	local base = CFrame.new(ground) * CFrame.Angles(0, math.pi, 0)

	-- Root: an invisible capsule-ish box that carries the collision and the movers.
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.new(2.6, 5.4, 2.6)
	root.CFrame = base * CFrame.new(0, 2.75, 0)
	root.Transparency = 1
	root.CanCollide = true
	root.CustomPhysicalProperties = PhysicalProperties.new(1, 0, 0, 100, 100)
	root.Parent = model

	local torso = part(model, "Torso", Vector3.new(3, 3.2, 2.2), base * CFrame.new(0, 3.9, 0), BODY_COLOR)
	local pieces = {
		torso,
		part(model, "LegL", Vector3.new(0.9, 2.3, 0.9), base * CFrame.new(-0.9, 1.15, 0), BODY_COLOR),
		part(model, "LegR", Vector3.new(0.9, 2.3, 0.9), base * CFrame.new(0.9, 1.15, 0), BODY_COLOR),
		part(model, "ClawL", Vector3.new(0.7, 2.8, 0.7), base * CFrame.new(-2, 3.4, -0.6), BODY_COLOR),
		part(model, "ClawR", Vector3.new(0.7, 2.8, 0.7), base * CFrame.new(2, 3.4, -0.6), BODY_COLOR),
	}
	local pump = part(model, "Pump", Vector3.new(1.4, 1.2, 1.4), base * CFrame.new(0, 6.1, 0.2), PUMP_COLOR)
	pump.Material = Enum.Material.Neon
	CollectionService:AddTag(pump, WEAKPOINT_TAG)
	pump:SetAttribute("WeakpointMultiplier", config.WeakpointMultiplier)
	for _, piece in pieces do
		weldTo(root, piece)
	end
	weldTo(root, pump)

	local attachment = Instance.new("Attachment")
	attachment.Parent = root
	local mover = Instance.new("LinearVelocity")
	mover.Attachment0 = attachment
	mover.RelativeTo = Enum.ActuatorRelativeTo.World
	mover.VelocityConstraintMode = Enum.VelocityConstraintMode.Plane
	mover.PrimaryTangentAxis = Vector3.xAxis
	mover.SecondaryTangentAxis = Vector3.zAxis
	mover.MaxForce = 1e6
	mover.PlaneVelocity = Vector2.zero
	mover.Parent = root
	local align = Instance.new("AlignOrientation")
	align.Mode = Enum.OrientationAlignmentMode.OneAttachment
	align.Attachment0 = attachment
	align.MaxTorque = 1e7
	align.Responsiveness = 30
	align.CFrame = base.Rotation
	align.Parent = root

	model.PrimaryPart = root
	model:SetAttribute("EnemyId", nextId)
	model:SetAttribute("Archetype", config.Archetype)
	model:SetAttribute("MaxHealth", config.MaxHealth)
	model:SetAttribute("Health", config.MaxHealth)
	model:SetAttribute("State", "Idle")

	local brain: Brain = {
		Model = model,
		Config = config,
		Root = root,
		Mover = mover,
		Align = align,
		State = "Idle",
		StateTime = 0,
		Target = nil,
		Attack = nil,
		AttackHitDone = false,
		LungeDirection = Vector3.zero,
		Cooldowns = {},
		RecentDamage = {},
		Tinted = { torso, pieces[4], pieces[5] },
	}
	return model, brain
end

function EnemyService.Spawn(_self, archetype: string, ground: Vector3): Model
	assert(archetype == "Scrapper", `archetype {archetype} is not implemented yet`)
	local model, brain = buildScrapper(ground)
	for _, descendant in model:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = ENEMY_GROUP
		end
	end
	model.Parent = folder
	brain.Root:SetNetworkOwner(nil)
	brains[model] = brain
	CollectionService:AddTag(model, ENEMY_TAG)
	return model
end

-- Queries / damage -----------------------------------------------------------------------

function EnemyService.GetEnemyFromPart(_self, hit: Instance): Model?
	local current: Instance? = hit
	while current and current ~= workspace do
		if current:IsA("Model") and CollectionService:HasTag(current, ENEMY_TAG) then
			return current
		end
		current = current.Parent
	end
	return nil
end

function EnemyService.GetConfig(_self, model: Model): Types.EnemyConfig?
	local brain = brains[model]
	return if brain then brain.Config else nil
end

local function setState(brain: Brain, newState: AIState)
	brain.State = newState
	brain.StateTime = 0
	brain.Model:SetAttribute("State", newState)
	-- While staggered the body is free so knockback and parry pushes carry it.
	brain.Mover.Enabled = newState ~= "Staggered"
	local tint = if newState == "Windup" then WINDUP_COLOR else BODY_COLOR
	for _, piece in brain.Tinted do
		piece.Color = tint
	end
end

function EnemyService.ApplyDamage(_self, model: Model, amount: number, isWeakpoint: boolean): (number, boolean, boolean)
	local brain = brains[model]
	local health = model:GetAttribute("Health")
	if brain == nil or type(health) ~= "number" or health <= 0 or amount <= 0 then
		return 0, false, false
	end
	local config = brain.Config
	local dealt = math.min(health, amount * (if isWeakpoint then 1 else config.ArmorMultiplier))
	health -= dealt
	model:SetAttribute("Health", health)
	if health > 0 then
		Remotes.unreliableEvent("EnemyFeedback"):FireAllClients("Hit", model, brain.Root.Position, dealt)
	end

	if health > 0 then
		-- Stagger: enough damage inside the window interrupts whatever it was doing.
		local now = os.clock()
		table.insert(brain.RecentDamage, { At = now, Amount = dealt })
		local recent = 0
		for index = #brain.RecentDamage, 1, -1 do
			local entry = brain.RecentDamage[index]
			if now - entry.At > config.StaggerWindow then
				table.remove(brain.RecentDamage, index)
			else
				recent += entry.Amount
			end
		end
		local interrupted = false
		if config.StaggerDamage > 0 and recent >= config.StaggerDamage and brain.State ~= "Staggered" then
			interrupted = brain.State == "Windup" or brain.State == "Active"
			table.clear(brain.RecentDamage)
			setState(brain, "Staggered")
		end
		return dealt, false, interrupted
	end

	local position = brain.Root.Position
	brains[model] = nil
	CollectionService:RemoveTag(model, ENEMY_TAG)
	EnemyService.Died:Fire(model, config.Archetype, position)
	Remotes.unreliableEvent("EnemyFeedback"):FireAllClients("Death", model, position, dealt)
	model:Destroy()
	return dealt, true, false
end

-- AI -------------------------------------------------------------------------------------

-- Parry: finds an attack from an enemy targeting `player` that is about to land or is
-- landing, within reach and in front of the player. Interrupts it and returns the enemy.
function EnemyService.TryParry(_self, player: Player, origin: Vector3, facing: Vector3, latency: number): Model?
	local parry = CombatConfig.Parry
	local compensation = math.clamp(latency, 0, parry.MaxLatencyCompensation)
	for model, brain in brains do
		local attack = brain.Attack
		if
			attack
			and attack.Parryable
			and brain.Target == player
			and (brain.State == "Windup" or brain.State == "Active")
			and not brain.AttackHitDone
		then
			local elapsed = if brain.State == "Windup" then brain.StateTime else attack.Windup + brain.StateTime
			local reach = parry.MeleeRange + (if attack.Kind == "Charge" then 4 else 0)
			if
				CombatRules.parryTimingOk(elapsed, attack.Windup, attack.ActiveTime, parry.Window, compensation)
				and CombatRules.inFrontCone(origin, facing, brain.Root.Position, reach, parry.ConeDegrees)
			then
				brain.AttackHitDone = true
				if attack.InterruptsOnParry then
					setState(brain, "Staggered")
					local away = Vector3.new(brain.Root.Position.X - origin.X, 0, brain.Root.Position.Z - origin.Z)
					if away.Magnitude > 0.01 then
						brain.Root.AssemblyLinearVelocity = away.Unit * 30 + Vector3.new(0, 12, 0)
					end
				end
				return model
			end
		end
	end
	return nil
end

-- Pushes an enemy (staggering it so its movers release the body).
function EnemyService.Knockback(_self, model: Model, velocity: Vector3)
	local brain = brains[model]
	if brain == nil then
		return
	end
	setState(brain, "Staggered")
	brain.Root.AssemblyLinearVelocity = velocity
end

local function playerRoot(player: Player): BasePart?
	if player:GetAttribute("Dead") == true then
		return nil
	end
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function findTarget(brain: Brain): (Player?, BasePart?)
	local best, bestRoot, bestDistance = nil, nil, brain.Config.DetectionRange
	for _, player in Players:GetPlayers() do
		local root = playerRoot(player)
		if root then
			local distance = (root.Position - brain.Root.Position).Magnitude
			if distance < bestDistance then
				best, bestRoot, bestDistance = player, root, distance
			end
		end
	end
	return best, bestRoot
end

local function flatDirection(from: Vector3, to: Vector3): Vector3
	local offset = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	return if offset.Magnitude > 0.01 then offset.Unit else Vector3.zero
end

local function face(brain: Brain, direction: Vector3)
	if direction.Magnitude > 0 then
		brain.Align.CFrame = CFrame.lookAt(Vector3.zero, direction)
	end
end

local function move(brain: Brain, velocity: Vector3)
	brain.Mover.PlaneVelocity = Vector2.new(velocity.X, velocity.Z)
end

local function chooseAttack(brain: Brain, distance: number, now: number): Types.EnemyAttackConfig?
	for _, attack in brain.Config.Attacks do
		local ready = now >= (brain.Cooldowns[attack.Id] or 0)
		-- Charges only from mid range; melee only up close.
		local inRange = if attack.Kind == "Charge"
			then distance > 9 and distance <= attack.Range
			else distance <= attack.Range
		if ready and inRange then
			return attack
		end
	end
	return nil
end

local function resolveMelee(brain: Brain, attack: Types.EnemyAttackConfig)
	local target = brain.Target
	local root = if target then playerRoot(target) else nil
	if target == nil or root == nil then
		return
	end
	local offset = root.Position - brain.Root.Position
	local flat = Vector3.new(offset.X, 0, offset.Z)
	local facing = brain.Root.CFrame.LookVector
	if flat.Magnitude <= attack.Range + 1.5 and (flat.Magnitude < 1 or flat.Unit:Dot(facing) >= MELEE_CONE_DOT) then
		brain.AttackHitDone = true
		EnemyService.AttackHit:Fire(target, attack.Damage, brain.Model, attack.Id)
	end
end

local function stepBrain(brain: Brain, dt: number, now: number)
	brain.StateTime += dt
	local config = brain.Config
	local state = brain.State

	if state == "Staggered" then
		move(brain, Vector3.zero)
		if brain.StateTime >= STAGGER_TIME then
			setState(brain, "Chase")
		end
		return
	end

	local target, targetRoot = brain.Target, nil
	if target then
		targetRoot = playerRoot(target)
		if
			targetRoot == nil
			or (targetRoot.Position - brain.Root.Position).Magnitude > config.LoseTargetRange
			or target.Parent == nil
		then
			brain.Target, target, targetRoot = nil, nil, nil
		end
	end
	if target == nil then
		target, targetRoot = findTarget(brain)
		brain.Target = target
	end

	if targetRoot == nil then
		move(brain, Vector3.zero)
		if state ~= "Idle" then
			setState(brain, "Idle")
		end
		return
	end

	local position = brain.Root.Position
	local direction = flatDirection(position, targetRoot.Position)
	local distance = (Vector3.new(targetRoot.Position.X, position.Y, targetRoot.Position.Z) - position).Magnitude

	if state == "Idle" or state == "Chase" then
		if state == "Idle" then
			setState(brain, "Chase")
		end
		face(brain, direction)
		local attack = chooseAttack(brain, distance, now)
		if attack then
			brain.Attack = attack
			brain.AttackHitDone = false
			brain.Cooldowns[attack.Id] = now + attack.Windup + attack.ActiveTime + attack.Cooldown
			setState(brain, "Windup")
			move(brain, Vector3.zero)
		else
			-- Stop just inside claw reach instead of pushing into the player.
			local speed = if distance > STOP_DISTANCE then config.MoveSpeed else 0
			move(brain, direction * speed)
		end
	elseif state == "Windup" then
		local attack = brain.Attack :: Types.EnemyAttackConfig
		-- Tracks the player during most of the telegraph, then commits.
		if brain.StateTime < attack.Windup * 0.7 then
			face(brain, direction)
			brain.LungeDirection = direction
		end
		move(brain, Vector3.zero)
		if brain.StateTime >= attack.Windup then
			setState(brain, "Active")
		end
	elseif state == "Active" then
		local attack = brain.Attack :: Types.EnemyAttackConfig
		if attack.Kind == "Charge" then
			local reached = (targetRoot.Position - position).Magnitude <= LUNGE_HIT_RADIUS
			move(brain, if reached then Vector3.zero else brain.LungeDirection * (attack.Range / attack.ActiveTime))
			if not brain.AttackHitDone and (targetRoot.Position - position).Magnitude <= LUNGE_HIT_RADIUS then
				brain.AttackHitDone = true
				EnemyService.AttackHit:Fire(target, attack.Damage, brain.Model, attack.Id)
			end
		else
			move(brain, Vector3.zero)
			if not brain.AttackHitDone then
				resolveMelee(brain, attack)
			end
		end
		if brain.StateTime >= attack.ActiveTime then
			setState(brain, "Recover")
			move(brain, Vector3.zero)
		end
	elseif state == "Recover" then
		local attack = brain.Attack :: Types.EnemyAttackConfig
		move(brain, Vector3.zero)
		if brain.StateTime >= attack.Recovery then
			brain.Attack = nil
			setState(brain, "Chase")
		end
	end
end

local function step(dt: number)
	local now = os.clock()
	for model, brain in brains do
		if model.Parent == nil then
			brains[model] = nil
		else
			stepBrain(brain, dt, now)
		end
	end
end

-- Lifecycle ----------------------------------------------------------------------------------

local function placeHubEncounter()
	for _, spot in TRAINING_SPOTS do
		local model = EnemyService:Spawn("Scrapper", spot)
		model:SetAttribute("SpawnSpot", spot)
	end
end

-- Removes every enemy and places the hub encounter again (player death / restart).
function EnemyService.ResetEncounter(_self)
	encounterGeneration += 1
	for model in brains do
		brains[model] = nil
		model:Destroy()
	end
	placeHubEncounter()
end

local function assignPlayerGroup(character: Model)
	for _, descendant in character:GetDescendants() do
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = PLAYER_GROUP
		end
	end
	character.DescendantAdded:Connect(function(descendant)
		if descendant:IsA("BasePart") then
			descendant.CollisionGroup = PLAYER_GROUP
		end
	end)
end

function EnemyService.Init(_self)
	local newFolder = Instance.new("Folder")
	newFolder.Name = "Enemies"
	newFolder.Parent = workspace
	folder = newFolder

	-- Enemies never shove the player or stand on them; attacks are resolved by range.
	PhysicsService:RegisterCollisionGroup(ENEMY_GROUP)
	PhysicsService:RegisterCollisionGroup(PLAYER_GROUP)
	PhysicsService:CollisionGroupSetCollidable(ENEMY_GROUP, PLAYER_GROUP, false)
	Players.PlayerAdded:Connect(function(player: Player)
		player.CharacterAdded:Connect(assignPlayerGroup)
	end)
	for _, player in Players:GetPlayers() do
		player.CharacterAdded:Connect(assignPlayerGroup)
		if player.Character then
			assignPlayerGroup(player.Character)
		end
	end

	PlayerService.Respawned:Connect(function(_player: Player, reason: string)
		if reason == "Death" or reason == "Restart" then
			EnemyService:ResetEncounter()
		end
	end)
end

function EnemyService.Start(_self)
	placeHubEncounter()
	-- Hub encounter: a dead SCRAPPER is replaced at the spot it originally guarded.
	EnemyService.Died:Connect(function(model: Model)
		local spawnAt = model:GetAttribute("SpawnSpot")
		local generation = encounterGeneration
		if typeof(spawnAt) == "Vector3" then
			task.delay(TRAINING_RESPAWN_DELAY, function()
				if generation == encounterGeneration then
					local replacement = EnemyService:Spawn("Scrapper", spawnAt)
					replacement:SetAttribute("SpawnSpot", spawnAt)
				end
			end)
		end
	end)
	RunService.Heartbeat:Connect(step)
	log:info(`{#TRAINING_SPOTS} SCRAPPER(s) placed in the hub`)
end

return EnemyService
