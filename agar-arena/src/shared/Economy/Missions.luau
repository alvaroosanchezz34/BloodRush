--!strict
--[[
	Missions
	Which missions there are each day and each week. As with the offers, it depends only on
	the date.
]]

local Config = require(script.Parent.Parent.Config)
local MissionsConfig = require(script.Parent.Parent.Config.Missions)
local Calendar = require(script.Parent.Calendar)
local Dice = require(script.Parent.Dice)

export type Mission = {
	Stat: string, -- of the lives of the player
	Goal: number,
	Points: number, -- for the pass
	Sparks: number,
}

local SEED: { [string]: number } = { Day = 11, Week = 12 }

local Missions = {
	PERIODS = table.freeze({ "Day", "Week" }),
}

-- The missions of a day or of a week, given by its number (see Calendar).
function Missions.at(period: Calendar.Period, number: number): { Mission }
	local group: MissionsConfig.Group = (Config.Missions :: any)[period]
	local order = Dice.shuffle(#group.Kinds, SEED[period], number)
	local missions: { Mission } = {}
	for index = 1, group.Count do
		local kind = group.Kinds[order[index]]
		missions[index] = {
			Stat = kind.Stat,
			Goal = kind.Goals[Dice.pick(#kind.Goals, SEED[period], number, index)],
			Points = group.Points,
			Sparks = group.Sparks,
		}
	end
	return missions
end

return Missions
