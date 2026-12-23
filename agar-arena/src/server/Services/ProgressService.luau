--!strict
--[[
	ProgressService
	The progress and the choices of each player: it reads them when they arrive, applies
	them, and saves the changes from time to time, when they leave and when the server
	closes (see LifeService). Profile explains how nothing gets lost, and Economy has the
	rules about what is earned and bought.

	WorldEvent messages, to its player:
	  "Profile", Choices.Profile       when something has changed
	  "Reward", { Source, Won, ... }   something has been given without asking for it (see
	                                   also EconomyService)
	SaveChoice (client -> server): name, value   a cosmetic or a setting
]]

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Calendar = require(Shared.Economy.Calendar)
local Choices = require(Shared.Progress.Choices)
local Levels = require(Shared.Progress.Levels)
local RateLimiter = require(Shared.Util.RateLimiter)
local Signal = require(Shared.Util.Signal)
local Remotes = Shared.Remotes

local Economy = require(script.Parent.Parent.Progress.Economy)
local Profile = require(script.Parent.Parent.Progress.Profile)
local Stores = require(script.Parent.Parent.Progress.Stores)
local PlayerService = require(script.Parent.PlayerService)
local RosterService = require(script.Parent.RosterService)

type Session = PlayerService.Session

-- Something that has been given, and why. Place is only for the cup.
export type Reward = { Source: string, Won: { Economy.Won }, Place: number? }

type Entry = {
	Profile: Profile.Profile,
	Loading: boolean,
	FreePaint: number, -- the one that the player has without choosing any
	Rewards: { Reward }, -- not told yet, because the client was not ready
	SaveAt: number, -- when it has to be saved at the latest
}

local PROGRESS = Config.Progress
local LIMIT = Config.Net.RateLimits.SaveChoice
local CLOSE_SECONDS = 25 -- Roblox closes the server after 30

local choiceLimiter = RateLimiter.new(LIMIT.Rate, LIMIT.Burst)
local entries: { [Session]: Entry } = {}
local saving: { [number]: boolean } = {} -- by user: a save has not finished yet
local leaving: { [number]: number } = {} -- by user: visits that have ended and are not saved yet
local unfinished = 0 -- saves that have been asked for
local store: DataStore?
local today = 0 -- the last day in which everybody was put up to date

local ProgressService = {
	Priority = 15,
	LifeAdded = Signal.new(), -- (session, life) it is already in the profile
	Settled = Signal.new(), -- (session) their profile is known and up to date
	-- (session, source, item) something else has changed it: a request (see EconomyService) or
	-- a prize. The item is the chest or, for the cup, the place.
	Traded = Signal.new(),
	Closing = Signal.new(), -- the server is about to close: whatever is not saved has to be
}

local function keyOf(userId: number): string
	return `player_{userId}`
end

-- Tells the player about their progress and makes their cells look as they chose.
local function refresh(session: Session)
	local entry = entries[session]
	if entry == nil or entry.Loading then
		return
	end
	local view = table.clone(entry.Profile:View())
	view.Saved = entry.Profile.Known and Stores.Available
	RosterService:SetOutfit(session.Contender, Choices.outfit(view.Look, entry.FreePaint))
	PlayerService:Tell(session, "Profile", view)
	if session.Ready then
		-- After the profile, so that the client shows them over what there is now.
		for _, reward in entry.Rewards do
			PlayerService:Tell(session, "Reward", reward)
		end
		entry.Rewards = {}
	end
end

ProgressService.Refresh = function(_self: any, session: Session)
	refresh(session)
end

-- Tells a player what they have been given, as soon as their client can hear it.
function ProgressService.Reward(_self: any, session: Session, reward: Reward)
	local entry = entries[session]
	if entry then
		table.insert(entry.Rewards, reward)
		refresh(session)
		ProgressService.Traded:Fire(session, reward.Source, reward.Place)
	end
end

local function settle(session: Session, entry: Entry)
	local won = Economy.settle(entry.Profile, os.time())
	if #won > 0 then
		table.insert(entry.Rewards, { Source = "Settle", Won = won })
	end
	refresh(session)
	ProgressService.Settled:Fire(session)
end

local function load(session: Session)
	local entry, userId = entries[session], session.Player.UserId
	-- Somebody who comes back at once waits for their last visit to be saved.
	while leaving[userId] do
		task.wait(0.2)
	end
	local current = store
	if current then
		local options = Instance.new("DataStoreGetOptions")
		options.UseCache = false
		local ok, raw = Stores.attempt(`loading {userId}`, function()
			return current:GetAsync(keyOf(userId), options)
		end)
		if ok then
			entry.Profile:Load(raw)
		end
	end
	entry.Profile.Known = entry.Profile.Known or not Stores.Available
	entry.Loading = false
	settle(session, entry)
