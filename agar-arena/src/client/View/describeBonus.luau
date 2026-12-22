--!strict
--[[
	describeBonus
	What gives more experience now, as the player reads it: the weekend and the friends that
	are in the server. "" when there is nothing.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Calendar = require(Shared.Economy.Calendar)
local Choices = require(Shared.Progress.Choices)

local say = require(script.Parent.say)

local BONUS = Config.Economy.Bonus

return function(profile: Choices.Profile, now: number): string
	local parts: { string } = {}
	if Calendar.isWeekend(now) then
		table.insert(parts, say("BonusWeekend", { percent = math.round(BONUS.Weekend * 100) }))
	end
	local friends = math.min(profile.Friends, BONUS.MaxFriends)
	if friends > 0 then
		table.insert(parts, say("BonusFriends", { percent = math.round(friends * BONUS.PerFriend * 100) }))
	end
	return table.concat(parts, "   ·   ")
end
