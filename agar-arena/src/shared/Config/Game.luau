--!strict
--[[
	Config.Game
	Build identity and project-wide switches.
]]

return {
	Title = "AGAR ARENA",
	Version = "2.1.0",

	-- Players per server the game is designed for. The real limit is set in the experience
	-- settings (Creator Hub) and should not be higher than this.
	MaxPlayers = 30,

	-- Least severe level printed to the output: "Debug" | "Info" | "Warn" | "Error".
	LogLevel = "Info",
}
