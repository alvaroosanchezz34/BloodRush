--!strict
--[[
	ConfigValidator
	Checks every configuration module for invalid values and broken cross-references.
	Both bootstraps run validateAll() at startup; with GameConfig.StrictConfigValidation
	the server refuses to start on errors. Each validate* function takes the config as
	a parameter so tests can feed deliberately broken data.

	Every function returns nothing and appends human-readable messages to `errors`.
]]

local Config = script.Parent
local Types = require(script.Parent.Parent.Types.Types)

type Errors = { string }

local SOUND_GROUPS: { Types.SoundGroupName } = { "Master", "Music", "SFX", "Voice", "UI" }
local RANK_ORDER: { Types.StyleRankId } = { "D", "C", "B", "A", "S", "SS", "SSS" }
local MAX_CAMERA_FOV = 120 -- Camera.FieldOfView upper limit in Roblox
local MAX_SOUND_VOLUME = 10 -- Sound.Volume upper limit in Roblox

local ConfigValidator = {}

-- Helpers -------------------------------------------------------------------

local function fail(errors: Errors, message: string)
	table.insert(errors, message)
end

local function isNumber(value: any): boolean
	return type(value) == "number" and value == value -- rejects NaN
end

local function positive(errors: Errors, path: string, value: any)
	if not (isNumber(value) and value > 0) then
		fail(errors, `{path} must be a positive number (got {tostring(value)})`)
	end
end

local function nonNegative(errors: Errors, path: string, value: any)
	if not (isNumber(value) and value >= 0) then
		fail(errors, `{path} must be >= 0 (got {tostring(value)})`)
	end
end

local function inRange(errors: Errors, path: string, value: any, min: number, max: number)
	if not (isNumber(value) and value >= min and value <= max) then
		fail(errors, `{path} must be within [{min}, {max}] (got {tostring(value)})`)
	end
end

local function positiveInteger(errors: Errors, path: string, value: any)
	if not (isNumber(value) and value >= 1 and value % 1 == 0) then
		fail(errors, `{path} must be a positive integer (got {tostring(value)})`)
	end
end

local function isAssetId(value: any): boolean
	return type(value) == "string" and (value == "" or string.match(value, "^rbxassetid://%d+$") ~= nil)
end

-- Validates every numeric field in a flat section is positive, except listed keys.
local function allPositive(errors: Errors, path: string, section: { [string]: any }, except: { [string]: boolean }?)
	for key, value in section do
		if type(value) == "number" and not (except and except[key]) then
			positive(errors, `{path}.{key}`, value)
		end
	end
end

-- Movement ------------------------------------------------------------------

