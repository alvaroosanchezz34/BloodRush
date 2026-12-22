--!strict
--[[
	Choices
	What a player can choose: skin, colour and settings. The client uses it to show the
	options and the server to refuse the ones that are not valid.
]]

local Config = require(script.Parent.Parent.Config)
local Levels = require(script.Parent.Levels)

-- What the server tells a client about its own player.
export type Profile = {
	Saved: boolean, -- false when the progress cannot be read or written right now
	Experience: number,
	BestMass: number,
	Absorbed: number,
	KingSeconds: number,
	Lives: number,
	Skin: string,
	Color: number, -- position in Theme.Cells; 0 lets the server choose
	Settings: { [string]: number },
}

local Choices = {}

local skinIndexes: { [string]: number } = {}
for index, skin in Config.Skins do
	skinIndexes[skin.Id] = index
end

-- Position of a skin in Config.Skins, or nil when there is none with that name.
function Choices.skinIndex(id: string): number?
	return skinIndexes[id]
end

function Choices.isUnlocked(index: number, profile: Profile): boolean
	local unlock = Config.Skins[index].Unlock
	if unlock.Kind == "Level" then
		return Levels.of(profile.Experience) >= unlock.Value
	end
	return (profile :: any)[unlock.Kind] >= unlock.Value
end

function Choices.defaultSettings(): { [string]: number }
	local settings = {}
	for _, setting in Config.Settings do
		settings[setting.Name] = setting.Default
	end
	return settings
end

local function isWhole(value: unknown, low: number, high: number): boolean
	return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end

-- True when `name` can be set to `value` by the owner of the profile.
function Choices.isValid(name: unknown, value: unknown, profile: Profile): boolean
	if name == "Skin" then
		local index = if type(value) == "string" then skinIndexes[value] else nil
		return index ~= nil and Choices.isUnlocked(index, profile)
	elseif name == "Color" then
		return isWhole(value, 0, #Config.Theme.Cells)
	end
	for _, setting in Config.Settings do
		if setting.Name == name then
			return isWhole(value, setting.Min, setting.Max)
		end
	end
	return false
end

return Choices
