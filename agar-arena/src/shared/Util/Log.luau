--!strict
--[[
	Log
	Scoped, level-filtered output. Every line carries the side (Server / Client) and the
	system that wrote it, so the Studio output stays readable with both sides running.

		local log = Log.new("SpawnService")
		log:info("spawned", player.Name)
]]

local RunService = game:GetService("RunService")

local Config = require(script.Parent.Parent.Config)

local LEVELS: { [string]: number } = { Debug = 1, Info = 2, Warn = 3, Error = 4 }
local MIN_LEVEL = LEVELS[Config.Game.LogLevel] or LEVELS.Info
local SIDE = if RunService:IsServer() then "Server" else "Client"

local Log = {}
Log.__index = Log

export type Logger = typeof(setmetatable({} :: { _prefix: string }, Log))

function Log.new(scope: string): Logger
	return setmetatable({ _prefix = `[{Config.Game.Title}][{SIDE}][{scope}]` }, Log)
end

function Log.debug(self: Logger, ...: any)
	if MIN_LEVEL <= LEVELS.Debug then
		print(self._prefix, ...)
	end
end

function Log.info(self: Logger, ...: any)
	if MIN_LEVEL <= LEVELS.Info then
		print(self._prefix, ...)
	end
end

function Log.warn(self: Logger, ...: any)
	if MIN_LEVEL <= LEVELS.Warn then
		warn(self._prefix, ...)
	end
end

-- Reports a failure without stopping the caller.
function Log.error(self: Logger, ...: any)
	warn(self._prefix, "ERROR:", ...)
end

return Log
