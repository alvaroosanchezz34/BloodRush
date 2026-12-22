--!strict
--[[
	ProgressService
	The progress and the choices of each player: it reads them when they arrive, applies
	them, and saves the changes from time to time, when they leave and when the server
	closes (see LifeService). Profile explains how nothing gets lost.

	WorldEvent "Profile", Choices.Profile   to its player, when something has changed
	SaveChoice (client -> server): name, value   a skin, a colour or a setting
]]

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Choices = require(Shared.Progress.Choices)
local Levels = require(Shared.Progress.Levels)
local RateLimiter = require(Shared.Util.RateLimiter)
local Signal = require(Shared.Util.Signal)
local Remotes = Shared.Remotes

local Profile = require(script.Parent.Parent.Progress.Profile)
local Stores = require(script.Parent.Parent.Progress.Stores)
local PlayerService = require(script.Parent.PlayerService)
local RosterService = require(script.Parent.RosterService)

type Session = PlayerService.Session

type Entry = {
	Profile: Profile.Profile,
	Loading: boolean,
	Loaded: boolean, -- the data store has answered
	FreeColor: number, -- the one that the player has without choosing any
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

local ProgressService = {
	Priority = 15,
	NewBest = Signal.new(), -- (userId, mass) somebody has beaten their own best mass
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
	local view = entry.Profile:View(entry.Loaded and Stores.Available)
	local contender = session.Contender
	local color = if view.Color ~= 0 then view.Color else entry.FreeColor
	RosterService:SetLook(contender, color, Choices.skinIndex(view.Skin) or 1)
	PlayerService:Tell(session, "Profile", view)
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
			entry.Loaded = true
		end
	end
	entry.Loading = false
	refresh(session)
end

local function write(session: Session, entry: Entry)
	local current, userId = store, session.Player.UserId
	while saving[userId] do
		task.wait(0.2)
	end
	if current == nil or not Stores.Available or not entry.Profile:HasChanges() then
		return
	end
	saving[userId] = true
	local changes = entry.Profile:BeginSave()
	local ok, raw = Stores.attempt(`saving {userId}`, function()
		return current:UpdateAsync(keyOf(userId), function(old: any)
			return Profile.merge(Profile.read(old), changes), { userId }
		end)
	end)
	entry.Profile:EndSave(ok, raw)
	entry.Loaded = entry.Loaded or ok
	saving[userId] = nil
end

local function save(session: Session, entry: Entry)
	unfinished += 1
	write(session, entry)
	unfinished -= 1
end

-- Adds a finished life. Returns the experience earned and whether it is a personal best.
function ProgressService.AddLife(_self: any, session: Session, life: Levels.Life): (number, boolean)
	local entry = entries[session]
	if entry == nil then
		return 0, false
	end
	local earned, record = entry.Profile:AddLife(life)
	if entry.Profile:View(true).BestMass == math.round(life.BestMass) then
		ProgressService.NewBest:Fire(session.Player.UserId, math.round(life.BestMass))
	end
	refresh(session)
	return earned, record
end

function ProgressService.Init(_self: any)
	store = Stores.open(function()
		return DataStoreService:GetDataStore(PROGRESS.StoreName)
	end)
	PlayerService.SessionOpened:Connect(function(session: Session)
		entries[session] = {
			Profile = Profile.new(),
			Loading = true,
			Loaded = false,
			FreeColor = session.Contender.ColorIndex,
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

local function saveAll()
	for session, entry in entries do
		task.spawn(save, session, entry)
	end
end

-- Saves everybody and waits until it is done, because the server is about to close.
function ProgressService.Close(_self: any)
	saveAll()
	local start = os.clock()
	while unfinished > 0 and os.clock() - start < CLOSE_SECONDS do
		task.wait(0.1)
	end
end

function ProgressService.Start(_self: any)
	while true do
		task.wait(PROGRESS.AutosaveSeconds)
		saveAll()
	end
end

return ProgressService