function ConfigValidator.validateMovement(movement: any, errors: Errors)
	allPositive(errors, "Movement.Ground", movement.Ground)
	allPositive(errors, "Movement.Air", movement.Air)
	allPositive(errors, "Movement.Jump", movement.Jump, { AirJumps = true })
	allPositive(errors, "Movement.Slide", movement.Slide, { CameraOffsetY = true })
	allPositive(errors, "Movement.Dash", movement.Dash, { InvulnerabilityTime = true })
	nonNegative(errors, "Movement.Dash.InvulnerabilityTime", movement.Dash.InvulnerabilityTime)
	allPositive(errors, "Movement.WallJump", movement.WallJump)
	allPositive(errors, "Movement.Camera", movement.Camera)
	allPositive(errors, "Movement.Validation", movement.Validation)

	local character = movement.Character
	local ground = movement.Ground
	local air = movement.Air
	local jump = movement.Jump
	local slide = movement.Slide
	local dash = movement.Dash
	local camera = movement.Camera
	local validation = movement.Validation

	if character.CrouchStepHeight >= character.StepHeight then
		fail(errors, "Movement.Character.CrouchStepHeight must be below StepHeight")
	end
	if character.GroundProbeRadius >= character.RootSize / 2 then
		fail(errors, "Movement.Character.GroundProbeRadius must be smaller than half of RootSize")
	end
	if camera.EyeHeight > character.RootSize / 2 + character.UpperColliderHeight then
		fail(errors, "Movement.Camera.EyeHeight must stay inside the standing body")
	end
	if camera.EyeHeight + slide.CameraOffsetY > character.RootSize / 2 then
		fail(errors, "Movement.Camera.EyeHeight + Slide.CameraOffsetY must stay inside the crouched body")
	end
	if slide.CrouchSpeed >= ground.MaxSpeed then
		fail(errors, "Movement.Slide.CrouchSpeed must be below Ground.MaxSpeed")
	end
	if slide.MaxSlopeSpeed < slide.MaxSpeed then
		fail(errors, "Movement.Slide.MaxSlopeSpeed must be >= Slide.MaxSpeed")
	end

	inRange(errors, "Movement.Ground.MaxSlopeDegrees", ground.MaxSlopeDegrees, 1, 89)
	inRange(errors, "Movement.Jump.CoyoteTime", jump.CoyoteTime, 0, 0.3)
	inRange(errors, "Movement.Jump.BufferTime", jump.BufferTime, 0, 0.3)
	inRange(errors, "Movement.Jump.ReleaseCutMultiplier", jump.ReleaseCutMultiplier, 0, 1)
	if not (isNumber(jump.AirJumps) and jump.AirJumps >= 0 and jump.AirJumps % 1 == 0) then
		fail(errors, "Movement.Jump.AirJumps must be an integer >= 0")
	end
	inRange(errors, "Movement.WallJump.InputInfluence", movement.WallJump.InputInfluence, 0, 1)
	inRange(errors, "Movement.WallJump.MinWallNormalDot", movement.WallJump.MinWallNormalDot, 0, 1)
	positiveInteger(errors, "Movement.Dash.Charges", dash.Charges)
	positiveInteger(errors, "Movement.WallJump.MaxPerAirtime", movement.WallJump.MaxPerAirtime)

	if slide.EntrySpeed <= ground.MaxSpeed then
		fail(errors, "Movement.Slide.EntrySpeed must exceed Ground.MaxSpeed (sliding must be faster than running)")
	end
	if slide.EntrySpeed > slide.MaxSpeed then
		fail(errors, "Movement.Slide.EntrySpeed must not exceed Slide.MaxSpeed")
	end
	if slide.MinSustainSpeed >= slide.EntrySpeed then
		fail(errors, "Movement.Slide.MinSustainSpeed must be below Slide.EntrySpeed")
	end
	if dash.ExitSpeed > dash.Speed then
		fail(errors, "Movement.Dash.ExitSpeed must not exceed Dash.Speed")
	end
	if camera.FieldOfView + camera.SpeedFovBonus > MAX_CAMERA_FOV then
		fail(errors, `Movement.Camera.FieldOfView + SpeedFovBonus must not exceed {MAX_CAMERA_FOV}`)
	end
	if camera.SpeedFovMinSpeed >= camera.SpeedFovMaxSpeed then
		fail(errors, "Movement.Camera.SpeedFovMinSpeed must be below SpeedFovMaxSpeed")
	end
	if validation.MaxHorizontalSpeed <= math.max(dash.Speed, slide.MaxSlopeSpeed) then
		fail(errors, "Movement.Validation.MaxHorizontalSpeed must exceed the fastest legitimate movement speed")
	end
	if validation.MaxVerticalSpeed <= air.MaxFallSpeed then
		fail(errors, "Movement.Validation.MaxVerticalSpeed must exceed Air.MaxFallSpeed")
	end
end

-- Combat --------------------------------------------------------------------

