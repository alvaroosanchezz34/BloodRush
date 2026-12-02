--!strict
--[[
	Server Bootstrap
	The ONLY server Script. Everything else is a ModuleScript loaded through the Loader.

	Order:
	  1. Validate configuration (abort on errors when StrictConfigValidation is on).
	  2. Create network endpoints.
	  3. Load and run services (Init -> Start).
	  4. Handshake: answer ClientReady with build information.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local GameConfig = require(Shared.Config.GameConfig)
local AudioConfig = require(Shared.Config.AudioConfig)
local ConfigValidator = require(Shared.Config.ConfigValidator)
local Remotes = require(Shared.Remotes.Remotes)
local Loader = require(Shared.Util.Loader)
local Log = require(Shared.Util.Log)

local log = Log.new("Bootstrap")
local startedAt = os.clock()

log:info(`{GameConfig.Title} v{GameConfig.Version} ({GameConfig.Milestone}) starting`)

-- 1. Configuration ------------------------------------------------------------
local configErrors = ConfigValidator.validateAll()
for _, message in configErrors do
	log:error("config:", message)
end
if #configErrors > 0 and GameConfig.StrictConfigValidation then
	error(`[BLOOD//RUSH] {#configErrors} configuration error(s); server start aborted. See output above.`)
end

local missingAssets = ConfigValidator.listMissingAssets(AudioConfig)
if #missingAssets > 0 then
	log:info(`{#missingAssets} audio asset(s) still use placeholders (see docs/ASSETS.md)`)
	for _, entry in missingAssets do
		log:debug("missing asset:", entry)
	end
end

-- 2. Network ------------------------------------------------------------------
Remotes.createAll()

-- 3. Services -----------------------------------------------------------------
local services = Loader.load(script.Parent.Services, log)
local servicesOk = Loader.run(services, log)

-- 4. Handshake ------------------------------------------------------------------
local clientReady = Remotes.event("ClientReady")
local serverNotice = Remotes.event("ServerNotice")
local readyPlayers: { [Player]: boolean } = {}

clientReady.OnServerEvent:Connect(function(player: Player)
	if readyPlayers[player] then
		return -- ignore duplicates; the handshake happens once per session
	end
	readyPlayers[player] = true
	log:info(`{player.Name} is ready`)
	serverNotice:FireClient(player, {
		Version = GameConfig.Version,
		Milestone = GameConfig.Milestone,
		ConfigErrors = #configErrors,
		MissingAssets = #missingAssets,
		ServicesOk = servicesOk,
	})
end)

Players.PlayerRemoving:Connect(function(player: Player)
	readyPlayers[player] = nil
end)

log:info(string.format("bootstrap complete in %.1f ms", (os.clock() - startedAt) * 1000))
