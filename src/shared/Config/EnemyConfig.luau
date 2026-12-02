--!strict
--[[
	EnemyConfig
	Stats and attack definitions for every enemy archetype.

	Readability rule: every attack has a Windup (telegraph) that is longer than the
	player's reaction budget. Parryable attacks must have Windup >= CombatConfig.Parry.Window
	(validated at startup). TelegraphSound keys reference AudioConfig.Sfx.
]]

local Types = require(script.Parent.Parent.Types.Types)
local Freeze = require(script.Parent.Parent.Util.Freeze)

local Scrapper: Types.EnemyConfig = {
	Archetype = "Scrapper",
	DisplayName = "SCRAPPER",
	MaxHealth = 120,
	MoveSpeed = 24,
	TurnSpeed = 540,
	DetectionRange = 120,
	LoseTargetRange = 200,
	ArmorMultiplier = 1,
	WeakpointMultiplier = 1.5, -- exposed cranial pump
	StaggerDamage = 60,
	StaggerWindow = 0.6,
	BloodMultiplier = 1.2, -- primary healing source
	StyleValue = 100,
	ScoreValue = 100,
	SpawnCost = 1,
	VoiceProfile = "Scrapper",
	Attacks = {
		{
			Id = "ScrapperClaw",
			Kind = "Melee",
			Damage = 18,
			Windup = 0.45,
			ActiveTime = 0.12,
			Recovery = 0.5,
			Range = 6,
			Cooldown = 1.2,
			Parryable = true,
			InterruptsOnParry = true,
			TelegraphSound = "ScrapperWindup",
		},
		{
			Id = "ScrapperLunge",
			Kind = "Charge",
			Damage = 22,
			Windup = 0.6,
			ActiveTime = 0.35,
			Recovery = 0.8,
			Range = 22,
			Cooldown = 4,
			Parryable = true,
			InterruptsOnParry = true,
			TelegraphSound = "ScrapperWindup",
		},
	},
	Phases = nil,
}

local Sentry: Types.EnemyConfig = {
	Archetype = "Sentry",
	DisplayName = "SENTRY",
	MaxHealth = 90,
	MoveSpeed = 14,
	TurnSpeed = 220,
	DetectionRange = 160,
	LoseTargetRange = 240,
	ArmorMultiplier = 1,
	WeakpointMultiplier = 2, -- lens
	StaggerDamage = 45,
	StaggerWindow = 0.5,
	BloodMultiplier = 0.8,
	StyleValue = 120,
	ScoreValue = 150,
	SpawnCost = 2,
	VoiceProfile = "Sentry",
	Attacks = {
		{
			Id = "SentryBolt",
			Kind = "Projectile",
			Damage = 15,
			Windup = 0.6,
			ActiveTime = 0,
			Recovery = 0.4,
			Range = 140,
			Cooldown = 2.2,
			Parryable = true, -- parry sends the bolt back
			InterruptsOnParry = false,
			TelegraphSound = "SentryCharge",
			ProjectileSpeed = 70,
			Radius = 0.8,
		},
	},
	Phases = nil,
}

local Juggernaut: Types.EnemyConfig = {
	Archetype = "Juggernaut",
	DisplayName = "JUGGERNAUT",
	MaxHealth = 600,
	MoveSpeed = 11,
	TurnSpeed = 120,
	DetectionRange = 110,
	LoseTargetRange = 180,
	ArmorMultiplier = 0.4, -- plated front
	WeakpointMultiplier = 2.5, -- rear exhaust vent
	StaggerDamage = 0, -- cannot be staggered by damage, only by parrying the Swipe
	StaggerWindow = 0,
	BloodMultiplier = 1,
	StyleValue = 300,
	ScoreValue = 500,
	SpawnCost = 5,
	VoiceProfile = "Juggernaut",
	Attacks = {
		{
			Id = "JuggernautSwipe",
			Kind = "Melee",
			Damage = 30,
			Windup = 0.7,
			ActiveTime = 0.18,
			Recovery = 0.9,
			Range = 9,
			Cooldown = 2.5,
			Parryable = true,
			InterruptsOnParry = true, -- parry opens the vent for a free weakpoint window
			TelegraphSound = "JuggernautSwipeWarn",
		},
		{
			Id = "JuggernautSlam",
			Kind = "Area",
			Damage = 40,
			Windup = 1.1,
			ActiveTime = 0.1,
			Recovery = 1.4,
			Range = 12,
			Cooldown = 6,
			Parryable = false, -- must be dodged: jump or dash out
			InterruptsOnParry = false,
			TelegraphSound = "JuggernautSlamWarn",
			Radius = 12,
		},
	},
	Phases = nil,
}

