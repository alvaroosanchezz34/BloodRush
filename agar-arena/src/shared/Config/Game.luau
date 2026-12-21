--!strict
--[[
	Config.Game
	Build identity and project-wide switches.
]]

return {
	Title = "AGAR ARENA",
	Version = "0.1.0",
	Phase = "Phase 1: Foundations",

	-- Players per server the game is designed for. The real limit is set in the experience
	-- settings (Creator Hub); this value is used to size and validate network packets.
	MaxPlayers = 30,

	-- Least severe level printed to the output: "Debug" | "Info" | "Warn" | "Error".
	LogLevel = "Info",
}
