--!strict
--[[
	Profile
	The progress of one player, as plain data and without data stores.

	What is saved is never overwritten with a copy: every save only adds what has changed
	since the last one. Therefore nothing is lost when two servers save the same player at
	once, when the data could not be read on arrival or when a save has to be repeated. For
	that, each field has its own way of putting two values together (see merge).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Cup = require(Shared.Economy.Cup)
local Choices = require(Shared.Progress.Choices)
local Items = require(Shared.Progress.Items)

local VERSION = 2

-- What adds up. In a set of changes they can be negative: sparks are spent.
local COUNTERS = {
	"Experience",
	"Lives",
	"Absorbed",
	"Pellets",
	"Seconds",
	"KingSeconds",
	"Rounds",
	"Wins",
	"TeamWins",
	"Sparks",
}
-- The highest one stays. LevelPaid is the last level whose prize has been given, and CupPaid
-- the last week.
local HIGHEST = { "BestMass", "LevelPaid", "CupPaid" }
-- Names that are there or not, and are never taken out.
local SETS = { "Owned", "Codes", "Receipts" }
local TERMS = { "Day", "Week", "Month" }
local TERM_SETS = { "Done", "Bought", "Claimed" }

-- The same shape is used for what is stored and for what has changed; everything is optional.
export type Data = { [string]: any }

type Test = (value: any) -> boolean

local Profile = {}
Profile.__index = Profile

export type Profile = typeof(setmetatable(
	{} :: {
		Friends: number, -- in this server; it is not saved
		-- False when the data store has not said what this player had: nothing that is given
		-- only once can be given meanwhile.
		Known: boolean,
		_stored: Data, -- what the data store had the last time that it was read or written
		_saving: Data, -- on its way to the data store
		_changes: Data, -- not saved yet
		_view: Choices.Profile?, -- until something changes
	},
	Profile
))

local function isNumber(value: any): boolean
	return type(value) == "number" and math.abs(value) < math.huge -- which is false for NaN
end

local function isTrue(value: any): boolean
	return value == true
end

local function amount(value: any): number
	return if isNumber(value) then math.max(value, 0) else 0
end

-- The entries of a table that have a name and pass the test.
local function entries(raw: any, test: Test): Data
	local kept: Data = {}
	if type(raw) == "table" then
		for name, value in raw do
			if type(name) == "string" and test(value) then
				kept[name] = value
			end
		end
	end
	return kept
end

local function readLook(raw: any): Data
	local look: Data = {}
	-- How the first version saved it.
	local source = if type(raw.Look) == "table"
		then raw.Look
		else {
			Skin = raw.Skin,
			Paint = if isNumber(raw.Color) and Config.Paints[raw.Color] then Config.Paints[raw.Color].Id else nil,
		}
	for _, kind in Items.KINDS do
		local id = source[kind]
		local item = if type(id) == "string" then Items.find(id) else nil
		if (item and item.Kind == kind) or (id == "" and kind ~= "Skin") then
			look[kind] = id
		end
	end
	return look
end

-- What the lives that count for the cup are worth.
local function readBest(raw: any): { number }
	local best: { number } = {}
	if type(raw) == "table" then
		for _, worth in raw do
			if amount(worth) > 0 then
				table.insert(best, worth)
			end
		end
	end
	return Cup.best(best, {})
end

local function readTerm(raw: any): Data?
	if type(raw) ~= "table" or not isNumber(raw.Period) then
		return nil
	end
	local term: Data = {
		Period = raw.Period,
		Counts = entries(raw.Counts, isNumber),
		Points = amount(raw.Points),
		Premium = raw.Premium == true,
		Best = readBest(raw.Best),
	}
	for _, name in TERM_SETS do
		term[name] = entries(raw[name], isTrue)
	end
	return term
end

-- Keeps only what has the right shape. `raw` comes from the data store: it can be nil, or
-- have been written by another version.
function Profile.read(raw: any): Data
	local data: Data = {}
	if type(raw) ~= "table" then
		return data
	end
	for _, name in COUNTERS do
		data[name] = amount(raw[name])
	end
	for _, name in HIGHEST do
		data[name] = amount(raw[name])
	end
	for _, name in SETS do
		data[name] = entries(raw[name], isTrue)
	end
	for _, name in TERMS do
		data[name] = readTerm(raw[name])
	end
	data.Stock = entries(raw.Stock, isNumber)
	data.Luck = entries(raw.Luck, isNumber)
	data.Look = readLook(raw)
	local gift = raw.Gift
	if type(gift) == "table" and isNumber(gift.Day) and isNumber(gift.Step) then
		data.Gift = { Day = gift.Day, Step = gift.Step }
	end
	data.Settings = {}
	local settings = if type(raw.Settings) == "table" then raw.Settings else {}
	for _, setting in Config.Settings do
		local value = settings[setting.Name]
		if isNumber(value) and value >= setting.Min and value <= setting.Max then
			data.Settings[setting.Name] = value
		end
	end
	return data
end

-- Two tables in one: what is only in one of them stays, and `join` decides about the rest.
local function combine(old: Data?, new: Data?, join: (name: string, a: any, b: any) -> any): Data
	local both: Data = if old then table.clone(old) else {}
	for name, value in (new or {}) :: Data do
		both[name] = if both[name] == nil then value else join(name, both[name], value)
	end
	return both
end

local function add(_name: string, a: number, b: number): number
	return a + b
end

local function replace(_name: string, _a: any, b: any): any
	return b
end

-- The missions count the biggest mass, and add up everything else.
local function count(name: string, a: number, b: number): number
	return if name == "BestMass" then math.max(a, b) else a + b
end

-- What a term says about a period: nothing when it is about another one.
local function termOf(term: Data?, period: number): Data
	if term and term.Period == period then
		return term
	end
	return { Period = period }
end

-- Of two different periods, only the last one matters. The result always has every field.
local function mergeTerm(old: Data?, new: Data?): Data?
	local last = if old and new and old.Period > new.Period then old else new or old
	if last == nil then
		return nil
	end
	local a, b = termOf(old, last.Period), termOf(new, last.Period)
	local term: Data = {
		Period = last.Period,
		Counts = combine(a.Counts, b.Counts, count),
		Points = (a.Points or 0) + (b.Points or 0),
		Premium = a.Premium == true or b.Premium == true,
		Best = Cup.best(a.Best or {}, b.Best or {}),
	}
	for _, name in TERM_SETS do
		term[name] = combine(a[name], b[name], replace)
	end
	return term
end

-- Returns `data` with some changes on top of it. Both can be sets of changes too.
function Profile.merge(data: Data, changes: Data): Data
	local merged: Data = { Version = VERSION }
	for _, name in COUNTERS do
		merged[name] = (data[name] or 0) + (changes[name] or 0)
	end
	for _, name in HIGHEST do
		merged[name] = math.max(data[name] or 0, changes[name] or 0)
	end
	for _, name in SETS do
		merged[name] = combine(data[name], changes[name], replace)
	end
	for _, name in TERMS do
		merged[name] = mergeTerm(data[name], changes[name])
	end
	merged.Stock = combine(data.Stock, changes.Stock, add)
	for _, name in { "Luck", "Look", "Settings" } do
		merged[name] = combine(data[name], changes[name], replace)
	end
	local old, new = data.Gift, changes.Gift
	merged.Gift = if old and new and old.Day > new.Day then old else new or old
	return merged
end

-- Whether what is stored with that name can have more inside than what this version knows.
-- What there is of a day, a week or a month that is over is not needed any more.
local function isOpen(name: string, old: any, new: any): boolean
	if type(old) ~= "table" then
		return false
	end
	return name == "Look" or name == "Settings" or (table.find(TERMS, name) ~= nil and old.Period == new.Period)
end

-- What has to be stored: what there was, with the changes on top of it. What this version
-- does not know stays as it was: after an update the old servers go on for hours, and they
-- must not erase what the new ones save.
function Profile.save(raw: any, changes: Data): Data
	local saved = Profile.merge(Profile.read(raw), changes)
	if type(raw) == "table" then
		saved.Version = math.max(amount(raw.Version), VERSION)
		for name, value in raw :: Data do
			if saved[name] == nil then
				saved[name] = value
			elseif isOpen(name, value, saved[name]) then
				saved[name] = combine(value, saved[name], replace)
			end
		end
	end
	return saved
end

function Profile.new(): Profile
	return setmetatable({
		Friends = 0,
		Known = false,
		_stored = Profile.read(nil),
		_saving = {} :: Data,
		_changes = {} :: Data,
		_view = nil :: Choices.Profile?,
	}, Profile)
end

-- Takes what the data store has. What is not saved yet stays on top of it.
function Profile.Load(self: Profile, raw: any)
	self._stored = Profile.read(raw)
	self.Known = true
	self._view = nil
end

-- Everything together.
function Profile._all(self: Profile): Data
	return Profile.merge(Profile.merge(self._stored, self._saving), self._changes)
end

-- True for something that only the server has to know: whether a code or a purchase has
-- already been used.
function Profile.Has(self: Profile, set: "Codes" | "Receipts", name: string): boolean
	return self:_all()[set][name] == true
end

function Profile.LevelPaid(self: Profile): number
	return self:_all().LevelPaid
end

function Profile.CupPaid(self: Profile): number
	return self:_all().CupPaid
end

-- The number of lives is the way to know whether somebody is new.
function Profile.IsNew(self: Profile): boolean
	local data = self:_all()
	return data.Lives == 0 and data.LevelPaid == 0
end

-- What the client needs. It is only calculated again after a change: do not write on it.
function Profile.View(self: Profile): Choices.Profile
	if self._view then
		return self._view
	end
	local data = self:_all()
	local stock = {}
	for name, number in data.Stock do
		stock[name] = math.max(number, 0)
	end
	local luck = {}
	for index in Config.Shop.Gacha.Guarantees do
		luck[index] = data.Luck[tostring(index)] or 0
	end
	local view: Choices.Profile = {
		Saved = true,
		Experience = data.Experience,
		BestMass = data.BestMass,
		Absorbed = data.Absorbed,
		KingSeconds = data.KingSeconds,
		Lives = data.Lives,
		Wins = data.Wins,
		TeamWins = data.TeamWins,
		Sparks = math.max(data.Sparks, 0),
		Stock = stock,
		Owned = data.Owned,
		Luck = luck,
		Gift = data.Gift or { Day = 0, Step = 0 },
		Day = data.Day or Choices.newTerm(0),
		Week = data.Week or Choices.newTerm(0),
		Month = data.Month or Choices.newTerm(0),
		Friends = self.Friends,
		Look = combine(Choices.defaultLook() :: any, data.Look, replace) :: any,
		Settings = combine(Choices.defaultSettings(), data.Settings, replace) :: any,
	}
	self._view = view
	return view
end

function Profile.SetFriends(self: Profile, friends: number)
	self.Friends = friends
	self._view = nil
end

-- Puts some changes on top of what there is. The rules of the game are in Economy.
function Profile.Change(self: Profile, changes: Data)
	self._changes = Profile.merge(self._changes, changes)
	self._view = nil
end

-- Changes a cosmetic or a setting. Returns false when that is not allowed.
function Profile.Choose(self: Profile, name: unknown, value: unknown): boolean
	if not Choices.isValid(name, value, self:View()) then
		return false
	end
	local choice = { [name :: string] = value }
	self:Change(if table.find(Items.KINDS, name :: string) then { Look = choice } else { Settings = choice })
	return true
end

function Profile.HasChanges(self: Profile): boolean
	return next(self._changes) ~= nil
end

-- Hands over what has to be saved. EndSave must be called afterwards.
function Profile.BeginSave(self: Profile): Data
	self._saving = self._changes
	self._changes = {}
	return self._saving
end

-- `raw` is what the data store has now. When it could not be saved, the changes wait for
-- the next time.
function Profile.EndSave(self: Profile, saved: boolean, raw: any)
	if saved then
		self._stored = Profile.read(raw)
		self.Known = true
	else
		self._changes = Profile.merge(self._saving, self._changes)
	end
	self._saving = {}
	self._view = nil
end

return Profile
