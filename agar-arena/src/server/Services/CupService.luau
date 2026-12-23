--!strict
--[[
	CupService
	The weekly cup, among the players of all the servers (Economy/Cup has its rules): it
	writes down the points of the players who are here, tells everybody how the list goes, and
	gives the prizes when a week ends.

	The list of a week is an ordered data store that is used again some weeks later. The
	number of the week is the first part of every mark, so what is left of another week is
	below, and never mistaken for one of this.

	WorldEvent messages:
	  "Cup", Cup.State                          to everybody, when the list has changed
	  "Reward", { Source = "Cup", Place, Won }  to a player, for a week that has ended
]]

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Calendar = require(Shared.Economy.Calendar)
local Cup = require(Shared.Economy.Cup)
local Choices = require(Shared.Progress.Choices)
local Log = require(Shared.Util.Log)

local Economy = require(script.Parent.Parent.Progress.Economy)
local Names = require(script.Parent.Parent.Progress.Names)
local Stores = require(script.Parent.Parent.Progress.Stores)
local PlayerService = require(script.Parent.PlayerService)
local ProgressService = require(script.Parent.ProgressService)

type Session = PlayerService.Session

-- Points of a player that are not in the list yet.
type Mark = { Week: number, Points: number }

local CUP = Config.Cup
local WEEK_SECONDS = 7 * 86400
local STEP = 1e7 -- a mark is the week times this, plus the points
local WINNERS = 3 -- of the last week, that are told

local log = Log.new("CupService")
local lists: { OrderedDataStore? } = {}
local marks: { [number]: Mark } = {} -- by user, waiting to be sent
local sentAt: { [number]: number } = {} -- by user
local finals: { [number]: { Cup.Entry } } = {} -- by week, once nothing can change them
local paid: { [Session]: number } = {} -- the last week whose prize has been given, if they had any
local current: Cup.State = { Available = false, Counts = true, Week = 0, List = {}, Winners = {} }
local told = "" -- what the last message had, to know whether there is something new

local CupService = {
	Priority = 72,
}

local function listOf(week: number): OrderedDataStore?
	return lists[week % CUP.Lists + 1]
end

-- The best players of a week, from the first one. nil when it was not possible.
local function read(week: number): { Cup.Entry }?
	local list = listOf(week)
	if list == nil then
		return nil
	end
	local least = week * STEP
	local ok, page = Stores.attempt(`reading the cup of the week {week}`, function()
		return list:GetSortedAsync(false, CUP.Places, least, least + STEP - 1):GetCurrentPage()
	end)
	if not ok then
		return nil
	end
	local userIds: { number } = {}
	for index, each in page do
		userIds[index] = tonumber(each.key) :: number
	end
	Names.learn(userIds)
	local entries: { Cup.Entry } = {}
	for index, each in page do
		local userId = userIds[index]
		entries[index] = { UserId = userId, Name = Names.of(userId), Points = each.value - least }
	end
	return entries
end

-- The last week whose list is not going to change any more. For a while after the end of a
-- week, the marks of its last lives are still arriving.
local function lastFinal(now: number): number
	local week = Calendar.period("Week", now)
	local start = Calendar.endOf("Week", now) - WEEK_SECONDS
	return if now >= start + CUP.SettleSeconds then week - 1 else week - 2
end

local function final(week: number): { Cup.Entry }?
	if finals[week] == nil then
		finals[week] = read(week) :: any
	end
	return finals[week]
end

local function send(userId: number, mark: Mark)
	sentAt[userId] = os.clock()
	local list = listOf(mark.Week)
	if list == nil then
		return
	end
	local value = mark.Week * STEP + math.min(mark.Points, STEP - 1)
	Stores.attempt(`saving the cup of {userId}`, function()
		return list:UpdateAsync(tostring(userId), function(old: number?)
			return if old and old >= value then nil :: any else value -- nil changes nothing
		end)
	end)
end

local function flush(userId: number)
	local mark = marks[userId]
	if mark then
		marks[userId] = nil
		task.spawn(send, userId, mark)
	end
end

-- Takes note of the points that a player has now. They are sent a little later, together
-- with the ones of the next lives.
local function note(session: Session)
	local profile, userId = ProgressService:Of(session), session.Player.UserId
	-- The players of a local test in Studio have negative numbers and no name to show.
	if profile == nil or userId < 1 or PlayerService:IsPrivate() then
		return
	end
	local week = Choices.term(profile:View(), "Week", os.time())
	local points = Cup.points(week.Best)
	if points < CUP.MinPoints then
		return
	end
	if marks[userId] and marks[userId].Week ~= week.Period then
		flush(userId) -- what was missing of the week that has just ended
	end
	marks[userId] = { Week = week.Period, Points = points }
