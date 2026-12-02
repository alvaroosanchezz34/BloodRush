--!strict
--[[
	AudioConfig
	Sound groups, sound effects, adaptive music (IntensityDirector) and enemy voices
	(EnemyVoiceService).

	ASSET POLICY: every AssetId is "" until an ORIGINAL or properly licensed sound is
	uploaded to Roblox and its id is pasted here ("rbxassetid://<id>"). Empty ids are
	treated as missing placeholders: systems skip them silently and the startup report
	lists them. See docs/ASSETS.md for the full asset manifest and voice scripts.
]]

local Types = require(script.Parent.Parent.Types.Types)
local Freeze = require(script.Parent.Parent.Util.Freeze)

local function sfx(
	group: Types.SoundGroupName,
	volume: number,
	pitchVariance: number,
	spatial: boolean
): Types.SfxConfig
	return {
		AssetId = "",
		Volume = volume,
		PitchVariance = pitchVariance,
		Group = group,
		Spatial = spatial,
	}
end

local function line(subtitle: string): Types.VoiceLine
	return { AssetId = "", Subtitle = subtitle }
end

type AudioConfig = {
	SoundGroups: { [Types.SoundGroupName]: number },
	Sfx: { [string]: Types.SfxConfig },
	Music: {
		CrossfadeTime: number,
		ResyncThreshold: number,
		Layers: { [string]: Types.MusicLayerConfig },
		States: { [number]: Types.MusicStateConfig },
		BossTracks: { [string]: { Types.MusicLayerConfig } },
		Intensity: {
			DetectionHoldTime: number,
			CombatHoldTime: number,
			HighStyleRank: Types.StyleRankId,
			DownshiftDelay: number,
		},
	},
	Voice: {
		MaxConcurrent: number,
		GlobalMinGap: number,
		RollOffMinDistance: number,
		RollOffMaxDistance: number,
		Profiles: { [string]: Types.VoiceProfile },
	},
}