end

-- Returns whether everything is saved.
local function write(session: Session, entry: Entry): boolean
	local current, userId = store, session.Player.UserId
	while saving[userId] do
		task.wait(0.2)
	end
	entry.SaveAt = os.clock() + PROGRESS.AutosaveSeconds
	if current == nil or not Stores.Available then
		return false
	elseif not entry.Profile:HasChanges() then
		return true
	end
	saving[userId] = true
	local changes = entry.Profile:BeginSave()
	local ok, raw = Stores.attempt(`saving {userId}`, function()
		return current:UpdateAsync(keyOf(userId), function(old: any)
			return Profile.save(old, changes), { userId }
		end)
	end)
	local wasKnown = entry.Profile.Known
	entry.Profile:EndSave(ok, raw)
	saving[userId] = nil
	if ok and not wasKnown and entries[session] == entry then
		settle(session, entry)
	end
	return ok
end

local function save(session: Session, entry: Entry): boolean
	unfinished += 1
	local ok = write(session, entry)
	unfinished -= 1
	return ok
end

-- The profile of a player, once it is known; nil before that.
function ProgressService.Of(_self: any, session: Session): Profile.Profile?
	local entry = entries[session]
	return if entry and not entry.Loading then entry.Profile else nil
end

-- Saves a player now and waits for it. Returns whether it worked.
function ProgressService.Save(_self: any, session: Session): boolean
	local entry = entries[session]
	return entry ~= nil and save(session, entry)
end

-- Something important has changed: it is saved in a few seconds, together with whatever
-- else happens until then.
function ProgressService.SaveSoon(_self: any, session: Session)
	local entry = entries[session]
	if entry then
		entry.SaveAt = math.min(entry.SaveAt, os.clock() + PROGRESS.SoonSeconds)
	end
end

-- Adds a finished life.
function ProgressService.AddLife(_self: any, session: Session, life: Levels.Life): Economy.Outcome
	local entry = entries[session]
	local outcome = Economy.finishLife(entry.Profile, life, os.time(), PlayerService:IsPrivate())
	ProgressService.LifeAdded:Fire(session, life)
	refresh(session)
	return outcome
end

function ProgressService.Init(_self: any)
	store = Stores.open(function()
		return DataStoreService:GetDataStore(PROGRESS.StoreName, Stores.Scope)
	end)
	PlayerService.SessionOpened:Connect(function(session: Session)
		entries[session] = {
			Profile = Profile.new(),
			Loading = true,
			FreePaint = session.Contender.Outfit.Paint,
			Rewards = {},
			SaveAt = os.clock() + PROGRESS.AutosaveSeconds,
		}
		load(session)
	end)
	PlayerService.SessionReady:Connect(refresh)
	PlayerService.SessionClosing:Connect(function(session: Session)
		choiceLimiter:Forget(session.Player)
		local userId = session.Player.UserId
		leaving[userId] = (leaving[userId] or 0) + 1
		-- After the other services have finished with this player: the life that is ending
		-- counts too.
		task.defer(function()
			local entry = entries[session]
			entries[session] = nil
			save(session, entry)
			leaving[userId] -= 1
			if leaving[userId] == 0 then
				leaving[userId] = nil
			end
		end)
	end)

	Remotes.SaveChoice.OnServerEvent:Connect(function(player: Player, name: unknown, value: unknown)
		local session = PlayerService.Sessions[player]
		local entry = if session then entries[session] else nil
		if session and entry and choiceLimiter:Allow(player) then
			-- The answer goes in any case: if it was refused, the client has to know.
			entry.Profile:Choose(name, value)
			refresh(session)
		end
	end)
end

-- Saves everybody and waits until it is done, because the server is about to close.
function ProgressService.Close(_self: any)
	ProgressService.Closing:Fire()
	for session, entry in entries do
		task.spawn(save, session, entry)
	end
	local start = os.clock()
	while (unfinished > 0 or Stores.Pending > 0) and os.clock() - start < CLOSE_SECONDS do
		task.wait(0.1)
	end
end

function ProgressService.Start(_self: any)
	today = Calendar.period("Day", os.time())
	while true do
		task.wait(1)
		local day = Calendar.period("Day", os.time())
		for session, entry in entries do
			if os.clock() >= entry.SaveAt then
				entry.SaveAt = math.huge -- until it has been saved
				task.spawn(save, session, entry)
			end
			if day ~= today and not entry.Loading then
				settle(session, entry) -- the season may have ended
			end
		end
		today = day
	end
end

return ProgressService
