--!strict
--[[
	Profile
	The progress of one player, as plain data and without data stores.

	What is saved is never overwritten with a copy: every save only adds what has changed
	since the last one. Therefore nothing is lost when two servers save the same player at
	once, when the data could not be read on arrival or when a save has to be repeated.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Choices = require(Shared.Progress.Choices)
local Levels = require(Shared.Progress.Levels)

local VERSION = 1

-- What adds up from one life to another.
local COUNTERS = { "Experience", "Lives", "Absorbed", "Pellets", "Seconds", "KingSeconds" }

-- The same shape is used for what is stored and for what has changed; everything is optional.
export type Data = { [string]: any }

local Profile = {}
Profile.__index = Profile

export type Profile = typeof(setmetatable(
	{} :: {
		_stored: Data, -- what the data store had the last time that it was read or written
		_saving: Data, -- on its way to the data store
		_changes: Data, -- not saved yet
	},
	Profile
))

local function amount(value: unknown): number
	-- The first comparison is false only for NaN.
	return if type(value) == "number" and value == value and value > 0 then value else 0
end

-- Keeps only what has the right shape. `raw` comes from the data store: it can be nil, or
-- have been written by another version.
function Profile.read(raw: any): Data
	local data: Data = { Settings = {} }
	if type(raw) ~= "table" then
		return data
	end
	for _, name in COUNTERS do
		data[name] = amount(raw[name])
	end
	data.BestMass = amount(raw.BestMass)
	data.Skin = if type(raw.Skin) == "string" and Choices.skinIndex(raw.Skin) then raw.Skin else nil
	if type(raw.Color) == "number" and Config.Theme.Cells[raw.Color] then
		data.Color = raw.Color
	end
	local settings = if type(raw.Settings) == "table" then raw.Settings else {}
	for _, setting in Config.Settings do
		local value = settings[setting.Name]
		if type(value) == "number" and value >= setting.Min and value <= setting.Max then
			data.Settings[setting.Name] = value
		end
	end
	return data
end

-- Returns `data` with some changes on top of it. Both can be sets of changes too.
function Profile.merge(data: Data, changes: Data): Data
	local merged: Data = { Version = VERSION, Settings = table.clone(data.Settings or {}) }
	for _, name in COUNTERS do
		merged[name] = (data[name] or 0) + (changes[name] or 0)
	end
	merged.BestMass = math.max(data.BestMass or 0, changes.BestMass or 0)
	merged.Skin = changes.Skin or data.Skin
	merged.Color = changes.Color or data.Color
	for name, value in changes.Settings or {} do
		merged.Settings[name] = value
	end
	return merged
end

function Profile.new(): Profile
	return setmetatable({ _stored = Profile.read(nil), _saving = {}, _changes = {} }, Profile)
end

-- Takes what the data store has. What is not saved yet stays on top of it.
function Profile.Load(self: Profile, raw: any)
	self._stored = Profile.read(raw)
end

-- Everything together, as the client needs it.
function Profile.View(self: Profile, saved: boolean): Choices.Profile
	local data = Profile.merge(Profile.merge(self._stored, self._saving), self._changes)
	local settings = Choices.defaultSettings()
	for name, value in data.Settings do
		settings[name] = value
	end
	return {
		Saved = saved,
		Experience = data.Experience,
		BestMass = data.BestMass,
		Absorbed = data.Absorbed,
		KingSeconds = data.KingSeconds,
		Lives = data.Lives,
		Skin = data.Skin or Config.Skins[1].Id,
		Color = data.Color or 0,
		Settings = settings,
	}
end

-- Adds a life. Returns the experience earned and whether it set a new personal best.
function Profile.AddLife(self: Profile, life: Levels.Life): (number, boolean)
	local earned = Levels.worth(life)
	local best = self:View(true).BestMass
	self._changes = Profile.merge(self._changes, {
		Experience = earned,
		Lives = 1,
		Absorbed = life.Players + life.Wild,
		Pellets = life.Pellets,
		Seconds = math.round(life.Seconds),
		KingSeconds = life.KingSeconds,
		BestMass = math.round(life.BestMass),
	})
	return earned, math.round(life.BestMass) > best and best > 0
end

-- Changes a skin, a colour or a setting. Returns false when that is not allowed.
function Profile.Choose(self: Profile, name: unknown, value: unknown): boolean
	if not Choices.isValid(name, value, self:View(true)) then
		return false
	end
	local choice: Data = if name == "Skin" or name == "Color"
		then { [name :: string] = value }
		else { Settings = { [name :: string] = value } }
	self._changes = Profile.merge(self._changes, choice)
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
	else
		self._changes = Profile.merge(self._saving, self._changes)
	end
	self._saving = {}
end

return Profile