function ConfigValidator.validateCombat(combat: any, errors: Errors)
	local health, blood, parry, validation = combat.Health, combat.Blood, combat.Parry, combat.Validation

	positive(errors, "Combat.Health.Max", health.Max)
	if not (isNumber(health.Start) and health.Start > 0 and health.Start <= health.Max) then
		fail(errors, "Combat.Health.Start must be within (0, Health.Max]")
	end
	nonNegative(errors, "Combat.Health.PostHitInvulnerability", health.PostHitInvulnerability)
	nonNegative(errors, "Combat.Health.RestartDelay", health.RestartDelay)

	positive(errors, "Combat.Blood.CloseRange", blood.CloseRange)
	if not (isNumber(blood.MidRange) and blood.MidRange > blood.CloseRange) then
		fail(errors, "Combat.Blood.MidRange must exceed Blood.CloseRange")
	end
	inRange(errors, "Combat.Blood.CloseHealFraction", blood.CloseHealFraction, 0, 1)
	inRange(errors, "Combat.Blood.MidHealFraction", blood.MidHealFraction, 0, 1)
	inRange(errors, "Combat.Blood.FarHealFraction", blood.FarHealFraction, 0, 1)
	if blood.CloseHealFraction < blood.MidHealFraction or blood.MidHealFraction < blood.FarHealFraction then
		fail(errors, "Combat.Blood heal fractions must not increase with distance (aggression must pay more)")
	end
	nonNegative(errors, "Combat.Blood.CloseKillBonusHeal", blood.CloseKillBonusHeal)
	positive(errors, "Combat.Blood.MaxHealPerSecond", blood.MaxHealPerSecond)

	inRange(errors, "Combat.Parry.Window", parry.Window, 0.05, 0.4)
	inRange(errors, "Combat.Parry.MaxLatencyCompensation", parry.MaxLatencyCompensation, 0, 0.25)
	inRange(errors, "Combat.Parry.ConeDegrees", parry.ConeDegrees, 1, 180)
	nonNegative(errors, "Combat.Parry.WhiffCooldown", parry.WhiffCooldown)
	positive(errors, "Combat.Parry.MeleeRange", parry.MeleeRange)
	positive(errors, "Combat.Parry.ProjectileRadius", parry.ProjectileRadius)
	nonNegative(errors, "Combat.Parry.HealOnParry", parry.HealOnParry)
	positive(errors, "Combat.Parry.RedirectDamageMultiplier", parry.RedirectDamageMultiplier)
	positive(errors, "Combat.Parry.RedirectSpeedMultiplier", parry.RedirectSpeedMultiplier)
	inRange(errors, "Combat.Parry.Hitstop", parry.Hitstop, 0, 0.2)

	positive(errors, "Combat.Validation.MaxShotOriginDeviation", validation.MaxShotOriginDeviation)
	inRange(errors, "Combat.Validation.FireIntervalTolerance", validation.FireIntervalTolerance, 0.5, 1)
	positive(errors, "Combat.Validation.CombatRequestsPerSecond", validation.CombatRequestsPerSecond)
	positiveInteger(errors, "Combat.Validation.CombatRequestBurst", validation.CombatRequestBurst)
end

-- Weapons -------------------------------------------------------------------

