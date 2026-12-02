--!strict
--[[
	StyleConfig
	Style Rank meter (D -> SSS). The server owns the meter; the client only displays it.

	Model:
	  * Actions add points to the meter. The meter decays every second at the current
	    rank's DecayPerSecond.
	  * Taking damage removes DamagePenaltyPerHealth * damage points.
	  * Repeating the same action inside Repetition.Window yields diminishing returns
	    (Repetition.Multipliers), so variety is always worth more than spam.
	  * Score = points awarded * current rank ScoreMultiplier.
]]

local Types = require(script.Parent.Parent.Types.Types)
local Freeze = require(script.Parent.Parent.Util.Freeze)

type StyleConfig = {
	MaxMeter: number,
	DamagePenaltyPerHealth: number,
	Repetition: {
		Window: number,
		Multipliers: { number },
	},
	-- A rank must be held this long before the meter can drop below it (prevents flicker).
	RankDropGrace: number,
	Ranks: { Types.StyleRank },
	Events: { [string]: Types.StyleEvent },
}

local StyleConfig: StyleConfig = {
	MaxMeter = 2000,
	DamagePenaltyPerHealth = 4,
	Repetition = {
		Window = 6,
		Multipliers = { 1, 0.7, 0.45, 0.25 }, -- 1st, 2nd, 3rd, 4th+ repetition
	},
	RankDropGrace = 0.75,
	Ranks = {
		{
			Id = "D",
			Name = "DORMANT",
			Threshold = 0,
			DecayPerSecond = 10,
			ScoreMultiplier = 1,
			Color = Color3.fromRGB(150, 145, 140),
		},
		{
			Id = "C",
			Name = "CRUEL",
			Threshold = 150,
			DecayPerSecond = 25,
			ScoreMultiplier = 1.2,
			Color = Color3.fromRGB(200, 190, 175),
		},
		{
			Id = "B",
			Name = "BRUTAL",
			Threshold = 350,
			DecayPerSecond = 40,
			ScoreMultiplier = 1.4,
			Color = Color3.fromRGB(225, 160, 120),
		},
		{
			Id = "A",
			Name = "ATROCIOUS",
			Threshold = 600,
			DecayPerSecond = 60,
			ScoreMultiplier = 1.7,
			Color = Color3.fromRGB(230, 110, 80),
		},
		{
			Id = "S",
			Name = "SAVAGE",
			Threshold = 900,
			DecayPerSecond = 80,
			ScoreMultiplier = 2,
			Color = Color3.fromRGB(220, 50, 45),
		},
		{
			Id = "SS",
			Name = "SANGUINE STORM",
			Threshold = 1250,
			DecayPerSecond = 110,
			ScoreMultiplier = 2.5,
			Color = Color3.fromRGB(190, 15, 25),
		},
		{
			Id = "SSS",
			Name = "SUPREME SLAUGHTER",
			Threshold = 1650,
			DecayPerSecond = 140,
			ScoreMultiplier = 3,
			Color = Color3.fromRGB(255, 235, 220),
		},
	},
	Events = {
		Kill = { Label = "KILL", Points = 100 },
		AerialKill = { Label = "SKYKILL", Points = 60 },
		WeakpointKill = { Label = "CORE BREACH", Points = 50 },
		CloseRangeKill = { Label = "POINT BLANK", Points = 40 },
		MultiKill = { Label = "MULTI-KILL", Points = 80 }, -- per extra kill in the same instant
		WeaponSwapKill = { Label = "FRESH STEEL", Points = 70 }, -- kill within 1s of switching
		Parry = { Label = "RIPOSTE", Points = 150 },
		ProjectileReturnKill = { Label = "RETURN TO SENDER", Points = 120 },
		Interrupt = { Label = "INTERRUPTED", Points = 120 },
		AirborneDetonation = { Label = "SKY BURST", Points = 90 },
		ShellPierce = { Label = "FAULT DETONATION", Points = 110 }, -- RIFT-6 alt detonates a shell
		NoDamageEncounter = { Label = "UNTOUCHED", Points = 250 },
	},
}

return Freeze.deep(StyleConfig)
