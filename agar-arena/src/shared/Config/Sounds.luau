--!strict
--[[
	Config.Sounds
	Every sound of the game. `Id` is a sound that comes with Roblox, so the game is never
	silent. The original ones are in assets/sounds: upload them to Roblox (docs/LAUNCH.md)
	and write their numbers in `Original`, which is used instead when it is not 0.

	Volume goes from 0 to 1. Speed changes the pitch of the sound of Roblox, not of the
	original one. Each time that it is played, the pitch moves up or down by a random amount
	of up to Spread. `Gap` is the least time between two of them, in seconds.
]]

return {
	Effects = {
		Eat = {
			Original = 0,
			Id = "rbxasset://sounds/volume_slider.ogg",
			Volume = 0.22,
			Speed = 1.5,
			Spread = 0.2,
			Gap = 0.045,
		},
		Absorb = {
			Original = 0,
			Id = "rbxasset://sounds/impact_water.mp3",
			Volume = 0.45,
			Speed = 1.5,
			Spread = 0.1,
			Gap = 0.08,
		},
		Lost = {
			Original = 0,
			Id = "rbxasset://sounds/impact_water.mp3",
			Volume = 0.6,
			Speed = 0.65,
			Spread = 0,
			Gap = 0.2,
		},
		Split = {
			Original = 0,
			Id = "rbxasset://sounds/action_jump.mp3",
			Volume = 0.4,
			Speed = 1.25,
			Spread = 0.06,
			Gap = 0.05,
		},
		Throw = {
			Original = 0,
			Id = "rbxasset://sounds/action_jump_land.mp3",
			Volume = 0.35,
			Speed = 1.7,
			Spread = 0.1,
			Gap = 0.05,
		},
		Join = {
			Original = 0,
			Id = "rbxasset://sounds/action_jump_land.mp3",
			Volume = 0.3,
			Speed = 1.1,
			Spread = 0.05,
			Gap = 0.1,
		},
		Crystal = {
			Original = 0,
			Id = "rbxasset://sounds/impact_explosion_03.mp3",
			Volume = 0.35,
			Speed = 1.8,
			Spread = 0.1,
			Gap = 0.1,
		},
		Spawn = {
			Original = 0,
			Id = "rbxasset://sounds/action_get_up.mp3",
			Volume = 0.35,
			Speed = 1.2,
			Spread = 0,
			Gap = 0.2,
		},
		Crown = {
			Original = 0,
			Id = "rbxasset://sounds/action_get_up.mp3",
			Volume = 0.45,
			Speed = 1.6,
			Spread = 0,
			Gap = 0.5,
		},
		Level = {
			Original = 0,
			Id = "rbxasset://sounds/action_get_up.mp3",
			Volume = 0.45,
			Speed = 1.9,
			Spread = 0,
			Gap = 0.5,
		},
		Round = {
			Original = 0,
			Id = "rbxasset://sounds/action_get_up.mp3",
			Volume = 0.45,
			Speed = 0.9,
			Spread = 0,
			Gap = 0.5,
		},
		Victory = {
			Original = 0,
			Id = "rbxasset://sounds/action_get_up.mp3",
			Volume = 0.55,
			Speed = 1.35,
			Spread = 0,
			Gap = 0.5,
		},
		Open = {
			Original = 0,
			Id = "rbxasset://sounds/action_jump_land.mp3",
			Volume = 0.45,
			Speed = 0.75,
			Spread = 0,
			Gap = 0.1,
		},
		Prize = {
			Original = 0,
			Id = "rbxasset://sounds/volume_slider.ogg",
			Volume = 0.4,
			Speed = 1.2,
			Spread = 0,
			Gap = 0.05,
		},
		Click = {
			Original = 0,
			Id = "rbxasset://sounds/volume_slider.ogg",
			Volume = 0.35,
			Speed = 1,
			Spread = 0,
			Gap = 0.03,
		},
	},

	-- These repeat without end. The volume of the whirlpool depends on how close it is.
	Loops = {
		Whirlpool = { Original = 0, Id = "rbxasset://sounds/action_falling.ogg", Volume = 0.35, Speed = 0.8 },
		Music = { Original = 0, Id = "", Volume = 0.45, Speed = 1 },
	},
}