function ConfigValidator.validateWeapons(weapons: { [string]: Types.WeaponConfig }, audio: any, errors: Errors)
	local slots: { [number]: string } = {}
	local count = 0

	for key, weapon in weapons do
		count += 1
		local path = `Weapon.{key}`
		if weapon.Id ~= key then
			fail(errors, `{path}.Id must equal its table key (got {tostring(weapon.Id)})`)
		end

		positiveInteger(errors, `{path}.Slot`, weapon.Slot)
		if slots[weapon.Slot] then
			fail(errors, `{path}.Slot {weapon.Slot} is already used by {slots[weapon.Slot]}`)
		end
		slots[weapon.Slot] = key

		positive(errors, `{path}.Damage`, weapon.Damage)
		positive(errors, `{path}.WeakpointMultiplier`, weapon.WeakpointMultiplier)
		positive(errors, `{path}.FireInterval`, weapon.FireInterval)
		positive(errors, `{path}.EquipTime`, weapon.EquipTime)
		positiveInteger(errors, `{path}.Pellets`, weapon.Pellets)
		inRange(errors, `{path}.SpreadDegrees`, weapon.SpreadDegrees, 0, 45)

		if weapon.FireMode == "Projectile" then
			local projectile = weapon.Projectile
			if projectile == nil then
				fail(errors, `{path} uses FireMode Projectile but has no Projectile config`)
			else
				positive(errors, `{path}.Projectile.Speed`, projectile.Speed)
				nonNegative(errors, `{path}.Projectile.Gravity`, projectile.Gravity)
				positive(errors, `{path}.Projectile.Radius`, projectile.Radius)
				positive(errors, `{path}.Projectile.Lifetime`, projectile.Lifetime)
				nonNegative(errors, `{path}.Projectile.SplashDamage`, projectile.SplashDamage)
				nonNegative(errors, `{path}.Projectile.SplashRadius`, projectile.SplashRadius)
				inRange(errors, `{path}.Projectile.SplashMinMultiplier`, projectile.SplashMinMultiplier, 0, 1)
				inRange(errors, `{path}.Projectile.SelfDamageMultiplier`, projectile.SelfDamageMultiplier, 0, 1)
				nonNegative(errors, `{path}.Projectile.SelfKnockback`, projectile.SelfKnockback)
				positive(errors, `{path}.Projectile.AirborneRadiusMultiplier`, projectile.AirborneRadiusMultiplier)
			end
		elseif weapon.FireMode == "Hitscan" or weapon.FireMode == "Pellets" then
			positive(errors, `{path}.Range`, weapon.Range)
		else
			fail(errors, `{path}.FireMode '{tostring(weapon.FireMode)}' is not supported`)
		end

		local falloff = weapon.Falloff
		if falloff then
			if not (falloff.StartDistance >= 0 and falloff.EndDistance > falloff.StartDistance) then
				fail(errors, `{path}.Falloff requires 0 <= StartDistance < EndDistance`)
			end
			inRange(errors, `{path}.Falloff.MinMultiplier`, falloff.MinMultiplier, 0, 1)
		end

		local recoil = weapon.Recoil
		nonNegative(errors, `{path}.Recoil.CameraPitch`, recoil.CameraPitch)
		nonNegative(errors, `{path}.Recoil.CameraYawRandom`, recoil.CameraYawRandom)
		positive(errors, `{path}.Recoil.RecoverySpeed`, recoil.RecoverySpeed)
		nonNegative(errors, `{path}.Recoil.SelfKnockback`, recoil.SelfKnockback)
		inRange(errors, `{path}.Recoil.GroundedKnockbackMultiplier`, recoil.GroundedKnockbackMultiplier, 0, 1)

		local ammo = weapon.Ammo
		positiveInteger(errors, `{path}.Ammo.Magazine`, ammo.Magazine)
		nonNegative(errors, `{path}.Ammo.Reserve`, ammo.Reserve)
		positive(errors, `{path}.Ammo.ReloadTime`, ammo.ReloadTime)
		if ammo.ReloadMode ~= "Magazine" and ammo.ReloadMode ~= "PerRound" then
			fail(errors, `{path}.Ammo.ReloadMode must be Magazine or PerRound`)
		end

		local alt = weapon.AltFire
		nonNegative(errors, `{path}.AltFire.Cooldown`, alt.Cooldown)
		nonNegative(errors, `{path}.AltFire.AmmoCost`, alt.AmmoCost)
		if alt.AmmoCost > ammo.Magazine then
			fail(errors, `{path}.AltFire.AmmoCost exceeds the magazine size`)
		end

		for field, soundKey in weapon.Audio do
			if audio.Sfx[soundKey] == nil then
				fail(errors, `{path}.Audio.{field} references unknown sound '{soundKey}'`)
			end
		end
	end

	for slot = 1, count do
		if slots[slot] == nil then
			fail(errors, `Weapon slots must be contiguous from 1; slot {slot} is empty`)
		end
	end
