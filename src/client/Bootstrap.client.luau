--!strict
--[[
	Client Bootstrap
	The ONLY client LocalScript. Loads controllers through the Loader, then tells the
	server it is ready. Controllers own all client presentation: input, camera,
	movement prediction, HUD and audio. The client never decides gameplay outcomes.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

if not game:IsLoaded() then
	game.Loaded:Wait()
end

-- game.Loaded guarantees the initial replication snapshot; WaitForChild keeps the
-- script robust if it is ever moved somewhere that runs earlier.
local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = Shared:WaitForChild("Config")
local Util = Shared:WaitForChild("Util")
local GameConfig = require(Config:WaitForChild("GameConfig") :: ModuleScript)
local ConfigValidator = require(Config:WaitForChild("ConfigValidator") :: ModuleScript)
local Remotes = require(Shared:WaitForChild("Remotes"):WaitForChild("Remotes") :: ModuleScript)
local Loader = require(Util:WaitForChild("Loader") :: ModuleScript)
local Log = require(Util:WaitForChild("Log") :: ModuleScript)

local log = Log.new("Bootstrap")
log:info(`{GameConfig.Title} v{GameConfig.Version} client starting`)

-- The server aborts on invalid configuration; the client only reports, so a
-- developer sees the problem on both sides of the Studio output.
local configErrors = ConfigValidator.validateAll()
for _, message in configErrors do
	log:error("config:", message)
end

local serverNotice = Remotes.event("ServerNotice")
serverNotice.OnClientEvent:Connect(function(notice: any)
	if type(notice) ~= "table" then
		return
	end
	if notice.Version ~= GameConfig.Version then
		log:warn(`version mismatch: server {tostring(notice.Version)}, client {GameConfig.Version}`)
	end
	log:info(
		`handshake complete: server {tostring(notice.Version)} ({tostring(notice.Milestone)}),`,
		`config errors {tostring(notice.ConfigErrors)}, placeholder audio {tostring(notice.MissingAssets)},`,
		`services ok {tostring(notice.ServicesOk)}`
	)
end)

local controllers = Loader.load(script.Parent:WaitForChild("Controllers"), log)
Loader.run(controllers, log)

Remotes.event("ClientReady"):FireServer()
