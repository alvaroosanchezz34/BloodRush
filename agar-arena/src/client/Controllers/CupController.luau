--!strict
--[[
	CupController
	How the weekly cup goes: the list that the server sends, with the points that this player
	has right now.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Calendar = require(Shared.Economy.Calendar)
local Cup = require(Shared.Economy.Cup)
local Signal = require(Shared.Util.Signal)

local onWorldEvent = require(script.Parent.Parent.Netcode.onWorldEvent)
local ProfileController = require(script.Parent.ProfileController)

local localPlayer = Players.LocalPlayer :: Player

local CupController = {
	Priority = 8,
	State = { Available = false, Counts = true, Week = 0, List = {}, Winners = {} } :: Cup.State,
	Changed = Signal.new(), -- there is another list; the points are in ProfileController
}

-- What the best lives of this week of the player are worth, from the best one.
function CupController.Lives(_self: any): { number }
	return ProfileController:Term("Week").Best
end

function CupController.Points(self: any): number
	return Cup.points(self:Lives())
end

-- The list of this week. It is empty when the last one that has arrived is of another week.
function CupController.List(self: any): { Cup.Entry }
	local state: Cup.State = self.State
	local isCurrent = state.Week == Calendar.period("Week", ProfileController:Now())
	return Cup.with(if isCurrent then state.List else {}, {
		UserId = localPlayer.UserId,
		Name = localPlayer.DisplayName,
		Points = self:Points(),
	})
end

-- In which place of the list the player is, or nil when they are not in it.
function CupController.Place(self: any): number?
	return if self.State.Available then Cup.finalPlace(self:List(), localPlayer.UserId) else nil
end

function CupController.SecondsLeft(_self: any): number
	local now = ProfileController:Now()
	return Calendar.endOf("Week", now) - now
end

function CupController.Init(_self: any)
	onWorldEvent("Cup", function(state: Cup.State)
		CupController.State = state
		CupController.Changed:Fire()
	end)
end

return CupController
