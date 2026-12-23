--!strict
--[[
	Names
	What the players of the lists are called. Lists only keep the number of each user: the
	names are asked to Roblox, once for each one while the server lasts.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserService = game:GetService("UserService")

local Log = require(ReplicatedStorage.Shared.Util.Log)

local log = Log.new("Names")
local known: { [number]: string } = {}

local Names = {}

-- Finds out the names that are missing. It waits for the answer; there can be 200 at most.
function Names.learn(userIds: { number })
	local unknown: { number } = {}
	for _, userId in userIds do
		if known[userId] == nil then
			table.insert(unknown, userId)
		end
	end
	if #unknown == 0 then
		return
	end
	local ok, infos = pcall(function()
		return UserService:GetUserInfosByUserIdsAsync(unknown)
	end)
	if ok then
		for _, info in infos do
			known[info.Id] = info.DisplayName
		end
	else
		log:warn("could not read the names of a list:", infos)
	end
end

function Names.of(userId: number): string
	return known[userId] or "?"
end

return Names
