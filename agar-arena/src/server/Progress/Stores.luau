--!strict
--[[
	Stores
	Requests to the Roblox data stores: they can fail at any time, so every one of them is
	repeated with longer and longer waits before giving up.

	In Roblox Studio they fail always unless the experience is published and has "Enable
	Studio Access to API Services" on. Then the game goes on without saving anything.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Log = require(Shared.Util.Log)

local PROGRESS = Config.Progress

local log = Log.new("Stores")

local Stores = {
	Available = true, -- false once it is known that they will never work here
	-- In Studio there are keys that give anything, so what is saved there is kept apart from
	-- the published game. "global" is what a store has when it is opened without a scope.
	Scope = if RunService:IsStudio() then "Studio" else "global",
	Pending = 0, -- requests that have not finished yet
}

local function giveUp(reason: any)
	if Stores.Available then
		Stores.Available = false
		log:info(`nothing will be saved in this server: {reason}`)
	end
end

local function attempt(what: string, request: () -> any): (boolean, any)
	local wait = PROGRESS.RetrySeconds
	for try = 1, PROGRESS.Attempts do
		if not Stores.Available then
			break
		end
		local ok, result = pcall(request)
		if ok then
			return true, result
		elseif RunService:IsStudio() then
			giveUp(result)
		elseif try == PROGRESS.Attempts then
			log:warn(`{what} failed {try} times: {result}`)
		else
			task.wait(wait)
			wait *= 2
		end
	end
	return false, nil
end

-- Runs a request until it works. Returns whether it did and its first result.
function Stores.attempt(what: string, request: () -> any): (boolean, any)
	Stores.Pending += 1
	local ok, result = attempt(what, request)
	Stores.Pending -= 1
	return ok, result
end

-- Opens a store with one of the methods of DataStoreService. Returns nil when this place
-- cannot have any, because it is not published.
function Stores.open(open: () -> any): any
	local ok, result = pcall(open)
	if ok then
		return result
	end
	giveUp(result)
	return nil
end

return Stores
