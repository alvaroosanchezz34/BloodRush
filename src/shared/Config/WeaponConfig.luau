--!strict
--[[
	WeaponConfig
	Data for the three original weapons. Weapon behaviour code (Milestone 3) reads only
	these values; adding or rebalancing a weapon must not require touching logic.

	Audio fields are keys into AudioConfig.Sfx (validated at startup).
]]

local Types = require(script.Parent.Parent.Types.Types)
local Freeze = require(script.Parent.Parent.Util.Freeze)

local Rift6: Types.WeaponConfig = {
	Id = "Rift6",
	DisplayName = "RIFT-6",
	Description = "Six-chamber precision revolver. Hitscan. Rewards clean aim.",
	Slot = 1,
	FireMode = "Hitscan",
	Damage = 30,
	WeakpointMultiplier = 1.75,
	FireInterval = 0.3,
	Range = 600,
	SpreadDegrees = 0,
	Pellets = 1,
	Falloff = nil,
	Projectile = nil,
	Recoil = {
		CameraPitch = 1.6,
		CameraYawRandom = 0.4,
		RecoverySpeed = 18,
		SelfKnockback = 0,
		GroundedKnockbackMultiplier = 0,
	},
	Ammo = {
		Magazine = 6,
		Reserve = math.huge,
		ReloadTime = 1.05,
		ReloadMode = "Magazine",
	},
	AltFire = {
		-- Hold to charge, release to fire a piercing round. Hitting a live GRAVEMAKER
		-- shell detonates it with the Airborne radius bonus.
		Name = "Fault Line",
		Description = "Charged piercing round. Detonates your own shells mid-air.",
		Cooldown = 1.2,
		AmmoCost = 2,
		Params = {
			ChargeTime = 0.55,
			Damage = 85,
			MaxPierce = 3,
			PierceDamageFalloff = 0.8, -- multiplier per enemy pierced
		},
	},
	EquipTime = 0.18,
	Audio = {
		Fire = "Rift6Fire",
		AltFire = "Rift6AltFire",
		Reload = "Rift6Reload",
		Empty = "WeaponEmpty",
		Equip = "Rift6Equip",
	},
}

local Breach12: Types.WeaponConfig = {
	Id = "Breach12",
	DisplayName = "BREACH-12",
	Description = "Kinetic four-shell shotgun. Devastating up close; the kick moves you.",
	Slot = 2,
	FireMode = "Pellets",
	Damage = 9, -- per pellet
	WeakpointMultiplier = 1.25,
	FireInterval = 0.8,
	Range = 90,
	SpreadDegrees = 7,
	Pellets = 10,
	Falloff = {
		StartDistance = 12,
		EndDistance = 40,
		MinMultiplier = 0.25,
	},
	Projectile = nil,
	Recoil = {
		CameraPitch = 5,
		CameraYawRandom = 1.2,
		RecoverySpeed = 22,
		SelfKnockback = 26, -- airborne shotgun recoil is a movement tool
		GroundedKnockbackMultiplier = 0.2,
	},
	Ammo = {
		Magazine = 4,
		Reserve = math.huge,
		ReloadTime = 0.42, -- per shell
		ReloadMode = "PerRound",
	},
	AltFire = {
		-- Spends two shells to release a point-blank kinetic wave that launches the
		-- player backward. Doubles as an emergency escape.
		Name = "Breach Wave",
		Description = "Two-shell point-blank shockwave. Launches you backward.",
		Cooldown = 4,
		AmmoCost = 2,
		Params = {
			Damage = 70,
			Range = 7,
			ConeDegrees = 50,
			SelfLaunchSpeed = 55,
			EnemyKnockback = 40,
		},
	},
	EquipTime = 0.25,
	Audio = {
		Fire = "Breach12Fire",
		AltFire = "Breach12AltFire",
		Reload = "Breach12Reload",
		Empty = "WeaponEmpty",
		Equip = "Breach12Equip",
	},
}

local Gravemaker: Types.WeaponConfig = {
	Id = "Gravemaker",
	DisplayName = "GRAVEMAKER",
	Description = "Single-shell explosive launcher. Limited ammunition. Rocket jumps allowed.",
	Slot = 3,
	FireMode = "Projectile",
	Damage = 55, -- direct impact, splash applied on top
	WeakpointMultiplier = 1,
	FireInterval = 0.9,
	Range = 0, -- projectile range is defined by Projectile.Lifetime * Speed
	SpreadDegrees = 0,
	Pellets = 1,
	Falloff = nil,
	Projectile = {
		Speed = 140,
		Gravity = 0,
		Radius = 0.6,
		Lifetime = 4,
		SplashDamage = 80,
		SplashRadius = 14,
		SplashMinMultiplier = 0.3,
		SelfDamageMultiplier = 0.35,
		SelfKnockback = 70,
		AirborneRadiusMultiplier = 1.3,
	},
	Recoil = {
		CameraPitch = 3,
		CameraYawRandom = 0.5,
		RecoverySpeed = 14,
		SelfKnockback = 6,
		GroundedKnockbackMultiplier = 0,
	},
	Ammo = {
		Magazine = 1,
		Reserve = 12, -- limited; refilled by pickups
		ReloadTime = 0.85,
		ReloadMode = "Magazine",
	},
	AltFire = {
		-- Detonates the newest shell in flight. Mid-air detonations gain the
		-- AirborneRadiusMultiplier bonus and award style.
		Name = "Dead Man's Switch",
		Description = "Detonate your newest shell in flight for a wider blast.",
		Cooldown = 0.2,
		AmmoCost = 0,
		Params = {
			MinFlightTime = 0.08, -- prevents point-blank detonation on the same frame
		},
	},
	EquipTime = 0.35,
	Audio = {
		Fire = "GravemakerFire",
		AltFire = "GravemakerDetonate",
		Reload = "GravemakerReload",
		Empty = "WeaponEmpty",
		Equip = "GravemakerEquip",
	},
}

local WeaponConfig: { [Types.WeaponId]: Types.WeaponConfig } = {
	Rift6 = Rift6,
	Breach12 = Breach12,
	Gravemaker = Gravemaker,
}

return Freeze.deep(WeaponConfig)
