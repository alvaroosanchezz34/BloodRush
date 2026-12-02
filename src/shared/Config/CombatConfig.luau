--!strict
--[[
	CombatConfig
	Health, Blood Engine (healing from enemy blood), parry and server validation tolerances.
	All values are server-authoritative; the client only reads them for prediction and UI.
]]

local Freeze = require(script.Parent.Parent.Util.Freeze)

local CombatConfig = {
	Health = {
		Max = 100,
		Start = 100,
		-- Short immunity after taking a hit, prevents multi-hit shredding from overlapping attacks.
		PostHitInvulnerability = 0.2,
		RestartDelay = 1.0, -- seconds between death and restart
	},

	-- Blood Engine: damage dealt close to an enemy heals the player.
	Blood = {
		CloseRange = 8, -- studs from player to the damaged enemy
		MidRange = 18,
		CloseHealFraction = 0.4, -- fraction of damage dealt converted to health
		MidHealFraction = 0.12,
		FarHealFraction = 0, -- ranged combat does not heal
		CloseKillBonusHeal = 8, -- flat heal for a kill within CloseRange
		MaxHealPerSecond = 80, -- hard cap, protects against burst abuse
	},

	Parry = {
		Window = 0.15, -- seconds the parry is active after input (brief target: 120-180ms)
		WhiffCooldown = 0.4, -- lockout after a parry that hit nothing (anti-spam)
		MeleeRange = 7, -- reach for parrying melee attacks
		ConeDegrees = 70, -- half-angle in front of the camera
		ProjectileRadius = 5, -- projectile capture radius around the camera
		-- Extra server-side tolerance for network latency, capped to keep parries honest.
		MaxLatencyCompensation = 0.12,
		HealOnParry = 25,
		RedirectDamageMultiplier = 2.5, -- parried projectile damage when sent back
		RedirectSpeedMultiplier = 2,
		Hitstop = 0.06, -- brief freeze-frame on success (client feedback only)
	},

	Validation = {
		-- Maximum distance between the client-reported shot origin and the server's
		-- view of the character's head. Covers latency at high movement speeds.
		MaxShotOriginDeviation = 14,
		-- Allowed fraction of the configured fire interval (0.85 = 15% jitter tolerance).
		FireIntervalTolerance = 0.85,
		-- Rate limit for combat remotes (requests per second, burst).
		CombatRequestsPerSecond = 30,
		CombatRequestBurst = 12,
	},
}

return Freeze.deep(CombatConfig)
