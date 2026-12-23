--!strict
--[[
	ProfileController
	The progress and the choices of this player, and what they ask for in the shop. A choice
	is applied at once and sent to the server, which has the last word: if it does not accept
	it, its answer undoes it. What has a price is never applied here: it is asked for, and
	whatever has been given arrives with the answer (see EconomyService).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Calendar = require(Shared.Economy.Calendar)
local Choices = require(Shared.Progress.Choices)
local Items = require(Shared.Progress.Items)
local Levels = require(Shared.Progress.Levels)
local Signal = require(Shared.Util.Signal)

local onWorldEvent = require(script.Parent.Parent.Netcode.onWorldEvent)

-- A slider changes many times in a moment: only its last value is sent.
local SEND_SECONDS = 0.3
-- After this long without an answer, something else can be asked for.
local ANSWER_SECONDS = 6
-- Rewards that nobody has asked for just now.
local UNASKED = { Settle = true, Purchase = true, Cup = true }

export type Records = {
	Available: boolean,
	List: { { Name: string, Mass: number } },
}

-- Something that has been received. With a Refund, the player already had that item and got
-- those sparks instead.
export type Won = { Kind: string, Count: number, Item: string?, Refund: number? }

-- Source is the action that was asked for, or one of UNASKED. Product is what was paid with
-- Robux, and Place the one of the weekly cup.
export type Reward = { Source: string, Won: { Won }, Product: number?, Place: number? }

local waiting: { [string]: any } = {} -- choices that have not been sent
local sendTime = 0 -- seconds until they are sent
local busyTime = 0 -- seconds that an answer can still take

local ProfileController = {
	Priority = 7,
	Arrived = false,
	Profile = {
		Saved = true,
		Experience = 0,
		BestMass = 0,
		Absorbed = 0,
		KingSeconds = 0,
		Lives = 0,
		Wins = 0,
		TeamWins = 0,
		Sparks = 0,
		Stock = {},
		Owned = {},
		Luck = table.create(#Config.Shop.Gacha.Guarantees, 0),
		Gift = { Day = 0, Step = 0 },
		Day = Choices.newTerm(0),
		Week = Choices.newTerm(0),
		Month = Choices.newTerm(0),
		Friends = 0,
		Look = Choices.defaultLook(),
		Settings = Choices.defaultSettings(),
	} :: Choices.Profile,
	Records = { Available = false, List = {} } :: Records,
	Busy = false, -- something has been asked for and there is no answer yet
	Asked = {} :: { any }, -- with which arguments
	Fresh = {} :: Choices.Names, -- cosmetics that are new and have not been looked at
	Changed = Signal.new(), -- something in Profile, Busy or Fresh has a new value
	LevelUp = Signal.new(), -- (level)
	Unlocked = Signal.new(), -- (item) by playing; see Items.Item
	Rewarded = Signal.new(), -- (reward)
	Refused = Signal.new(), -- (source, reason)
	RecordsChanged = Signal.new(),
}

-- The moment that the server and its calendar use.
function ProfileController.Now(_self: any): number
	return Workspace:GetServerTimeNow()
end

-- What has been done in the current day, week or month.
function ProfileController.Term(self: any, period: Calendar.Period): Choices.Term
	return Choices.term(self.Profile, period, self:Now())
end

function ProfileController.Owns(self: any, item: Items.Item): boolean
	return Items.isOwned(item, self.Profile)
end

local function onProfile(profile: Choices.Profile)
	local before = ProfileController.Profile
	-- The first time that the progress is known, nothing of it is news.
	local isFirst = not ProfileController.Arrived or (profile.Saved and not before.Saved)
	ProfileController.Arrived = true
	ProfileController.Profile = profile
	-- What was chosen while this answer was on its way is still valid.
	for name, value in waiting do
		ProfileController:_apply(name, value)
	end
	local unlocked: { Items.Item } = {}
	if not isFirst then
		for _, item in Items.All do
			if Items.isOwned(item, profile) and not Items.isOwned(item, before) then
				ProfileController.Fresh[item.Id] = true
				if not profile.Owned[item.Id] then
					table.insert(unlocked, item)
				end
			end
		end
	end
	ProfileController.Changed:Fire()
	local level = Levels.of(profile.Experience)
	if not isFirst and level > Levels.of(before.Experience) then
		ProfileController.LevelUp:Fire(level)
	end
	for _, item in unlocked do
		ProfileController.Unlocked:Fire(item)
	end
end

function ProfileController._apply(self: any, name: string, value: any)
	local profile = self.Profile
	if table.find(Items.KINDS, name) then
		profile.Look[name] = value
	else
		profile.Settings[name] = value
	end
end

-- Changes a cosmetic (its Id, or "" to wear none) or a setting, if it is allowed.
function ProfileController.Choose(self: any, name: string, value: any)
	if Choices.isValid(name, value, self.Profile) then
		self:_apply(name, value)
		waiting[name] = value
		sendTime = SEND_SECONDS
		self.Changed:Fire()
	end
end

function ProfileController.Setting(self: any, name: string): number
	return self.Profile.Settings[name]
end

-- Those items are not news any more.
function ProfileController.LookAt(self: any, ids: { string })
	local changed = false
	for _, id in ids do
		changed = changed or self.Fresh[id] == true
		self.Fresh[id] = nil
	end
	if changed then
		self.Changed:Fire()
	end
end

-- Asks the server for something of the shop, the pass or the missions. One thing at a time:
-- until the answer arrives, it does nothing.
function ProfileController.Request(self: any, action: string, ...: any)
	if self.Busy or not self.Arrived then
		return
	end
	self.Busy, busyTime = true, ANSWER_SECONDS
	self.Asked = { ... }
	self.Changed:Fire()
	Shared.Remotes.Trade:FireServer(action, ...)
end

local function stopWaiting()
	if ProfileController.Busy then
		ProfileController.Busy = false
		ProfileController.Changed:Fire()
	end
end

function ProfileController.Init(_self: any)
	onWorldEvent("Profile", onProfile)
	onWorldEvent("Reward", function(reward: Reward)
		if not UNASKED[reward.Source] then
			stopWaiting()
		end
		ProfileController.Rewarded:Fire(reward)
	end)
	onWorldEvent("Refused", function(answer: { Source: string, Reason: string })
		stopWaiting()
		ProfileController.Refused:Fire(answer.Source, answer.Reason)
	end)
	onWorldEvent("Records", function(records: Records)
		ProfileController.Records = records
		ProfileController.RecordsChanged:Fire()
	end)
end

function ProfileController.Update(self: any, dt: number)
	if self.Busy then
		busyTime -= dt
		if busyTime <= 0 then
			stopWaiting()
		end
	end
	if next(waiting) == nil then
		return
	end
	sendTime -= dt
	if sendTime <= 0 then
		for name, value in waiting do
			Shared.Remotes.SaveChoice:FireServer(name, value)
		end
		table.clear(waiting)
	end
end

return ProfileController