local RedWarden: Types.EnemyConfig = {
	Archetype = "RedWarden",
	DisplayName = "THE RED WARDEN",
	MaxHealth = 3000,
	MoveSpeed = 16,
	TurnSpeed = 200,
	DetectionRange = 400,
	LoseTargetRange = 1000,
	ArmorMultiplier = 0.6,
	WeakpointMultiplier = 2, -- furnace core, exposed during vulnerability windows
	StaggerDamage = 0,
	StaggerWindow = 0,
	BloodMultiplier = 0.9,
	StyleValue = 1500,
	ScoreValue = 10000,
	SpawnCost = 0, -- never spawned by waves
	VoiceProfile = "RedWarden",
	Attacks = {
		{
			Id = "WardenCensureVolley",
			Kind = "Projectile",
			Damage = 14,
			Windup = 0.8,
			ActiveTime = 0,
			Recovery = 0.6,
			Range = 220,
			Cooldown = 3,
			Parryable = true,
			InterruptsOnParry = false,
			TelegraphSound = "WardenWarn",
			ProjectileSpeed = 80,
			Radius = 1,
		},
		{
			Id = "WardenChainLash",
			Kind = "Melee",
			Damage = 28,
			Windup = 0.65,
			ActiveTime = 0.15,
			Recovery = 1,
			Range = 16,
			Cooldown = 4,
			Parryable = true,
			InterruptsOnParry = true,
			TelegraphSound = "WardenWarn",
		},
		{
			Id = "WardenCrucibleSlam",
			Kind = "Area",
			Damage = 35,
			Windup = 1.2,
			ActiveTime = 0.1,
			Recovery = 1.5,
			Range = 30,
			Cooldown = 8,
			Parryable = false,
			InterruptsOnParry = false,
			TelegraphSound = "WardenSlamWarn",
			Radius = 30,
		},
		{
			Id = "WardenFurnaceSweep",
			Kind = "Area",
			Damage = 25,
			Windup = 1.4,
			ActiveTime = 1.6,
			Recovery = 2,
			Range = 120,
			Cooldown = 12,
			Parryable = false, -- sweeping beam: jump or slide under it
			InterruptsOnParry = false,
			TelegraphSound = "WardenBeamCharge",
			Radius = 3,
		},
	},
	Phases = {
		{
			Name = "INSPECTION",
			HealthFraction = 1,
			AttackIds = { "WardenCensureVolley", "WardenChainLash" },
			MoveSpeedMultiplier = 1,
			VulnerabilityWindow = 0,
		},
		{
			Name = "CORRECTION",
			HealthFraction = 0.66,
			AttackIds = { "WardenCensureVolley", "WardenChainLash", "WardenCrucibleSlam" },
			MoveSpeedMultiplier = 1.15,
			VulnerabilityWindow = 4,
		},
		{
			Name = "TERMINATION",
			HealthFraction = 0.33,
			AttackIds = { "WardenCensureVolley", "WardenChainLash", "WardenCrucibleSlam", "WardenFurnaceSweep" },
			MoveSpeedMultiplier = 1.3,
			VulnerabilityWindow = 5,
		},
	},
}

local EnemyConfig: { [Types.EnemyArchetype]: Types.EnemyConfig } = {
	Scrapper = Scrapper,
	Sentry = Sentry,
	Juggernaut = Juggernaut,
	RedWarden = RedWarden,
}

return Freeze.deep(EnemyConfig)