end

-- Gives what a player has won in the weeks that have ended. Returns false when some list
-- cannot be read: then it has to go on later.
local function pay(session: Session, last: number): boolean
	local profile = ProgressService:Of(session)
	if profile == nil or not profile.Known or (paid[session] or 0) >= last then
		return true
	end
	local oldest = Calendar.period("Week", os.time()) - CUP.Lists + 1
	for week = math.max(profile:CupPaid() + 1, oldest), last do
		local list = final(week)
		if list == nil then
			return false
		elseif ProgressService:Of(session) ~= profile then
			return true -- they have left meanwhile
		end
		local place = Cup.finalPlace(list, session.Player.UserId)
		local won = Economy.payCup(profile, week, place)
		if place and #won > 0 then
			log:info(`{session.Player.Name} was in the place {place} of the week {week}`)
			ProgressService:SaveSoon(session)
			ProgressService:Reward(session, { Source = "Cup", Place = place, Won = won })
		end
	end
	paid[session] = last
	return true
end

local function keyOf(state: Cup.State): string
	local parts = { tostring(state.Available), tostring(state.Week) }
	for _, list in { state.List, state.Winners } do
		for _, entry in list do
			table.insert(parts, `{entry.UserId} {entry.Points}`)
		end
		table.insert(parts, "")
	end
	return table.concat(parts, "/")
end

local function refresh(now: number)
	local week = Calendar.period("Week", now)
	local list = read(week)
	if list == nil and current.Week == week then
		return -- better the one that there was
	end
	local winners: { Cup.Entry } = {}
	if lastFinal(now) == week - 1 then
		local before = final(week - 1) or {}
		table.move(before, 1, math.min(WINNERS, #before), 1, winners)
	end
	current = {
		Available = list ~= nil,
		Counts = not PlayerService:IsPrivate(),
		Week = week,
		List = list or {},
		Winners = winners,
	}
	local key = keyOf(current)
	if key ~= told then
		told = key
		PlayerService:Announce(nil, "Cup", current)
	end
end

-- The prize of the first place of a week, without having won it. Only to test the game.
function CupService.Test(_self: any, session: Session)
	local profile = ProgressService:Of(session)
	if profile then
		local won = Economy.give(profile, Cup.prize(1))
		ProgressService:Refresh(session)
		ProgressService:Reward(session, { Source = "Cup", Place = 1, Won = won })
	end
end

function CupService.Init(_self: any)
	for index = 1, CUP.Lists do
		lists[index] = Stores.open(function()
			return DataStoreService:GetOrderedDataStore(CUP.StoreName .. "_" .. index, Stores.Scope)
		end)
	end
	PlayerService.SessionReady:Connect(function(session: Session)
		current.Counts = not PlayerService:IsPrivate()
		PlayerService:Tell(session, "Cup", current)
	end)
	ProgressService.LifeAdded:Connect(note)
	-- A mark that another server could not send is not lost: it is in the profile.
	ProgressService.Settled:Connect(note)
	PlayerService.SessionClosing:Connect(function(session: Session)
		flush(session.Player.UserId)
		sentAt[session.Player.UserId], paid[session] = nil, nil
	end)
	ProgressService.Closing:Connect(function()
		for userId in marks do
			flush(userId)
		end
	end)
end

-- Marks go on their own, because reading a list can take long when Roblox does not answer.
local function sendMarks()
	while true do
		task.wait(1)
		for userId in marks do
			if os.clock() >= (sentAt[userId] or -math.huge) + CUP.SubmitSeconds then
				flush(userId)
			end
		end
	end
end

function CupService.Start(_self: any)
	task.spawn(sendMarks)
	local refreshAt, payAt = 0, 0
	while Stores.Available do
		local now = os.time()
		if now >= refreshAt or Calendar.period("Week", now) ~= current.Week then
			refreshAt = now + CUP.RefreshSeconds
			refresh(now)
		end
		if now >= payAt then
			for _, session in table.clone(PlayerService.Sessions) do
				if not pay(session, lastFinal(now)) then
					payAt = now + CUP.RefreshSeconds
					break
				end
			end
		end
		task.wait(1)
	end
end

return CupService
