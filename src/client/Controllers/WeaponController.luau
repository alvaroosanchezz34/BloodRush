--!strict
--[[
	WeaponController
	Client side of the weapons: input, prediction and presentation. The server
	(CombatService) decides every outcome; this controller only makes firing feel
	instant.

	  * Fire (held), Reload, Weapon1-3 and the mouse wheel select / fire weapons.
	  * Each shot sends FireWeapon(weaponId, origin, direction, shotTime, shotIndex) and
	    immediately plays tracers (spread derived from the server seed with
	    CombatRules.spreadDirections, so they match the server's pellets), camera recoil,
	    viewmodel kick and self knockback (shotgun recoil, rocket jumps).
	  * GRAVEMAKER shells are drawn from ProjectileEvent: the client advances a visual
	    copy; detonations spawn the blast visual and push the player if inside the radius.

	Public:
	  WeaponController.Changed       Signal(state)  after every authoritative update / local prediction
	  WeaponController.HitConfirmed  Signal(result) HitConfirm payload from the server
	  WeaponController:GetState()    -> ClientState
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local WeaponConfig = require(Config:WaitForChild("WeaponConfig") :: ModuleScript)
local CombatRules = require(Shared:WaitForChild("Combat"):WaitForChild("CombatRules") :: ModuleScript)
local Types = require(Shared:WaitForChild("Types"):WaitForChild("Types") :: ModuleScript)
local Remotes = require(Shared:WaitForChild("Remotes"):WaitForChild("Remotes") :: ModuleScript)
local Signal = require(Shared:WaitForChild("Util"):WaitForChild("Signal") :: ModuleScript)

local InputController = require(script.Parent:WaitForChild("InputController") :: ModuleScript)
local MovementController = require(script.Parent:WaitForChild("MovementController") :: ModuleScript)

local player = Players.LocalPlayer

local WEAPON_ORDER: { Types.WeaponId } = { "Rift6", "Breach12", "Gravemaker" }
local TRACER_LIFETIME = 0.07
local TRACER_COLOR = Color3.fromRGB(255, 214, 150)
local SHELL_COLOR = Color3.fromRGB(255, 120, 40)
local BLAST_COLOR = Color3.fromRGB(255, 140, 60)
local BLAST_LIFETIME = 0.35

local WeaponController = {
	Priority = 50,
	Changed = Signal.new(),
	HitConfirmed = Signal.new(),
	Parried = Signal.new(), -- (success: boolean)
	AltCharge = Signal.new(), -- (fraction 0..1, 0 when not charging)
}

export type AmmoView = { Magazine: number, Reserve: number } -- Reserve -1 = infinite

export type ClientState = {
	Health: number,
	MaxHealth: number,
	Equipped: Types.WeaponId,
	Ammo: { [string]: AmmoView },
	Seed: number,
	Dead: boolean,
	Reloading: boolean,
	Ready: boolean, -- first PlayerState received
}

type Shell = { Part: BasePart, Position: Vector3, Velocity: Vector3, Age: number }

local state: ClientState = {
	Health = 100,
	MaxHealth = 100,
	Equipped = "Rift6",
	Ammo = {},
	Seed = 0,
	Dead = false,
	Reloading = false,
	Ready = false,
}
local lastShot: { [string]: number } = {}
local equippedAt = 0
local shotIndex = 0
local shells: { Shell } = {}
local effects: Folder? = nil
local viewmodel: Model? = nil
local viewmodelKick = 0
-- Camera kick still to be recovered (radians) and its recovery rate (radians/s).
local recoilPending = 0
local recoilRecovery = 0
local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude

-- Presentation helpers ---------------------------------------------------------

local function effectsFolder(): Folder
	local folder = effects
	if folder == nil or folder.Parent == nil then
		local newFolder = Instance.new("Folder")
		newFolder.Name = "WeaponEffects"
		newFolder.Parent = workspace
		effects = newFolder
		return newFolder
	end
	return folder
end

local function visualPart(size: Vector3, cframe: CFrame, color: Color3, shape: Enum.PartType?): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Size = size
	part.CFrame = cframe
	if shape then
		part.Shape = shape
	end
	return part
end

local function tracer(from: Vector3, to: Vector3)
	local length = (to - from).Magnitude
	if length < 0.1 then
		return
	end
	local part = visualPart(
		Vector3.new(0.08, 0.08, length),
		CFrame.lookAt(from, to) * CFrame.new(0, 0, -length / 2),
		TRACER_COLOR
	)
	part.Parent = effectsFolder()
	task.delay(TRACER_LIFETIME, part.Destroy, part)
end

local function impact(position: Vector3)
	local part = visualPart(Vector3.one * 0.4, CFrame.new(position), TRACER_COLOR, Enum.PartType.Ball)
	part.Parent = effectsFolder()
	task.delay(TRACER_LIFETIME * 2, part.Destroy, part)
end

local function blast(position: Vector3, radius: number)
	local part = visualPart(Vector3.one, CFrame.new(position), BLAST_COLOR, Enum.PartType.Ball)
	part.Transparency = 0.2
	part.Parent = effectsFolder()
	local started = os.clock()
	local connection
	connection = RunService.RenderStepped:Connect(function()
		local alpha = (os.clock() - started) / BLAST_LIFETIME
		if alpha >= 1 then
			connection:Disconnect()
			part:Destroy()
			return
		end
		part.Size = Vector3.one * (radius * 2 * (0.4 + 0.6 * alpha))
		part.Transparency = 0.2 + 0.8 * alpha
	end)
end

-- Viewmodel ----------------------------------------------------------------------

-- Graybox silhouettes, one per weapon, built from blocks.
local VIEWMODEL_SHAPES: { [string]: { { Size: Vector3, Offset: Vector3, Color: Color3 } } } = {
	Rift6 = {
		{ Size = Vector3.new(0.35, 0.45, 1.5), Offset = Vector3.new(0, 0, -0.3), Color = Color3.fromRGB(60, 58, 58) },
		{
			Size = Vector3.new(0.5, 0.5, 0.55),
			Offset = Vector3.new(0, -0.05, 0.1),
			Color = Color3.fromRGB(150, 22, 26),
		},
		{
			Size = Vector3.new(0.3, 0.75, 0.35),
			Offset = Vector3.new(0, -0.5, 0.45),
			Color = Color3.fromRGB(40, 36, 34),
		},
	},
	Breach12 = {
		{ Size = Vector3.new(0.5, 0.5, 2.4), Offset = Vector3.new(0, 0, -0.6), Color = Color3.fromRGB(70, 66, 62) },
		{
			Size = Vector3.new(0.6, 0.35, 0.9),
			Offset = Vector3.new(0, -0.35, -0.5),
			Color = Color3.fromRGB(150, 22, 26),
		},
		{ Size = Vector3.new(0.4, 0.8, 0.45), Offset = Vector3.new(0, -0.55, 0.5), Color = Color3.fromRGB(40, 36, 34) },
	},
	Gravemaker = {
		{ Size = Vector3.new(0.8, 0.8, 2.2), Offset = Vector3.new(0, 0.05, -0.5), Color = Color3.fromRGB(56, 60, 52) },
		{
			Size = Vector3.new(0.95, 0.95, 0.35),
			Offset = Vector3.new(0, 0.05, -1.6),
			Color = Color3.fromRGB(150, 22, 26),
		},
		{ Size = Vector3.new(0.4, 0.8, 0.45), Offset = Vector3.new(0, -0.6, 0.3), Color = Color3.fromRGB(40, 36, 34) },
	},
}
local VIEWMODEL_OFFSET = CFrame.new(0.62, -0.6, -1.25)
local VIEWMODEL_SCALE = 0.55

local function buildViewmodel(id: string)
	local old = viewmodel
	if old then
		old:Destroy()
	end
	local model = Instance.new("Model")
	model.Name = "Viewmodel"
	local root: Part? = nil
	for _, piece in VIEWMODEL_SHAPES[id] do
		local part = Instance.new("Part")
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Material = Enum.Material.SmoothPlastic
		part.Color = piece.Color
		part.Size = piece.Size * VIEWMODEL_SCALE
		part:SetAttribute("Offset", piece.Offset * VIEWMODEL_SCALE)
		part.Parent = model
		root = root or part
	end
	model.PrimaryPart = root
	model.Parent = workspace.CurrentCamera
	viewmodel = model
end

local function updateViewmodel(dt: number)
	local model = viewmodel
	local camera = workspace.CurrentCamera
	if model == nil or camera == nil then
		return
	end
	viewmodelKick *= math.exp(-14 * dt)
	local hidden = state.Dead or MovementController:GetRoot() == nil
	local base = camera.CFrame
		* VIEWMODEL_OFFSET
		* CFrame.new(0, 0, viewmodelKick)
		* CFrame.Angles(viewmodelKick * 0.6, 0, 0)
	for _, part in model:GetChildren() do
		if part:IsA("BasePart") then
			local offset = part:GetAttribute("Offset")
			part.CFrame = base * CFrame.new(if typeof(offset) == "Vector3" then offset else Vector3.zero)
			part.LocalTransparencyModifier = if hidden then 1 else 0
		end
	end
end

local function muzzlePosition(): Vector3
	local camera = workspace.CurrentCamera
	return (camera.CFrame * VIEWMODEL_OFFSET * CFrame.new(0, 0.05, -1.1)).Position
end

-- Firing -------------------------------------------------------------------------

local function ammoOf(id: string): AmmoView
	return state.Ammo[id] or { Magazine = 0, Reserve = 0 }
end

local function setEquipped(id: Types.WeaponId)
	if state.Equipped == id or not state.Ready then
		return
	end
	state.Equipped = id
	equippedAt = os.clock()
	state.Reloading = false
	buildViewmodel(id)
	Remotes.event("EquipWeapon"):FireServer(id)
	WeaponController.Changed:Fire(state)
end

local function cycle(step: number)
	local index = table.find(WEAPON_ORDER, state.Equipped) or 1
	setEquipped(WEAPON_ORDER[(index - 1 + step) % #WEAPON_ORDER + 1])
end

local function fire()
	local id = state.Equipped
	local cfg = WeaponConfig[id]
	local now = os.clock()
	local ammo = ammoOf(id)
	if state.Dead or not state.Ready or now - equippedAt < cfg.EquipTime then
		return
	end
	if not CombatRules.fireIntervalOk(lastShot[id], now, cfg.FireInterval, 1) then
		return
	end
	if ammo.Magazine <= 0 then
		if not state.Reloading then
			Remotes.event("ReloadWeapon"):FireServer()
		end
		return
	end
	if state.Reloading and cfg.Ammo.ReloadMode ~= "PerRound" then
		return
	end

	local camera = workspace.CurrentCamera
	local origin = camera.CFrame.Position
	local direction = camera.CFrame.LookVector
	shotIndex += 1
	lastShot[id] = now
	ammo.Magazine -= 1 -- predicted; corrected by the next PlayerState
	state.Reloading = false
	Remotes.event("FireWeapon"):FireServer(id, origin, direction, workspace:GetServerTimeNow(), shotIndex)

	-- Presentation.
	local character = player.Character
	raycastParams.FilterDescendantsInstances = { character :: Instance, effectsFolder(), camera }
	local muzzle = muzzlePosition()
	if cfg.FireMode ~= "Projectile" then
		local range = cfg.Range
		for _, dir in CombatRules.spreadDirections(direction, cfg.SpreadDegrees, cfg.Pellets, state.Seed, shotIndex) do
			local hit = workspace:Raycast(origin, dir * range, raycastParams)
			local finish = if hit then hit.Position else origin + dir * range
			tracer(muzzle, finish)
			if hit then
				impact(hit.Position)
			end
		end
	end

	local recoil = cfg.Recoil
	InputController:AddLook(math.rad((math.random() * 2 - 1) * recoil.CameraYawRandom), math.rad(recoil.CameraPitch))
	recoilPending += math.rad(recoil.CameraPitch)
	recoilRecovery = math.rad(recoil.RecoverySpeed)
	viewmodelKick = math.min(viewmodelKick + recoil.CameraPitch * 0.08, 0.6)
	if recoil.SelfKnockback > 0 then
		local grounded = MovementController:GetState().Grounded
		local scale = if grounded then recoil.GroundedKnockbackMultiplier else 1
		MovementController:AddVelocity(-direction * recoil.SelfKnockback * scale)
	end
	WeaponController.Changed:Fire(state)
end

-- Projectiles ---------------------------------------------------------------------

local function onProjectileEvent(kind: any, a: any, b: any, _owner: any)
	local projectile = WeaponConfig.Gravemaker.Projectile :: Types.ProjectileConfig
	if kind == "Spawn" and typeof(a) == "Vector3" and typeof(b) == "Vector3" then
		local part = visualPart(Vector3.one * projectile.Radius * 2, CFrame.new(a), SHELL_COLOR, Enum.PartType.Ball)
		part.Parent = effectsFolder()
		table.insert(shells, { Part = part, Position = a, Velocity = b, Age = 0 })
	elseif kind == "Detonate" and typeof(a) == "Vector3" then
		-- Remove the visual shell closest to the blast.
		local best, bestDistance = nil, math.huge
		for index, shell in shells do
			local distance = (shell.Position - a).Magnitude
			if distance < bestDistance then
				best, bestDistance = index, distance
			end
		end
		if best then
			shells[best].Part:Destroy()
			table.remove(shells, best)
		end
		local radius = if type(b) == "number" then b else projectile.SplashRadius
		blast(a, radius)
		-- Rocket jump: predicted locally, the server already applied the self damage.
		local root = MovementController:GetRoot()
		if root and not state.Dead then
			local offset = root.Position - a
			local multiplier = CombatRules.splashMultiplier(offset.Magnitude, radius, projectile.SplashMinMultiplier)
			if multiplier > 0 then
				local away = if offset.Magnitude > 0.01 then offset.Unit else Vector3.yAxis
				-- Bias upward so floor blasts launch instead of sliding the player.
				local push = (away + Vector3.new(0, 0.6, 0)).Unit
				MovementController:AddVelocity(push * projectile.SelfKnockback * multiplier)
			end
		end
	end
end

local function stepShells(dt: number)
	local projectile = WeaponConfig.Gravemaker.Projectile :: Types.ProjectileConfig
	for index = #shells, 1, -1 do
		local shell = shells[index]
		shell.Age += dt
		if shell.Age > projectile.Lifetime + 0.5 then
			shell.Part:Destroy()
			table.remove(shells, index)
		else
			shell.Velocity -= Vector3.new(0, projectile.Gravity * dt, 0)
			shell.Position += shell.Velocity * dt
			shell.Part.CFrame = CFrame.new(shell.Position)
		end
	end
end

-- Lifecycle -----------------------------------------------------------------------

local function onPlayerState(payload: any)
	if type(payload) ~= "table" then
		return
	end
	local wasEquipped = state.Equipped
	state.Health = payload.Health
	state.MaxHealth = payload.MaxHealth
	state.Ammo = payload.Ammo
	state.Seed = payload.Seed
	state.Dead = payload.Dead
	state.Reloading = payload.Reloading
	-- The server's equipped weapon only wins when it differs for a reason (respawn).
	if not state.Ready or (payload.Equipped ~= wasEquipped and os.clock() - equippedAt > 0.5) then
		state.Equipped = payload.Equipped
		buildViewmodel(state.Equipped)
	end
	state.Ready = true
	WeaponController.Changed:Fire(state)
end

-- Alt fire and parry ----------------------------------------------------------------

local altChargeStart: number? = nil
local lastAlt: { [string]: number } = {}

local function sendAlt(id: Types.WeaponId)
	local cfg = WeaponConfig[id]
	local alt = cfg.AltFire
	local now = os.clock()
	local ammo = ammoOf(id)
	if state.Dead or not state.Ready or now - equippedAt < cfg.EquipTime then
		return
	end
	if now - (lastAlt[id] or -math.huge) < alt.Cooldown or ammo.Magazine < alt.AmmoCost then
		return
	end
	local camera = workspace.CurrentCamera
	local origin = camera.CFrame.Position
	local direction = camera.CFrame.LookVector
	lastAlt[id] = now
	lastShot[id] = now
	shotIndex += 1
	ammo.Magazine -= alt.AmmoCost
	Remotes.event("AltFire"):FireServer(id, origin, direction, workspace:GetServerTimeNow(), shotIndex)

	local muzzle = muzzlePosition()
	if id == "Rift6" then
		raycastParams.FilterDescendantsInstances = { player.Character :: Instance, effectsFolder(), camera }
		local hit = workspace:Raycast(origin, direction * cfg.Range, raycastParams)
		local finish = if hit then hit.Position else origin + direction * cfg.Range
		for _ = 1, 3 do
			tracer(muzzle, finish) -- stacked tracers read as a thicker, brighter beam
		end
		InputController:AddLook(0, math.rad(cfg.Recoil.CameraPitch * 3))
		recoilPending += math.rad(cfg.Recoil.CameraPitch * 3)
		recoilRecovery = math.rad(cfg.Recoil.RecoverySpeed)
		viewmodelKick = 0.6
	elseif id == "Breach12" then
		local params = alt.Params
		blast(origin + direction * params.Range * 0.5, params.Range * 0.5)
		-- The wave throws the shooter backward (and up when aiming down).
		MovementController:AddVelocity(-direction * params.SelfLaunchSpeed)
		viewmodelKick = 0.6
	end
	WeaponController.Changed:Fire(state)
end

local function updateAltFire()
	local id = state.Equipped
	local params = WeaponConfig[id].AltFire.Params
	local chargeTime = params.ChargeTime
	if chargeTime == nil then
		if InputController:ConsumePress("AltFire") then
			sendAlt(id)
		end
		return
	end
	-- Charged alt fire: hold to charge, release to fire once charged.
	InputController:ConsumePress("AltFire")
	if InputController:IsHeld("AltFire") then
		altChargeStart = altChargeStart or os.clock()
		WeaponController.AltCharge:Fire(math.clamp((os.clock() - (altChargeStart :: number)) / chargeTime, 0, 1))
	elseif altChargeStart then
		local charged = os.clock() - altChargeStart >= chargeTime
		altChargeStart = nil
		WeaponController.AltCharge:Fire(0)
		if charged then
			sendAlt(id)
		end
	end
end

local function updateParry()
	if InputController:ConsumePress("Parry") and not state.Dead then
		Remotes.event("Parry"):FireServer(workspace.CurrentCamera.CFrame.LookVector)
		viewmodelKick = -0.5 -- shove the weapon forward: a punch
	end
end

local function update(dt: number)
	updateAltFire()
	updateParry()
	if recoilPending > 0 then
		local back = math.min(recoilPending, recoilRecovery * dt)
		recoilPending -= back
		InputController:AddLook(0, -back)
	end
	if InputController:ConsumePress("Weapon1") then
		setEquipped("Rift6")
	elseif InputController:ConsumePress("Weapon2") then
		setEquipped("Breach12")
	elseif InputController:ConsumePress("Weapon3") then
		setEquipped("Gravemaker")
	elseif InputController:ConsumePress("NextWeapon") then
		cycle(1)
	end
	if InputController:ConsumePress("Reload") then
		Remotes.event("ReloadWeapon"):FireServer()
	end
	if InputController:IsHeld("Fire") then
		fire()
	end
	stepShells(dt)
	updateViewmodel(dt)
end

function WeaponController.Init(_self)
	Remotes.event("PlayerState").OnClientEvent:Connect(onPlayerState)
	Remotes.event("HitConfirm").OnClientEvent:Connect(function(result: any)
		if type(result) == "table" then
			WeaponController.HitConfirmed:Fire(result)
		end
	end)
	Remotes.event("ProjectileEvent").OnClientEvent:Connect(onProjectileEvent)
	Remotes.event("ParryResult").OnClientEvent:Connect(function(success: any)
		WeaponController.Parried:Fire(success == true)
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.MouseWheel and input.Position.Z ~= 0 then
			cycle(if input.Position.Z > 0 then -1 else 1)
		end
	end)
end

function WeaponController.Start(_self)
	RunService:BindToRenderStep("BloodRushWeapons", Enum.RenderPriority.Camera.Value + 1, update)
end

function WeaponController.GetState(_self): ClientState
	return state
end

return WeaponController