end

-- Enemies -------------------------------------------------------------------

function ConfigValidator.validateEnemies(
	enemies: { [string]: Types.EnemyConfig },
	combat: any,
	audio: any,
	errors: Errors
)
	local attackIds: { [string]: string } = {}

	for key, enemy in enemies do
		local path = `Enemy.{key}`
		if enemy.Archetype ~= key then
			fail(errors, `{path}.Archetype must equal its table key`)
		end
		positive(errors, `{path}.MaxHealth`, enemy.MaxHealth)
		nonNegative(errors, `{path}.MoveSpeed`, enemy.MoveSpeed)
		positive(errors, `{path}.TurnSpeed`, enemy.TurnSpeed)
		positive(errors, `{path}.DetectionRange`, enemy.DetectionRange)
		if enemy.LoseTargetRange < enemy.DetectionRange then
			fail(errors, `{path}.LoseTargetRange must be >= DetectionRange`)
		end
		positive(errors, `{path}.ArmorMultiplier`, enemy.ArmorMultiplier)
		positive(errors, `{path}.WeakpointMultiplier`, enemy.WeakpointMultiplier)
		nonNegative(errors, `{path}.StaggerDamage`, enemy.StaggerDamage)
		if enemy.StaggerDamage > 0 then
			positive(errors, `{path}.StaggerWindow`, enemy.StaggerWindow)
		end
		nonNegative(errors, `{path}.BloodMultiplier`, enemy.BloodMultiplier)
		nonNegative(errors, `{path}.StyleValue`, enemy.StyleValue)
		nonNegative(errors, `{path}.ScoreValue`, enemy.ScoreValue)
		nonNegative(errors, `{path}.SpawnCost`, enemy.SpawnCost)
		if audio.Voice.Profiles[enemy.VoiceProfile] == nil then
			fail(errors, `{path}.VoiceProfile '{enemy.VoiceProfile}' does not exist in AudioConfig.Voice.Profiles`)
		end
		if #enemy.Attacks == 0 then
			fail(errors, `{path} must define at least one attack`)
		end

		local ownAttacks: { [string]: boolean } = {}
		for index, attack in enemy.Attacks do
			local attackPath = `{path}.Attacks[{index}]({attack.Id})`
			if attackIds[attack.Id] then
				fail(errors, `{attackPath} duplicates an attack id already used by {attackIds[attack.Id]}`)
			end
			attackIds[attack.Id] = key
			ownAttacks[attack.Id] = true

			nonNegative(errors, `{attackPath}.Damage`, attack.Damage)
			positive(errors, `{attackPath}.Windup`, attack.Windup)
			nonNegative(errors, `{attackPath}.ActiveTime`, attack.ActiveTime)
			nonNegative(errors, `{attackPath}.Recovery`, attack.Recovery)
			positive(errors, `{attackPath}.Range`, attack.Range)
			nonNegative(errors, `{attackPath}.Cooldown`, attack.Cooldown)
			if attack.Parryable and attack.Windup < combat.Parry.Window then
				fail(errors, `{attackPath} is parryable but its Windup is shorter than the parry window`)
			end
			if attack.InterruptsOnParry and not attack.Parryable then
				fail(errors, `{attackPath} interrupts on parry but is not parryable`)
			end
			if attack.Kind == "Projectile" and not (attack.ProjectileSpeed and attack.ProjectileSpeed > 0) then
				fail(errors, `{attackPath} is a projectile attack without a positive ProjectileSpeed`)
			end
			if audio.Sfx[attack.TelegraphSound] == nil then
				fail(errors, `{attackPath}.TelegraphSound references unknown sound '{attack.TelegraphSound}'`)
			end
		end

		local phases = enemy.Phases
		if phases then
			local previous = math.huge
			for index, phase in phases do
				local phasePath = `{path}.Phases[{index}]`
				if index == 1 and phase.HealthFraction ~= 1 then
					fail(errors, `{phasePath}.HealthFraction must be 1 for the first phase`)
				end
				if not (phase.HealthFraction > 0 and phase.HealthFraction <= 1 and phase.HealthFraction < previous) then
					fail(errors, `{phasePath}.HealthFraction must be in (0, 1] and strictly decreasing`)
				end
				previous = phase.HealthFraction
				positive(errors, `{phasePath}.MoveSpeedMultiplier`, phase.MoveSpeedMultiplier)
				nonNegative(errors, `{phasePath}.VulnerabilityWindow`, phase.VulnerabilityWindow)
				if #phase.AttackIds == 0 then
					fail(errors, `{phasePath} must list at least one attack`)
				end
				for _, attackId in phase.AttackIds do
					if not ownAttacks[attackId] then
						fail(errors, `{phasePath} references attack '{attackId}' that {key} does not define`)
					end
				end
			end
		end
	end
