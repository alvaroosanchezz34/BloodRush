--!strict
--[[
	describeMission
	What a mission asks for, as the player reads it: "Eat 300 lights".
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Missions = require(ReplicatedStorage.Shared.Economy.Missions)

local Ui = require(script.Parent.Ui)
local say = require(script.Parent.say)

return function(mission: Missions.Mission): string
	local goal = if mission.Stat == "Seconds" then mission.Goal / 60 else mission.Goal
	local isOne = goal == 1 and mission.Stat == "Wins"
	return say("Mission" .. mission.Stat .. (if isOne then "One" else ""), { goal = Ui.number(goal) })
end
