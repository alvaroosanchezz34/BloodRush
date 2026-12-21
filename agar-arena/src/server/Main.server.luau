--!strict
--[[
	Server entry point. The only server Script: it validates the configuration and starts
	the services. Everything else is a ModuleScript.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local ConfigValidator = require(Shared.ConfigValidator)
local Loader = require(Shared.Util.Loader)
local Log = require(Shared.Util.Log)

local log = Log.new("Main")
log:info(`v{Config.Game.Version} ({Config.Game.Phase})`)

local problems = ConfigValidator.validate(Config)
for _, problem in problems do
	log:error("config:", problem)
end
if #problems > 0 then
	error(`{#problems} configuration problem(s) found; the server will not start`)
end

Loader.run(script.Parent.Services, log)