local AudioConfig: AudioConfig = {
	-- Default volumes. Player settings multiply these (Milestone 5).
	SoundGroups = {
		Master = 1,
		Music = 0.7,
		SFX = 0.9,
		Voice = 1,
		UI = 0.8,
	},

	Sfx = {
		-- Weapons
		Rift6Fire = sfx("SFX", 0.9, 0.04, false),
		Rift6AltFire = sfx("SFX", 1, 0.02, false),
		Rift6Reload = sfx("SFX", 0.7, 0, false),
		Rift6Equip = sfx("SFX", 0.6, 0.03, false),
		Breach12Fire = sfx("SFX", 1, 0.05, false),
		Breach12AltFire = sfx("SFX", 1, 0.03, false),
		Breach12Reload = sfx("SFX", 0.7, 0.06, false),
		Breach12Equip = sfx("SFX", 0.6, 0.03, false),
		GravemakerFire = sfx("SFX", 1, 0.04, false),
		GravemakerDetonate = sfx("SFX", 0.8, 0.02, false),
		GravemakerReload = sfx("SFX", 0.7, 0.03, false),
		GravemakerEquip = sfx("SFX", 0.6, 0.03, false),
		WeaponEmpty = sfx("SFX", 0.5, 0.05, false),
		Explosion = sfx("SFX", 1, 0.08, true),

		-- Movement
		Footstep = sfx("SFX", 0.35, 0.12, false),
		Jump = sfx("SFX", 0.5, 0.06, false),
		AirJump = sfx("SFX", 0.6, 0.04, false),
		Land = sfx("SFX", 0.5, 0.08, false),
		LandHard = sfx("SFX", 0.8, 0.05, false),
		SlideLoop = sfx("SFX", 0.5, 0, false),
		Dash = sfx("SFX", 0.7, 0.05, false),
		WallJump = sfx("SFX", 0.65, 0.05, false),

		-- Combat feedback
		ParrySuccess = sfx("SFX", 1, 0.03, false),
		ParryWhiff = sfx("SFX", 0.4, 0.05, false),
		HitMarker = sfx("UI", 0.5, 0.04, false),
		WeakpointHit = sfx("UI", 0.7, 0.03, false),
		Kill = sfx("UI", 0.7, 0.05, false),
		PlayerHurt = sfx("SFX", 0.8, 0.06, false),
		BloodHeal = sfx("SFX", 0.5, 0.05, false),
		StyleRankUp = sfx("UI", 0.7, 0, false),

		-- Enemy telegraphs (always spatial, always audible over music)
		ScrapperWindup = sfx("SFX", 0.9, 0.06, true),
		SentryCharge = sfx("SFX", 0.9, 0.02, true),
		JuggernautSwipeWarn = sfx("SFX", 1, 0.03, true),
		JuggernautSlamWarn = sfx("SFX", 1, 0.02, true),
		WardenWarn = sfx("SFX", 1, 0.02, true),
		WardenSlamWarn = sfx("SFX", 1, 0.02, true),
		WardenBeamCharge = sfx("SFX", 1, 0, true),

		-- UI
		UIClick = sfx("UI", 0.6, 0.02, false),
		UIHover = sfx("UI", 0.3, 0.02, false),
	},

	Music = {
		CrossfadeTime = 1.5,
		-- Stems drifting further apart than this (seconds) are snapped back in sync.
		ResyncThreshold = 0.05,
		-- All exploration/combat stems share one tempo and length so they can be layered.
		Layers = {
			Foundation = { AssetId = "", BaseVolume = 0.8 }, -- low industrial drone / pad
			Percussion = { AssetId = "", BaseVolume = 0.8 }, -- machine percussion
			Bass = { AssetId = "", BaseVolume = 0.75 }, -- distorted bass
			Lead = { AssetId = "", BaseVolume = 0.7 }, -- aggressive synth lead
			Frenzy = { AssetId = "", BaseVolume = 0.7 }, -- top layer: choir/noise/arps
		},
		States = {
			[0] = { Name = "Exploration", Layers = { Foundation = 1 } },
			[1] = { Name = "Detection", Layers = { Foundation = 1, Percussion = 0.6 } },
			[2] = { Name = "Combat", Layers = { Foundation = 1, Percussion = 1, Bass = 1 } },
			[3] = { Name = "HighStyle", Layers = { Foundation = 1, Percussion = 1, Bass = 1, Lead = 1 } },
			[4] = { Name = "Critical", Layers = { Foundation = 1, Percussion = 1, Bass = 1, Lead = 1, Frenzy = 1 } },
		},
		-- Boss tracks are full mixes, one per phase.
		BossTracks = {
			RedWarden = {
				{ AssetId = "", BaseVolume = 0.85 },
				{ AssetId = "", BaseVolume = 0.85 },
				{ AssetId = "", BaseVolume = 0.9 },
			},
		},
		Intensity = {
			DetectionHoldTime = 4, -- stay in Detection this long after the last sighting
			CombatHoldTime = 6, -- stay in Combat this long after the last damage event
			HighStyleRank = "A", -- rank at which state 3 engages
			DownshiftDelay = 3, -- minimum time before the music steps down a state
		},
	},

	Voice = {
		MaxConcurrent = 2, -- never more than two enemy voices at once
		GlobalMinGap = 0.35, -- seconds between any two voice line starts
		RollOffMinDistance = 10,
		RollOffMaxDistance = 140,
		Profiles = {
			Scrapper = {
				Priority = 1,
				Cooldown = 3.5,
				Lines = {
					Alert = { line("FLESH ON THE FLOOR."), line("INTRUDER. TEAR IT."), line("FRESH MATERIAL.") },
					Attack = { line("OPEN UP."), line("HOLD STILL."), line("SCRAP YOU.") },
					Pain = { line("GHH-"), line("SEAL BREACH-") },
					Death = { line("PRESSURE... LOST."), line("SHIFT... OVER.") },
				},
			},
			Sentry = {
				Priority = 3,
				Cooldown = 4,
				Lines = {
					Alert = { line("TARGET ACQUIRED."), line("UNREGISTERED BIOMASS.") },
					Attack = { line("DISCHARGE."), line("CORRECTIVE FIRE.") },
					Pain = { line("LENS INTEGRITY FAILING.") },
					Death = { line("SIGNAL... LO-") },
				},
			},
			Juggernaut = {
				Priority = 5,
				Cooldown = 5,
				Lines = {
					Alert = { line("YOU ARE ON MY FLOOR."), line("SMALL THING. COME HERE.") },
					Attack = { line("KNEEL."), line("FLATTEN.") },
					Pain = { line("IRRELEVANT.") },
					Death = { line("THE FURNACE... KEEPS... BURNING.") },
				},
			},
			RedWarden = {
				Priority = 10,
				Cooldown = 2,
				Lines = {
					Intro = { line("THE FOUNDRY DOES NOT ACCEPT VISITORS. ONLY MATERIAL.") },
					PhaseTwo = { line("ANOMALY PERSISTS. ESCALATING CORRECTION.") },
					PhaseThree = { line("ALL FURNACES TO MAXIMUM. BURN IT OUT.") },
					Critical = { line("STRUCTURAL ALERT."), line("CORE EXPOSURE UNACCEPTABLE.") },
					Attack = { line("CENSURE."), line("COMPLY."), line("SUBMIT TO THE LINE.") },
					Death = { line("PRODUCTION... HALTED. THE LINE... WILL REMEMBER YOU.") },
				},
			},
		},
	},
}

return Freeze.deep(AudioConfig)
