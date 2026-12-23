--!strict
--[[
	Choices
	What the server tells a client about its own player, and what that player can choose:
	how their cells look and the settings. The client uses it to show the options and the
	server to refuse the ones that are not valid.
]]

local Config = require(script.Parent.Parent.Config)
local Calendar = require(script.Parent.Parent.Economy.Calendar)
local Items = require(script.Parent.Items)

-- The Id of a cosmetic of each kind (see Items). "" is none; for the paint, that the server
-- chooses one.
export type Look = { Skin: string, Paint: string, Hat: string, Trail: string, Burst: string }

-- The same, by position in the list of its kind. 0 is none.
export type Outfit = { Skin: number, Paint: number, Hat: number, Trail: number, Burst: number }

-- What is known in an arena about each one of those who are there.
export type Contender = {
	Owner: number, -- see CellId
	UserId: number, -- 0 for the wild cells
	Name: string,
	Arena: number, -- position in Config.Modes
	Team: number, -- 0 when there are no teams
	Party: number, -- of its group; 0 without any
	Outfit: Outfit,
}

export type Names = { [string]: boolean }

-- What is counted again each day, each week and each month. Period is its number (see
-- Calendar): when it is not the current one, everything starts over.
export type Term = {
	Period: number,
	Counts: { [string]: number }, -- statistics of the lives, for the missions
	Done: Names, -- missions, by position
	Bought: Names, -- offers, by position
	-- Of the month, tiers of the pass (see Pass.key); of the week, goals of the cup, by position.
	Claimed: Names,
	-- Only of the month: the pass.
	Points: number,
	Premium: boolean,
	-- Only of the week: what the lives that count for the cup are worth (see Cup).
	Best: { number },
}

export type Profile = {
	Saved: boolean, -- false when the progress cannot be read or written right now
	Experience: number,
	BestMass: number,
	Absorbed: number,
	KingSeconds: number,
	Lives: number,
	Wins: number, -- rounds as the last cell
	TeamWins: number,

	Sparks: number,
	Stock: { [string]: number }, -- chests and tickets that have not been used
	Owned: Names, -- cosmetics that have been given; see Items.isOwned for the others
	Luck: { number }, -- see Loot
	Gift: { Day: number, Step: number }, -- the last one that was taken
	Day: Term,
	Week: Term,
	Month: Term,
	Friends: number, -- that are in this server

	Look: Look,
	Settings: { [string]: number },
}

local Choices = {}

function Choices.defaultSettings(): { [string]: number }
	local settings = {}
	for _, setting in Config.Settings do
		settings[setting.Name] = setting.Default
	end
	return settings
end

function Choices.defaultLook(): Look
	return { Skin = Config.Skins[1].Id, Paint = "", Hat = "", Trail = "", Burst = "" }
end

function Choices.newTerm(period: number): Term
	return {
		Period = period,
		Counts = {},
		Done = {},
		Bought = {},
		Claimed = {},
		Points = 0,
		Premium = false,
		Best = {},
	}
end

-- What has been done in the current day, week or month.
function Choices.term(profile: Profile, kind: Calendar.Period, now: number): Term
	local term: Term = (profile :: any)[kind]
	local period = Calendar.period(kind, now)
	return if term.Period == period then term else Choices.newTerm(period)
end

-- `paint` is the one for whoever has not chosen any.
function Choices.outfit(look: Look, paint: number): Outfit
	local outfit = { Skin = 1, Paint = paint, Hat = 0, Trail = 0, Burst = 0 }
	for _, kind in Items.KINDS do
		local item = Items.find((look :: any)[kind])
		if item and item.Kind == kind then
			outfit[kind] = item.Index
		end
	end
	return outfit :: Outfit
end

local function isWhole(value: unknown, low: number, high: number): boolean
	return type(value) == "number" and value % 1 == 0 and value >= low and value <= high
end

-- True when `name`, which is a kind of cosmetic or a setting, can be set to `value`.
function Choices.isValid(name: unknown, value: unknown, profile: Profile): boolean
	if type(name) == "string" and table.find(Items.KINDS, name) then
		if value == "" then
			return name ~= "Skin"
		end
		local item = if type(value) == "string" then Items.find(value) else nil
		return item ~= nil and item.Kind == name and Items.isOwned(item, profile)
	end
	for _, setting in Config.Settings do
		if setting.Name == name then
			return isWhole(value, setting.Min, setting.Max)
		end
	end
	return false
end

return Choices
