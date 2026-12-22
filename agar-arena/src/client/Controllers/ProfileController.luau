--!strict
--[[
	ProfileController
	The progress and the choices of this player. A choice is applied at once and sent to
	the server, which has the last word: if it does not accept it, its answer undoes it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Choices = require(Shared.Progress.Choices)
local Levels = require(Shared.Progress.Levels)
local Signal = require(Shared.Util.Signal)

local onWorldEvent = require(script.Parent.Parent.Netcode.onWorldEvent)

-- A slider changes many times in a moment: only its last value is sent.
local SEND_SECONDS = 0.3

export type Records = {
	Available: boolean,
	List: { { Name: string, Mass: number } },
}

local waiting: { [string]: any } = {} -- choices that have not been sent
local sendTime = 0 -- seconds until they are sent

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
		Skin = Config.Skins[1].Id,
		Color = 0,
		Settings = Choices.defaultSettings(),
	} :: Choices.Profile,
	Records = { Available = false, List = {} } :: Records,
	Changed = Signal.new(), -- something in Profile has a new value
	LevelUp = Signal.new(), -- (level)
	SkinUnlocked = Signal.new(), -- (index in Config.Skins)
	RecordsChanged = Signal.new(),
}

local function onProfile(profile: Choices.Profile)
	local before = ProfileController.Profile
	local isFirst = not ProfileController.Arrived
	ProfileController.Arrived = true
	ProfileController.Profile = profile
	-- What was chosen while this answer was on its way is still valid.
	for name, value in waiting do
		ProfileController:_apply(name, value)
	end
	ProfileController.Changed:Fire()
	if isFirst then
		return
	end
	local level = Levels.of(profile.Experience)
	if level > Levels.of(before.Experience) then
		ProfileController.LevelUp:Fire(level)
	end
	for index in Config.Skins do
		if Choices.isUnlocked(index, profile) and not Choices.isUnlocked(index, before) then
			ProfileController.SkinUnlocked:Fire(index)
		end
	end
end

function ProfileController._apply(self: any, name: string, value: any)
	local profile = self.Profile
	if name == "Skin" or name == "Color" then
		profile[name] = value
	else
		profile.Settings[name] = value
	end
end

-- Changes the skin, the colour or a setting, if it is allowed.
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

function ProfileController.Init(_self: any)
	onWorldEvent("Profile", onProfile)
	onWorldEvent("Records", function(records: Records)
		ProfileController.Records = records
		ProfileController.RecordsChanged:Fire()
	end)
end

function ProfileController.Update(_self: any, dt: number)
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