end

-- Style ---------------------------------------------------------------------

function ConfigValidator.validateStyle(style: any, errors: Errors)
	positive(errors, "Style.MaxMeter", style.MaxMeter)
	nonNegative(errors, "Style.DamagePenaltyPerHealth", style.DamagePenaltyPerHealth)
	positive(errors, "Style.Repetition.Window", style.Repetition.Window)
	nonNegative(errors, "Style.RankDropGrace", style.RankDropGrace)

	local multipliers = style.Repetition.Multipliers
	if #multipliers == 0 then
		fail(errors, "Style.Repetition.Multipliers must not be empty")
	end
	local previousMultiplier = 1
	for index, multiplier in multipliers do
		if not (isNumber(multiplier) and multiplier > 0 and multiplier <= previousMultiplier) then
			fail(errors, `Style.Repetition.Multipliers[{index}] must be in (0, 1] and non-increasing`)
		end
		previousMultiplier = multiplier
	end

	local ranks = style.Ranks
	if #ranks ~= #RANK_ORDER then
		fail(errors, `Style.Ranks must define exactly {#RANK_ORDER} ranks`)
	end
	local previousThreshold = -1
	for index, rank in ranks do
		if rank.Id ~= RANK_ORDER[index] then
			fail(errors, `Style.Ranks[{index}] must be '{RANK_ORDER[index]}' (got '{tostring(rank.Id)}')`)
		end
		if not (isNumber(rank.Threshold) and rank.Threshold > previousThreshold) then
			fail(errors, `Style.Ranks[{index}].Threshold must be strictly ascending`)
		end
		previousThreshold = rank.Threshold
		positive(errors, `Style.Ranks[{index}].DecayPerSecond`, rank.DecayPerSecond)
		positive(errors, `Style.Ranks[{index}].ScoreMultiplier`, rank.ScoreMultiplier)
		if typeof(rank.Color) ~= "Color3" then
			fail(errors, `Style.Ranks[{index}].Color must be a Color3`)
		end
	end
	if ranks[1] and ranks[1].Threshold ~= 0 then
		fail(errors, "Style.Ranks[1].Threshold must be 0")
	end
	if previousThreshold >= style.MaxMeter then
		fail(errors, "Style.MaxMeter must exceed the highest rank threshold")
	end

	for name, event in style.Events do
		positive(errors, `Style.Events.{name}.Points`, event.Points)
		if type(event.Label) ~= "string" or event.Label == "" then
			fail(errors, `Style.Events.{name}.Label must be a non-empty string`)
		end
	end
end

-- Audio ---------------------------------------------------------------------

