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
}

type Projectile = {
	Owner: Player,
	Position: Vector3,
	Velocity: Vector3,
	Age: number,
}

local CombatService = {
	Priority = 40,
}

local states: { [Player]: PlayerCombat } = {}
local projectiles: { Projectile } = {}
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
	local dealt, killed = EnemyService:ApplyDamage(enemy, amount, isWeakpoint)
	local root = getRoot(player)
	local healed = 0
	if root and dealt > 0 and enemy.PrimaryPart then
		local distance = (enemy.PrimaryPart.Position - root.Position).Magnitude
		local amountToHeal = dealt * CombatRules.bloodHealFraction(distance, BLOOD) * config.BloodMultiplier
		if killed and distance <= BLOOD.CloseRange then
			amountToHeal += BLOOD.CloseKillBonusHeal
		end
		healed = heal(state, amountToHeal)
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

local function explode(owner: Player, position: Vector3)
	local cfg = WeaponConfig.Gravemaker
	local projectile = cfg.Projectile :: Types.ProjectileConfig
	local state = states[owner]
	local result: Result = { Hits = 0, Weakpoints = 0, Kills = 0, Heal = 0, Damage = 0 }
	if state then
		local seen: { [Model]: boolean } = {}
		local overlap = OverlapParams.new()
		for _, part in workspace:GetPartBoundsInRadius(position, projectile.SplashRadius, overlap) do
			local enemy = EnemyService:GetEnemyFromPart(part)
			if enemy and not seen[enemy] and enemy.PrimaryPart then
				seen[enemy] = true
				local distance = (enemy.PrimaryPart.Position - position).Magnitude
				local multiplier =
					CombatRules.splashMultiplier(distance, projectile.SplashRadius, projectile.SplashMinMultiplier)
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
			local multiplier =
				CombatRules.splashMultiplier(distance, projectile.SplashRadius, projectile.SplashMinMultiplier)
			if multiplier > 0 then
				CombatService:DamagePlayer(
					owner,
					projectile.SplashDamage * multiplier * projectile.SelfDamageMultiplier
				)
			end
		end
	end
	Remotes.event("ProjectileEvent"):FireAllClients("Detonate", position)
	if state then
		Remotes.event("HitConfirm"):FireClient(owner, result)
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
		})
		Remotes.event("ProjectileEvent")
			:FireAllClients("Spawn", request.Origin, request.Direction * projectileCfg.Speed, player.UserId)
	else
		local result = fireHitscan(player, state, cfg, request)
		Remotes.event("HitConfirm"):FireClient(player, result)
	end
	if ammo.Magazine <= 0 then
		startReload(player, state)
	end
	sendState(player, state)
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
