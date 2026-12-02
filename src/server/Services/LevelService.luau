--!strict
--[[
	LevelService
	Owns the active level. In Milestone 2 that is always the Movement Lab; Milestone 6
	extends this service with the Chapter 01 encounter flow.

	  LevelService:GetSpawnCFrame() -> CFrame  (ground position + facing)
	  LevelService:GetKillHeight()  -> number  (falling below respawns the player)
]]

local ServerScriptService = game:GetService("ServerScriptService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Log = require(ReplicatedStorage.Shared.Util.Log)
local MovementLab = require(ServerScriptService.Server.Levels.MovementLab)

local log = Log.new("LevelService")

local LevelService = {
	Priority = 10, -- PlayerService needs the spawn point
}

local current: MovementLab.LevelInfo? = nil

function LevelService.Init(_self)
	local folder = Instance.new("Folder")
	folder.Name = "Level"
	folder.Parent = workspace
	current = MovementLab.build(folder)
	log:info("level built: MovementLab")
end

function LevelService.GetSpawnCFrame(_self): CFrame
	local level = current
	assert(level, "LevelService has no active level")
	return level.Spawn
end

function LevelService.GetKillHeight(_self): number
	local level = current
	return if level then level.KillHeight else -100
end

return LevelService
