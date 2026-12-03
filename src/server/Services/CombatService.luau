--!strict
--[[
	CombatService
	Server authority for weapons, player health and the Blood Engine.

	FireWeapon handler: type-check (CombatRules.parseFire) -> rate limit -> equipped,
	alive, not reloading, ammo, fire interval, strictly increasing shot index, origin
	near the server's head -> re-cast every pellet (spread derived from the player's
	seed and the shot index) -> damage enemies -> heal by distance -> HitConfirm.

	GRAVEMAKER shells are simulated here with per-step raycasts (ProjectileService
	logic lives in this module while there is a single projectile weapon).

	  CombatService:DamagePlayer(player, amount) -> number (damage taken)
	  CombatService:GetState(player) -> PlayerCombat?
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local CombatConfig = require(Shared.Config.CombatConfig)
local WeaponConfig = require(Shared.Config.WeaponConfig)
local CombatRules = require(Shared.Combat.CombatRules)
local Types = require(Shared.Types.Types)
local Remotes = require(Shared.Remotes.Remotes)
local RateLimiter = require(Shared.Util.RateLimiter)
local Log = require(Shared.Util.Log)
local Signal = require(Shared.Util.Signal)

local EnemyService = require(script.Parent.EnemyService)
local PlayerService = require(script.Parent.PlayerService)

local log = Log.new("CombatService")

local HEALTH = CombatConfig.Health
local BLOOD = CombatConfig.Blood
local VALIDATION = CombatConfig.Validation
local WEAPON_ORDER: { Types.WeaponId } = { "Rift6", "Breach12", "Gravemaker" }

type AmmoState = { Magazine: number, Reserve: number }

export type PlayerCombat = {
	Health: number,
	Dead: boolean,
	Equipped: Types.WeaponId,
	EquippedAt: number,
	Ammo: { [Types.WeaponId]: AmmoState },
	LastShot: { [Types.WeaponId]: number },
	LastShotIndex: number,
	ReloadToken: number,
	Reloading: boolean,
	Seed: number,
	HealBudget: CombatRules.HealBudget,
	LastHitAt: number,
	LastAlt: { [Types.WeaponId]: number },
	ParryLockUntil: number,
}

type Projectile = {
	Owner: Player,
	Position: Vector3,
	Velocity: Vector3,
	Age: number,
	Id: number,
}

local CombatService = {
	Priority = 40,
	-- Style hooks for ScoreService: (player, eventName) and (player, healthLost).
	StyleEvent = Signal.new(),
	PlayerDamaged = Signal.new(),
}

local states: { [Player]: PlayerCombat } = {}
local projectiles: { Projectile } = {}
local shellCounter = 0
local function nextShellId(): number
	shellCounter += 1
	return shellCounter
end
local fireLimiter = RateLimiter.new(VALIDATION.CombatRequestsPerSecond, VALIDATION.CombatRequestBurst)
local actionLimiter = RateLimiter.new(10, 6)
local random = Random.new()

local function newState(): PlayerCombat
	local ammo = {}
	for _, id in WEAPON_ORDER do
		local cfg = WeaponConfig[id]
		ammo[id] = { Magazine = cfg.Ammo.Magazine, Reserve = cfg.Ammo.Reserve }
	end
	return {
		Health = HEALTH.Start,
		Dead = false,
		Equipped = "Rift6",
		EquippedAt = 0,
		Ammo = ammo,
		LastShot = {},
		LastShotIndex = -1,
		ReloadToken = 0,
		Reloading = false,
		Seed = random:NextInteger(1, 2 ^ 30),
		HealBudget = CombatRules.newHealBudget(BLOOD.MaxHealPerSecond),
		LastHitAt = -math.huge,
		LastAlt = {},
		ParryLockUntil = 0,
	}
end

local function sendState(player: Player, state: PlayerCombat)
	-- Mirrored as attributes for other server systems, tooling and spectators.
	player:SetAttribute("Health", state.Health)
	player:SetAttribute("Dead", state.Dead)
	local ammo = {}
	for id, value in state.Ammo do
		-- math.huge does not survive remotes reliably; -1 means infinite reserve.
		ammo[id] = {
			Magazine = value.Magazine,
			Reserve = if value.Reserve == math.huge then -1 else value.Reserve,
		}
	end
	Remotes.event("PlayerState"):FireClient(player, {
		Health = state.Health,
		MaxHealth = HEALTH.Max,
		Equipped = state.Equipped,
		Ammo = ammo,
		Seed = state.Seed,
		Dead = state.Dead,
		Reloading = state.Reloading,
	})
end

local function getRoot(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function getHead(player: Player): BasePart?
	local character = player.Character
	local head = if character then character:FindFirstChild("Head") else nil
	return if head and head:IsA("BasePart") then head else nil
end

local function heal(state: PlayerCombat, amount: number): number
	if state.Dead or amount <= 0 then
		return 0
	end
	local granted = CombatRules.takeHeal(state.HealBudget, math.min(amount, HEALTH.Max - state.Health), os.clock())
	state.Health += granted
	return granted
end

local function killPlayer(player: Player, state: PlayerCombat)
	state.Dead = true
	state.Health = 0
	sendState(player, state)
	log:info(`{player.Name} died`)
	task.delay(HEALTH.RestartDelay, function()
		if states[player] == state and player.Parent then
			PlayerService:Respawn(player, "Death")
		end
	end)
end

function CombatService.DamagePlayer(_self, player: Player, amount: number): number
	local state = states[player]
	if state == nil or state.Dead or amount <= 0 then
		return 0
	end
	local now = os.clock()
	if now - state.LastHitAt < HEALTH.PostHitInvulnerability then
		return 0
	end
	state.LastHitAt = now
	local taken = math.min(state.Health, amount)
	state.Health -= taken
	CombatService.PlayerDamaged:Fire(player, taken)
	if state.Health <= 0 then
		killPlayer(player, state)
	else
		sendState(player, state)
	end
	return taken
end

function CombatService.GetState(_self, player: Player): PlayerCombat?
	return states[player]
end

-- Damage + Blood Engine for one enemy hit. Returns dealt, killed, healed.
local function hitEnemy(
	player: Player,
	state: PlayerCombat,
	enemy: Model,
	amount: number,
	isWeakpoint: boolean
): (number, boolean, number)
	local config = EnemyService:GetConfig(enemy)
	if config == nil then
		return 0, false, 0
	end
	local enemyPosition = if enemy.PrimaryPart then enemy.PrimaryPart.Position else nil
	local dealt, killed, staggered = EnemyService:ApplyDamage(enemy, amount, isWeakpoint)
	local root = getRoot(player)
	local healed = 0
	if root and dealt > 0 and enemyPosition then
		local distance = (enemyPosition - root.Position).Magnitude
		local amountToHeal = dealt * CombatRules.bloodHealFraction(distance, BLOOD) * config.BloodMultiplier
		if killed and distance <= BLOOD.CloseRange then
			amountToHeal += BLOOD.CloseKillBonusHeal
		end
		healed = heal(state, amountToHeal)

		-- Style events describing how the hit/kill happened.
		if staggered then
			CombatService.StyleEvent:Fire(player, "Interrupt")
		end
		if killed then
			CombatService.StyleEvent:Fire(player, "Kill")
			if isWeakpoint then
				CombatService.StyleEvent:Fire(player, "WeakpointKill")
			end
			if distance <= BLOOD.CloseRange then
				CombatService.StyleEvent:Fire(player, "CloseRangeKill")
			end
			if os.clock() - state.EquippedAt <= 1 and state.EquippedAt > 0 then
				CombatService.StyleEvent:Fire(player, "WeaponSwapKill")
			end
			local params = RaycastParams.new()
			params.FilterDescendantsInstances = { player.Character :: Instance }
			if workspace:Raycast(root.Position, Vector3.new(0, -6, 0), params) == nil then
				CombatService.StyleEvent:Fire(player, "AerialKill")
			end
		end
	end
	return dealt, killed, healed
end

local function castParams(player: Player): RaycastParams
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	local exclude: { Instance } = {}
	if player.Character then
		table.insert(exclude, player.Character)
	end
	params.FilterDescendantsInstances = exclude
	return params
end

type Result = { Hits: number, Weakpoints: number, Kills: number, Heal: number, Damage: number }

-- Sends HitConfirm and awards one MultiKill per extra kill from the same action.
local function confirm(player: Player, result: Result)
	for _ = 2, result.Kills do
		CombatService.StyleEvent:Fire(player, "MultiKill")
	end
	Remotes.event("HitConfirm"):FireClient(player, result)
end

local function fireHitscan(
	player: Player,
	state: PlayerCombat,
	cfg: Types.WeaponConfig,
	request: CombatRules.FireRequest
)
	local result: Result = { Hits = 0, Weakpoints = 0, Kills = 0, Heal = 0, Damage = 0 }
	local params = castParams(player)
	local directions =
		CombatRules.spreadDirections(request.Direction, cfg.SpreadDegrees, cfg.Pellets, state.Seed, request.ShotIndex)
	-- Pellets hitting the same enemy are summed first so the kill and heal are attributed once.
	local perEnemy: { [Model]: { Damage: number, Weakpoint: boolean } } = {}
	for _, direction in directions do
		local hit = workspace:Raycast(request.Origin, direction * cfg.Range, params)
		if hit then
			local enemy = EnemyService:GetEnemyFromPart(hit.Instance)
			if enemy then
				local weakpoint = hit.Instance:HasTag("Weakpoint")
				local multiplier = CombatRules.falloffMultiplier(hit.Distance, cfg.Falloff)
				if weakpoint then
					local attribute = hit.Instance:GetAttribute("WeakpointMultiplier")
					multiplier *= cfg.WeakpointMultiplier * (if type(attribute) == "number" then attribute else 1)
				end
				local entry = perEnemy[enemy] or { Damage = 0, Weakpoint = false }
				entry.Damage += cfg.Damage * multiplier
				entry.Weakpoint = entry.Weakpoint or weakpoint
				perEnemy[enemy] = entry
				result.Hits += 1
				if weakpoint then
					result.Weakpoints += 1
				end
			end
		end
	end
	for enemy, entry in perEnemy do
		local dealt, killed, healed = hitEnemy(player, state, enemy, entry.Damage, entry.Weakpoint)
		result.Damage += dealt
		result.Heal += healed
		if killed then
			result.Kills += 1
		end
	end
	return result
end

local function explode(owner: Player, position: Vector3, radiusMultiplier: number?)
	local cfg = WeaponConfig.Gravemaker
	local projectile = cfg.Projectile :: Types.ProjectileConfig
	local radius = projectile.SplashRadius * (radiusMultiplier or 1)
	local state = states[owner]
	local result: Result = { Hits = 0, Weakpoints = 0, Kills = 0, Heal = 0, Damage = 0 }
	if state then
		local seen: { [Model]: boolean } = {}
		local overlap = OverlapParams.new()
		for _, part in workspace:GetPartBoundsInRadius(position, radius, overlap) do
			local enemy = EnemyService:GetEnemyFromPart(part)
			if enemy and not seen[enemy] and enemy.PrimaryPart then
				seen[enemy] = true
				local distance = (enemy.PrimaryPart.Position - position).Magnitude
				local multiplier = CombatRules.splashMultiplier(distance, radius, projectile.SplashMinMultiplier)
				local damage = projectile.SplashDamage * math.max(multiplier, projectile.SplashMinMultiplier)
				local dealt, killed, healed = hitEnemy(owner, state, enemy, damage, false)
				result.Hits += 1
				result.Damage += dealt
				result.Heal += healed
				if killed then
					result.Kills += 1
				end
			end
		end
		-- Self damage (knockback is applied by the client's prediction of the blast).
		local root = getRoot(owner)
		if root then
			local distance = (root.Position - position).Magnitude
			local multiplier = CombatRules.splashMultiplier(distance, radius, projectile.SplashMinMultiplier)
			if multiplier > 0 then
				CombatService:DamagePlayer(
					owner,
					projectile.SplashDamage * multiplier * projectile.SelfDamageMultiplier
				)
			end
		end
	end
	Remotes.event("ProjectileEvent"):FireAllClients("Detonate", position, radius)
	if state then
		confirm(owner, result)
		sendState(owner, state)
	end
end

local function stepProjectiles(dt: number)
	local projectileCfg = WeaponConfig.Gravemaker.Projectile :: Types.ProjectileConfig
	for index = #projectiles, 1, -1 do
		local shell = projectiles[index]
		shell.Age += dt
		shell.Velocity -= Vector3.new(0, projectileCfg.Gravity * dt, 0)
		local step = shell.Velocity * dt
		local params = castParams(shell.Owner)
		local hit = workspace:Spherecast(shell.Position, projectileCfg.Radius, step, params)
		if hit then
			table.remove(projectiles, index)
			local enemy = EnemyService:GetEnemyFromPart(hit.Instance)
			local state = states[shell.Owner]
			if enemy and state then
				hitEnemy(shell.Owner, state, enemy, WeaponConfig.Gravemaker.Damage, false)
			end
			explode(shell.Owner, hit.Position)
		elseif shell.Age >= projectileCfg.Lifetime then
			table.remove(projectiles, index)
		else
			shell.Position += step
		end
	end
end

local function finishReload(player: Player, state: PlayerCombat, id: Types.WeaponId, token: number)
	if state.ReloadToken ~= token or state.Dead then
		return
	end
	local cfg = WeaponConfig[id]
	local ammo = state.Ammo[id]
	local missing = cfg.Ammo.Magazine - ammo.Magazine
	local amount = if cfg.Ammo.ReloadMode == "PerRound" then 1 else missing
	amount = math.min(amount, ammo.Reserve)
	ammo.Magazine += amount
	ammo.Reserve -= amount
	if cfg.Ammo.ReloadMode == "PerRound" and ammo.Magazine < cfg.Ammo.Magazine and ammo.Reserve > 0 then
		-- Shell by shell; firing interrupts it.
		state.ReloadToken += 1
		local nextToken = state.ReloadToken
		task.delay(cfg.Ammo.ReloadTime, finishReload, player, state, id, nextToken)
	else
		state.Reloading = false
	end
	sendState(player, state)
end

local function startReload(player: Player, state: PlayerCombat)
	local id = state.Equipped
	local cfg = WeaponConfig[id]
	local ammo = state.Ammo[id]
	if state.Reloading or state.Dead or ammo.Magazine >= cfg.Ammo.Magazine or ammo.Reserve <= 0 then
		return
	end
	state.Reloading = true
	state.ReloadToken += 1
	task.delay(cfg.Ammo.ReloadTime, finishReload, player, state, id, state.ReloadToken)
	sendState(player, state)
end

local function onFire(player: Player, ...: any)
	if not fireLimiter:Allow(player) then
		return
	end
	local state = states[player]
	if state == nil or state.Dead then
		return
	end
	local request, reason = CombatRules.parseFire(...)
	if request == nil then
		log:debug(`{player.Name} fire rejected: {reason}`)
		return
	end
	local id = request.WeaponId
	local cfg = WeaponConfig[id]
	local ammo = state.Ammo[id]
	local now = os.clock()
	if id ~= state.Equipped or now - state.EquippedAt < cfg.EquipTime * VALIDATION.FireIntervalTolerance then
		return
	end
	if request.ShotIndex <= state.LastShotIndex then
		return
	end
	if not CombatRules.fireIntervalOk(state.LastShot[id], now, cfg.FireInterval, VALIDATION.FireIntervalTolerance) then
		return
	end
	if ammo.Magazine <= 0 then
		return
	end
	if state.Reloading then
		if cfg.Ammo.ReloadMode == "PerRound" then
			state.Reloading = false -- firing interrupts a shell-by-shell reload
			state.ReloadToken += 1
		else
			return
		end
	end
	local head = getHead(player)
	if head == nil or not CombatRules.originOk(request.Origin, head.Position, VALIDATION.MaxShotOriginDeviation) then
		log:debug(`{player.Name} fire rejected: origin`)
		return
	end

	state.LastShotIndex = request.ShotIndex
	state.LastShot[id] = now
	ammo.Magazine -= 1

	if cfg.FireMode == "Projectile" then
		local projectileCfg = cfg.Projectile :: Types.ProjectileConfig
		table.insert(projectiles, {
			Owner = player,
			Position = request.Origin,
			Velocity = request.Direction * projectileCfg.Speed,
			Age = 0,
			Id = nextShellId(),
		})
		Remotes.event("ProjectileEvent")
			:FireAllClients("Spawn", request.Origin, request.Direction * projectileCfg.Speed, player.UserId)
	else
		local result = fireHitscan(player, state, cfg, request)
		confirm(player, result)
	end
	if ammo.Magazine <= 0 then
		startReload(player, state)
	end
	sendState(player, state)
end

-- Alt fire -----------------------------------------------------------------------

-- RIFT-6 "Fault Line": charged piercing round. Detonates own shells it passes near.
local function faultLine(player: Player, state: PlayerCombat, request: CombatRules.FireRequest): Result
	local cfg = WeaponConfig.Rift6
	local params = cfg.AltFire.Params
	local result: Result = { Hits = 0, Weakpoints = 0, Kills = 0, Heal = 0, Damage = 0 }
	local rayParams = castParams(player)
	local exclude = rayParams.FilterDescendantsInstances
	local origin = request.Origin
	local remaining = cfg.Range
	local damage = params.Damage
	local pierced = 0
	local hitEnemies: { [Model]: boolean } = {}
	local endPoint = origin + request.Direction * cfg.Range
	while remaining > 0 and pierced < params.MaxPierce do
		rayParams.FilterDescendantsInstances = exclude
		local hit = workspace:Raycast(origin, request.Direction * remaining, rayParams)
		if hit == nil then
			break
		end
		local enemy = EnemyService:GetEnemyFromPart(hit.Instance)
		if enemy == nil then
			endPoint = hit.Position
			break
		end
		if not hitEnemies[enemy] then
			hitEnemies[enemy] = true
			local weakpoint = hit.Instance:HasTag("Weakpoint")
			local dealt, killed, healed =
				hitEnemy(player, state, enemy, damage * (if weakpoint then cfg.WeakpointMultiplier else 1), weakpoint)
			result.Hits += 1
			result.Damage += dealt
			result.Heal += healed
			if weakpoint then
				result.Weakpoints += 1
			end
			if killed then
				result.Kills += 1
			end
			pierced += 1
			damage *= params.PierceDamageFalloff
		end
		-- Continue past this enemy.
		table.insert(exclude, enemy)
		remaining -= (hit.Position - origin).Magnitude
		origin = hit.Position
	end
	-- Shells crossed by the round explode with the airborne bonus.
	local length = (endPoint - request.Origin).Magnitude
	local projectileCfg = WeaponConfig.Gravemaker.Projectile :: Types.ProjectileConfig
	for index = #projectiles, 1, -1 do
		local shell = projectiles[index]
		if
			shell.Owner == player
			and CombatRules.distanceToRay(request.Origin, request.Direction, length, shell.Position) <= 2.5
		then
			table.remove(projectiles, index)
			CombatService.StyleEvent:Fire(player, "ShellPierce")
			explode(player, shell.Position, projectileCfg.AirborneRadiusMultiplier)
		end
	end
	return result
end

-- BREACH-12 "Breach Wave": point-blank cone; launches enemies away (player launch is client-side).
local function breachWave(player: Player, state: PlayerCombat, request: CombatRules.FireRequest): Result
	local params = WeaponConfig.Breach12.AltFire.Params
	local result: Result = { Hits = 0, Weakpoints = 0, Kills = 0, Heal = 0, Damage = 0 }
	for _, part in workspace:GetPartBoundsInRadius(request.Origin, params.Range + 3, OverlapParams.new()) do
		local enemy = EnemyService:GetEnemyFromPart(part)
		local root = if enemy then enemy.PrimaryPart else nil
		if enemy and root and not (result :: any)[enemy] then
			(result :: any)[enemy] = true
			if
				CombatRules.inFrontCone(
					request.Origin,
					request.Direction,
					root.Position,
					params.Range + 1.5,
					params.ConeDegrees
				)
			then
				local dealt, killed, healed = hitEnemy(player, state, enemy, params.Damage, false)
				result.Hits += 1
				result.Damage += dealt
				result.Heal += healed
				if killed then
					result.Kills += 1
				else
					local push = Vector3.new(request.Direction.X, 0, request.Direction.Z)
					push = if push.Magnitude > 0.01 then push.Unit else Vector3.zero
					EnemyService:Knockback(enemy, push * params.EnemyKnockback + Vector3.new(0, 18, 0))
				end
			end
		end
	end
	-- Drop the bookkeeping keys before the result goes over the network.
	return { Hits = result.Hits, Weakpoints = 0, Kills = result.Kills, Heal = result.Heal, Damage = result.Damage }
end

-- GRAVEMAKER "Dead Man's Switch": detonate the newest shell in flight, wider blast.
local function deadMansSwitch(player: Player)
	local params = WeaponConfig.Gravemaker.AltFire.Params
	local projectileCfg = WeaponConfig.Gravemaker.Projectile :: Types.ProjectileConfig
	local newest, newestIndex = nil, nil
	for index, shell in projectiles do
		if shell.Owner == player and shell.Age >= params.MinFlightTime and (newest == nil or shell.Id > newest.Id) then
			newest, newestIndex = shell, index
		end
	end
	if newest and newestIndex then
		table.remove(projectiles, newestIndex)
		CombatService.StyleEvent:Fire(player, "AirborneDetonation")
		explode(player, newest.Position, projectileCfg.AirborneRadiusMultiplier)
	end
end

local function onAltFire(player: Player, ...: any)
	if not fireLimiter:Allow(player) then
		return
	end
	local state = states[player]
	if state == nil or state.Dead then
		return
	end
	local request = CombatRules.parseFire(...)
	if request == nil or request.WeaponId ~= state.Equipped then
		return
	end
	local id = request.WeaponId
	local cfg = WeaponConfig[id]
	local alt = cfg.AltFire
	local now = os.clock()
	if now - state.EquippedAt < cfg.EquipTime * VALIDATION.FireIntervalTolerance then
		return
	end
	if now - (state.LastAlt[id] or -math.huge) < alt.Cooldown * VALIDATION.FireIntervalTolerance then
		return
	end
	local ammo = state.Ammo[id]
	if ammo.Magazine < alt.AmmoCost or (state.Reloading and cfg.Ammo.ReloadMode ~= "PerRound") then
		return
	end
	-- The charge cannot be shorter than ChargeTime since the last primary shot.
	local charge = alt.Params.ChargeTime
	if
		charge
		and now - (state.LastShot[id] or -math.huge)
			< (charge + cfg.FireInterval) * VALIDATION.FireIntervalTolerance
	then
		return
	end
	local head = getHead(player)
	if head == nil or not CombatRules.originOk(request.Origin, head.Position, VALIDATION.MaxShotOriginDeviation) then
		return
	end

	state.LastAlt[id] = now
	state.LastShot[id] = now
	ammo.Magazine -= alt.AmmoCost
	state.Reloading = false
	state.ReloadToken += 1
	if id == "Rift6" then
		confirm(player, faultLine(player, state, request))
	elseif id == "Breach12" then
		confirm(player, breachWave(player, state, request))
	else
		deadMansSwitch(player)
	end
	if ammo.Magazine <= 0 then
		startReload(player, state)
	end
	sendState(player, state)
end

-- Parry ----------------------------------------------------------------------------

local function onParry(player: Player, facing: any)
	if not actionLimiter:Allow(player) then
		return
	end
	local state = states[player]
	local parry = CombatConfig.Parry
	if state == nil or state.Dead or not CombatRules.isFiniteVector(facing) or facing.Magnitude < 0.5 then
		return
	end
	local now = os.clock()
	if now < state.ParryLockUntil then
		return
	end
	local root = getRoot(player)
	if root == nil then
		return
	end
	local parried = EnemyService:TryParry(player, root.Position, facing.Unit, player:GetNetworkPing())
	if parried then
		local healed = heal(state, parry.HealOnParry)
		CombatService.StyleEvent:Fire(player, "Parry")
		-- A successful parry also grants a short immunity so the interrupted hit cannot land.
		state.LastHitAt = now
		Remotes.event("ParryResult"):FireClient(player, true, healed)
		sendState(player, state)
	else
		state.ParryLockUntil = now + parry.WhiffCooldown
		Remotes.event("ParryResult"):FireClient(player, false, 0)
	end
end

local function onEquip(player: Player, weaponId: any)
	if not actionLimiter:Allow(player) then
		return
	end
	local state = states[player]
	if state == nil or type(weaponId) ~= "string" or WeaponConfig[weaponId] == nil then
		return
	end
	if state.Equipped == weaponId then
		return
	end
	state.Equipped = weaponId :: Types.WeaponId
	state.EquippedAt = os.clock()
	state.Reloading = false
	state.ReloadToken += 1
	local ammo = state.Ammo[state.Equipped]
	if ammo.Magazine <= 0 then
		startReload(player, state)
	end
	sendState(player, state)
end

local function onReload(player: Player)
	if not actionLimiter:Allow(player) then
		return
	end
	local state = states[player]
	if state then
		startReload(player, state)
	end
end

function CombatService.Init(_self)
	Remotes.event("FireWeapon").OnServerEvent:Connect(onFire)
	Remotes.event("EquipWeapon").OnServerEvent:Connect(onEquip)
	Remotes.event("ReloadWeapon").OnServerEvent:Connect(onReload)
	Remotes.event("AltFire").OnServerEvent:Connect(onAltFire)
	Remotes.event("Parry").OnServerEvent:Connect(onParry)
	EnemyService.AttackHit:Connect(function(player: Player, damage: number)
		CombatService:DamagePlayer(player, damage)
	end)

	PlayerService.Respawned:Connect(function(player: Player, reason: string)
		local previous = states[player]
		local state = newState()
		if previous and reason ~= "Spawn" then
			state.Equipped = previous.Equipped
		end
		states[player] = state
		sendState(player, state)
	end)

	Players.PlayerRemoving:Connect(function(player: Player)
		states[player] = nil
		fireLimiter:Forget(player)
		actionLimiter:Forget(player)
		for index = #projectiles, 1, -1 do
			if projectiles[index].Owner == player then
				table.remove(projectiles, index)
			end
		end
	end)
end

function CombatService.Start(_self)
	RunService.Heartbeat:Connect(stepProjectiles)
end

return CombatService
