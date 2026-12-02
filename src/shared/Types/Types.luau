--!strict
--[[
	Types
	Shared type definitions used by configuration modules, services and controllers.
	Keep this module free of runtime logic: it only exports types.
]]

export type LogLevel = "Debug" | "Info" | "Warn" | "Error"

-- Weapons -------------------------------------------------------------------

export type WeaponId = "Rift6" | "Breach12" | "Gravemaker"
export type FireMode = "Hitscan" | "Pellets" | "Projectile"
export type ReloadMode = "Magazine" | "PerRound"

export type DamageFalloff = {
	StartDistance: number, -- full damage up to this distance (studs)
	EndDistance: number, -- MinMultiplier applies from this distance on
	MinMultiplier: number, -- 0..1
}

export type RecoilConfig = {
	CameraPitch: number, -- degrees of upward camera kick per shot
	CameraYawRandom: number, -- +/- degrees of random horizontal kick
	RecoverySpeed: number, -- degrees per second the kick recovers
	SelfKnockback: number, -- studs/s velocity added opposite to aim direction
	GroundedKnockbackMultiplier: number, -- 0..1, knockback scale when grounded
}

export type AmmoConfig = {
	Magazine: number,
	Reserve: number, -- math.huge = infinite reserve
	ReloadTime: number, -- seconds for a full reload, or per round if ReloadMode == "PerRound"
	ReloadMode: ReloadMode,
}

export type ProjectileConfig = {
	Speed: number, -- studs/s
	Gravity: number, -- studs/s^2 (0 = straight line)
	Radius: number, -- collision radius in studs
	Lifetime: number, -- seconds
	SplashDamage: number,
	SplashRadius: number,
	SplashMinMultiplier: number, -- damage multiplier at the edge of the splash radius
	SelfDamageMultiplier: number, -- applied to splash damage the shooter takes
	SelfKnockback: number, -- studs/s impulse applied to the shooter inside the radius
	AirborneRadiusMultiplier: number, -- radius bonus when detonated mid-air (alt fire)
}

export type AltFireConfig = {
	Name: string,
	Description: string,
	Cooldown: number,
	AmmoCost: number,
	Params: { [string]: number },
}

export type WeaponAudio = {
	Fire: string,
	AltFire: string,
	Reload: string,
	Empty: string,
	Equip: string,
}

export type WeaponConfig = {
	Id: WeaponId,
	DisplayName: string,
	Description: string,
	Slot: number,
	FireMode: FireMode,
	Damage: number, -- per bullet / pellet / direct projectile hit
	WeakpointMultiplier: number,
	FireInterval: number, -- seconds between shots
	Range: number, -- studs (hitscan/pellets)
	SpreadDegrees: number, -- cone half-angle
	Pellets: number,
	Falloff: DamageFalloff?,
	Projectile: ProjectileConfig?,
	Recoil: RecoilConfig,
	Ammo: AmmoConfig,
	AltFire: AltFireConfig,
	EquipTime: number,
	Audio: WeaponAudio,
}

-- Enemies -------------------------------------------------------------------

export type EnemyArchetype = "Scrapper" | "Sentry" | "Juggernaut" | "RedWarden"
export type AttackKind = "Melee" | "Projectile" | "Area" | "Charge"

export type EnemyAttackConfig = {
	Id: string,
	Kind: AttackKind,
	Damage: number,
	Windup: number, -- telegraph duration before the attack becomes active (seconds)
	ActiveTime: number, -- seconds the hit is live
	Recovery: number, -- vulnerable time after the attack
	Range: number, -- studs
	Cooldown: number,
	Parryable: boolean,
	InterruptsOnParry: boolean,
	TelegraphSound: string, -- AudioConfig.Sfx key
	ProjectileSpeed: number?,
	Radius: number?,
}

export type BossPhaseConfig = {
	Name: string,
	HealthFraction: number, -- phase begins when health <= MaxHealth * HealthFraction
	AttackIds: { string },
	MoveSpeedMultiplier: number,
	VulnerabilityWindow: number, -- seconds of exposed core after a phase transition
}

export type EnemyConfig = {
	Archetype: EnemyArchetype,
	DisplayName: string,
	MaxHealth: number,
	MoveSpeed: number,
	TurnSpeed: number, -- degrees per second
	DetectionRange: number,
	LoseTargetRange: number,
	ArmorMultiplier: number, -- damage multiplier on non-weakpoint hits
	WeakpointMultiplier: number,
	StaggerDamage: number, -- damage within StaggerWindow that interrupts the enemy (0 = never)
	StaggerWindow: number,
	BloodMultiplier: number, -- scales Blood Engine healing from this enemy
	StyleValue: number,
	ScoreValue: number,
	SpawnCost: number, -- wave budget cost (Blood Pit)
	VoiceProfile: string, -- AudioConfig.Voice.Profiles key
	Attacks: { EnemyAttackConfig },
	Phases: { BossPhaseConfig }?,
}

-- Style ---------------------------------------------------------------------

export type StyleRankId = "D" | "C" | "B" | "A" | "S" | "SS" | "SSS"

export type StyleRank = {
	Id: StyleRankId,
	Name: string,
	Threshold: number, -- meter points needed to reach this rank
	DecayPerSecond: number,
	ScoreMultiplier: number,
	Color: Color3,
}

export type StyleEvent = {
	Label: string,
	Points: number,
}

-- Audio ---------------------------------------------------------------------

export type SoundGroupName = "Master" | "Music" | "SFX" | "Voice" | "UI"

export type SfxConfig = {
	AssetId: string, -- "" = missing asset (placeholder, see docs/ASSETS.md)
	Volume: number,
	PitchVariance: number, -- +/- fraction applied randomly to PlaybackSpeed
	Group: SoundGroupName,
	Spatial: boolean,
}

export type MusicLayerConfig = {
	AssetId: string,
	BaseVolume: number,
}

export type MusicStateConfig = {
	Name: string,
	Layers: { [string]: number }, -- layer name -> target volume multiplier (0..1)
}

export type VoiceLine = {
	AssetId: string,
	Subtitle: string,
}

export type VoiceProfile = {
	Priority: number, -- higher interrupts lower
	Cooldown: number, -- seconds between lines from the same speaker
	Lines: { [string]: { VoiceLine } }, -- event name -> variations
}

return {}
