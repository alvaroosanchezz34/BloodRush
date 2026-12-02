--!strict
--[[
	Log
	Scoped, level-filtered logging. Every message is prefixed with the build context
	(Server/Client) and the scope, so Studio output stays readable with both sides running.

	local log = Log.new("CombatService")
	log:info("Player fired", weaponId)
]]

local RunService = game:GetService("RunService")

local GameConfig = require(script.Parent.Parent.Config.GameConfig)

local LEVELS = {
	Debug = 1,
	Info = 2,
	Warn = 3,
	Error = 4,
}

local CONTEXT = if RunService:IsServer() then "Server" else "Client"

local Log = {}
Log.__index = Log

export type Logger = typeof(setmetatable({} :: { _prefix: string }, Log))

local function enabled(level: number): boolean
	return level >= (LEVELS[GameConfig.LogLevel] or LEVELS.Info)
end

function Log.new(scope: string): Logger
	return setmetatable({ _prefix = `[BLOOD//RUSH][{CONTEXT}][{scope}]` }, Log)
end

function Log.debug(self: Logger, ...: any)
	if enabled(LEVELS.Debug) then
		print(self._prefix, ...)
	end
end

function Log.info(self: Logger, ...: any)
	if enabled(LEVELS.Info) then
		print(self._prefix, ...)
	end
end

function Log.warn(self: Logger, ...: any)
	if enabled(LEVELS.Warn) then
		warn(self._prefix, ...)
	end
end

-- Reports an error without halting the caller. Use error() directly when execution
-- must stop.
function Log.error(self: Logger, ...: any)
	warn(self._prefix, "ERROR:", ...)
end

return Log
