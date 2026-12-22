--!strict
--[[
	RecordsService
	The biggest cells ever, in all the servers. Each player appears once, with their best in
	the modes that count for it (Ranked in Config.Modes).

	WorldEvent "Records", { Available: boolean, List: { { Name: string, Mass: number } } }
]]

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserService = game:GetService("UserService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Log = require(Shared.Util.Log)

local Stores = require(script.Parent.Parent.Progress.Stores)
local PlayerService = require(script.Parent.PlayerService)
local ProgressService = require(script.Parent.ProgressService)

type Record = { Name: string, Mass: number }

local RECORDS = Config.Progress.Records

local log = Log.new("RecordsService")
local names: { [number]: string } = {} -- by user, once known
local store: OrderedDataStore?
local current: { Available: boolean, List: { Record } } = { Available = false, List = {} }

local RecordsService = {
	Priority = 70,
}

local function learnNames(userIds: { number })
	local unknown: { number } = {}
	for _, userId in userIds do
		if names[userId] == nil then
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
			names[info.Id] = info.DisplayName
		end
	else
		log:warn("could not read the names of the records:", infos)
	end
end

local function refresh()
	local source = store
	if source == nil then
		return
	end
	local ok, entries = Stores.attempt("reading the records", function()
		return source:GetSortedAsync(false, RECORDS.Places):GetCurrentPage()
	end)
	if not ok then
		return
	end
	local userIds: { number } = {}
	for _, entry in entries do
		table.insert(userIds, tonumber(entry.key) :: number)
	end
	learnNames(userIds)
	local list: { Record } = {}
	for index, entry in entries do
		table.insert(list, { Name = names[userIds[index]] or "?", Mass = entry.value })
	end
	current = { Available = true, List = list }
	PlayerService:Announce(nil, "Records", current)
end

local function submit(userId: number, mass: number)
	local target = store
	-- The players of a local test in Studio have negative numbers and no name to show.
	if target and userId > 0 and mass >= RECORDS.MinMass then
		Stores.attempt(`saving the record of {userId}`, function()
			return target:UpdateAsync(tostring(userId), function(old: number?)
				return if old and old >= mass then nil :: any else mass -- nil changes nothing
			end)
		end)
	end
end

function RecordsService.Init(_self: any)
	store = Stores.open(function()
		return DataStoreService:GetOrderedDataStore(Config.Progress.RecordsName, Stores.Scope)
	end)
	ProgressService.NewBest:Connect(submit)
	PlayerService.SessionReady:Connect(function(session: PlayerService.Session)
		PlayerService:Tell(session, "Records", current)
	end)
end

function RecordsService.Start(_self: any)
	while Stores.Available do
		refresh()
		task.wait(RECORDS.RefreshSeconds)
	end
end

return RecordsService