function ConfigValidator.validateAudio(audio: any, style: any, errors: Errors)
	for _, groupName in SOUND_GROUPS do
		inRange(errors, `Audio.SoundGroups.{groupName}`, audio.SoundGroups[groupName], 0, 1)
	end

	local validGroups: { [string]: boolean } = {}
	for _, groupName in SOUND_GROUPS do
		validGroups[groupName] = true
	end

	for key, sound in audio.Sfx do
		local path = `Audio.Sfx.{key}`
		if not isAssetId(sound.AssetId) then
			fail(errors, `{path}.AssetId must be "" or "rbxassetid://<number>"`)
		end
		inRange(errors, `{path}.Volume`, sound.Volume, 0, MAX_SOUND_VOLUME)
		inRange(errors, `{path}.PitchVariance`, sound.PitchVariance, 0, 0.5)
		if not validGroups[sound.Group] or sound.Group == "Master" then
			fail(errors, `{path}.Group must be Music, SFX, Voice or UI`)
		end
	end

	local music = audio.Music
	positive(errors, "Audio.Music.CrossfadeTime", music.CrossfadeTime)
	positive(errors, "Audio.Music.ResyncThreshold", music.ResyncThreshold)
	for name, layer in music.Layers do
		if not isAssetId(layer.AssetId) then
			fail(errors, `Audio.Music.Layers.{name}.AssetId must be "" or "rbxassetid://<number>"`)
		end
		inRange(errors, `Audio.Music.Layers.{name}.BaseVolume`, layer.BaseVolume, 0, MAX_SOUND_VOLUME)
	end
	for state = 0, 4 do
		local stateConfig = music.States[state]
		if stateConfig == nil then
			fail(errors, `Audio.Music.States[{state}] is missing (states 0-4 are required)`)
		else
			for layerName, volume in stateConfig.Layers do
				if music.Layers[layerName] == nil then
					fail(errors, `Audio.Music.States[{state}] references unknown layer '{layerName}'`)
				end
				inRange(errors, `Audio.Music.States[{state}].Layers.{layerName}`, volume, 0, 1)
			end
		end
	end
	for boss, tracks in music.BossTracks do
		if #tracks == 0 then
			fail(errors, `Audio.Music.BossTracks.{boss} must contain at least one track`)
		end
		for index, track in tracks do
			if not isAssetId(track.AssetId) then
				fail(errors, `Audio.Music.BossTracks.{boss}[{index}].AssetId is malformed`)
			end
		end
	end

	local rankExists = false
	for _, rank in style.Ranks do
		if rank.Id == music.Intensity.HighStyleRank then
			rankExists = true
		end
	end
	if not rankExists then
		fail(errors, `Audio.Music.Intensity.HighStyleRank '{music.Intensity.HighStyleRank}' is not a style rank`)
	end
	positive(errors, "Audio.Music.Intensity.DetectionHoldTime", music.Intensity.DetectionHoldTime)
	positive(errors, "Audio.Music.Intensity.CombatHoldTime", music.Intensity.CombatHoldTime)
	nonNegative(errors, "Audio.Music.Intensity.DownshiftDelay", music.Intensity.DownshiftDelay)

	local voice = audio.Voice
	positiveInteger(errors, "Audio.Voice.MaxConcurrent", voice.MaxConcurrent)
	nonNegative(errors, "Audio.Voice.GlobalMinGap", voice.GlobalMinGap)
	positive(errors, "Audio.Voice.RollOffMinDistance", voice.RollOffMinDistance)
	if voice.RollOffMaxDistance <= voice.RollOffMinDistance then
		fail(errors, "Audio.Voice.RollOffMaxDistance must exceed RollOffMinDistance")
	end
	for name, profile in voice.Profiles do
		positive(errors, `Audio.Voice.Profiles.{name}.Priority`, profile.Priority)
		nonNegative(errors, `Audio.Voice.Profiles.{name}.Cooldown`, profile.Cooldown)
		for event, lines in profile.Lines do
			if #lines == 0 then
				fail(errors, `Audio.Voice.Profiles.{name}.Lines.{event} must contain at least one line`)
			end
			for index, voiceLine in lines do
				if not isAssetId(voiceLine.AssetId) then
					fail(errors, `Audio.Voice.Profiles.{name}.Lines.{event}[{index}].AssetId is malformed`)
				end
			end
		end
	end
end

-- Input ---------------------------------------------------------------------

