--!strict
--[[
	GameConfig
	Global build information and project-wide switches.
]]

local Types = require(script.Parent.Parent.Types.Types)
local Freeze = require(script.Parent.Parent.Util.Freeze)

type GameConfig = {
	Title: string,
	Version: string,
	Milestone: string,
	LogLevel: Types.LogLevel,
	-- Abort server startup when configuration validation fails. Keep true: broken tuning
	-- values must never reach a playtest silently.
	StrictConfigValidation: boolean,
	-- Design target. Enforced in the experience settings (Roblox Creator Hub), not in code.
	MaxPlayersPerServer: number,
	-- Seconds the client waits for replicated instances before reporting an error.
	ClientReplicationTimeout: number,
}

local GameConfig: GameConfig = {
	Title = "BLOOD//RUSH",
	Version = "0.1.0",
	Milestone = "M1-Foundation",
	LogLevel = "Info",
	StrictConfigValidation = true,
	MaxPlayersPerServer = 1,
	ClientReplicationTimeout = 15,
}

return Freeze.deep(GameConfig)
