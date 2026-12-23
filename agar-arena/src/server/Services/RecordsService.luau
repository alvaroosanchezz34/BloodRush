--!strict
--[[
	RecordsService
	The biggest cells ever, in all the servers. Each player appears once, with their best in
	the modes that count for it (Ranked in Config.Modes). Private servers do not count.

	WorldEvent "Records", { Available: boolean, List: { { Name: string, Mass: number } } }
]]

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Levels = require(Shared.Progress.Levels)

local Names = require(script.Parent.Parent.Progress.Names)
local Stores = require(script.Parent.Parent.Progress.Stores)
local PlayerService = require(script.Parent.PlayerService)
local ProgressService = require(script.Parent.ProgressService)

type Record = { Name: string, Mass: number }

local RECORDS = Config.Progress.Records

local store: OrderedDataStore?
local current: { Available: boolean, List: { Record } } = { Available = false, List = {} }

local RecordsService = {
	Priority = 70,
}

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
	Names.learn(userIds)
	local list: { Record } = {}
	for index, entry in entries do
		table.insert(list, { Name = Names.of(userIds[index]), Mass = entry.value })
	end
	current = { Available = true, List = list }
	PlayerService:Announce(nil, "Records", current)
end

-- Whether a cell is big enough to appear in the list as it is now.
local function isRecord(mass: number): boolean
	local last = current.List[RECORDS.Places]
	return mass >= RECORDS.MinMass and (last == nil or mass > last.Mass)
end

local function submit(session: PlayerService.Session, life: Levels.Life)
	local target, userId, mass = store, session.Player.UserId, math.round(life.BestMass)
	-- The players of a local test in Studio have negative numbers and no name to show.
	if target == nil or userId < 1 or PlayerService:IsPrivate() then
		return
	elseif Config.Modes[life.Mode].Ranked and isRecord(mass) then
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
	ProgressService.LifeAdded:Connect(submit)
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