function ConfigValidator.validateInput(input: any, errors: Errors)
	local keyOwners: { [EnumItem]: string } = {}
	for action, binding in input.Actions do
		if #binding.Keys == 0 and #binding.Inputs == 0 then
			fail(errors, `Input.Actions.{action} has no bindings`)
		end
		for _, key in binding.Keys do
			if typeof(key) ~= "EnumItem" or key.EnumType ~= Enum.KeyCode then
				fail(errors, `Input.Actions.{action}.Keys contains a non-KeyCode value`)
			elseif keyOwners[key] then
				fail(errors, `Input.Actions.{action} reuses {key.Name}, already bound to {keyOwners[key]}`)
			else
				keyOwners[key] = action
			end
		end
		for _, inputType in binding.Inputs do
			if typeof(inputType) ~= "EnumItem" or inputType.EnumType ~= Enum.UserInputType then
				fail(errors, `Input.Actions.{action}.Inputs contains a non-UserInputType value`)
			end
		end
	end
	for direction, keys in input.MoveKeys do
		if #keys == 0 then
			fail(errors, `Input.MoveKeys.{direction} has no keys`)
		end
		for _, key in keys do
			if typeof(key) ~= "EnumItem" or key.EnumType ~= Enum.KeyCode then
				fail(errors, `Input.MoveKeys.{direction} contains a non-KeyCode value`)
			elseif keyOwners[key] then
				fail(errors, `Input.MoveKeys.{direction} reuses {key.Name}, already bound to {keyOwners[key]}`)
			else
				keyOwners[key] = `MoveKeys.{direction}`
			end
		end
	end
	positive(errors, "Input.Look.MouseSensitivity", input.Look.MouseSensitivity)
	positive(errors, "Input.Look.GamepadSpeed", input.Look.GamepadSpeed)
	inRange(errors, "Input.Look.GamepadDeadzone", input.Look.GamepadDeadzone, 0, 0.5)
	inRange(errors, "Input.Look.GamepadExponent", input.Look.GamepadExponent, 1, 4)
end

-- Entry points --------------------------------------------------------------

function ConfigValidator.validateAll(): { string }
	local movement = require(Config.MovementConfig)
	local combat = require(Config.CombatConfig)
	local weapons = require(Config.WeaponConfig)
	local enemies = require(Config.EnemyConfig)
	local style = require(Config.StyleConfig)
	local audio = require(Config.AudioConfig)
	local input = require(Config.InputConfig)

	local errors: Errors = {}
	ConfigValidator.validateMovement(movement, errors)
	ConfigValidator.validateCombat(combat, errors)
	ConfigValidator.validateWeapons(weapons :: any, audio, errors)
	ConfigValidator.validateEnemies(enemies :: any, combat, audio, errors)
	ConfigValidator.validateStyle(style, errors)
	ConfigValidator.validateAudio(audio, style, errors)
	ConfigValidator.validateInput(input, errors)
	return errors
end

-- Lists every audio entry that still uses a placeholder (empty) asset id.
function ConfigValidator.listMissingAssets(audio: any): { string }
	local missing: { string } = {}
	for key, sound in audio.Sfx do
		if sound.AssetId == "" then
			table.insert(missing, `Sfx.{key}`)
		end
	end
	for name, layer in audio.Music.Layers do
		if layer.AssetId == "" then
			table.insert(missing, `Music.Layers.{name}`)
		end
	end
	for boss, tracks in audio.Music.BossTracks do
		for index, track in tracks do
			if track.AssetId == "" then
				table.insert(missing, `Music.BossTracks.{boss}[{index}]`)
			end
		end
	end
	for name, profile in audio.Voice.Profiles do
		for event, lines in profile.Lines do
			for index, voiceLine in lines do
				if voiceLine.AssetId == "" then
					table.insert(missing, `Voice.{name}.{event}[{index}]`)
				end
			end
		end
	end
	table.sort(missing)
	return missing
end

return ConfigValidator
