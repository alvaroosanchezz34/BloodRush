--!strict
--[[
	Config.Missions
	Goals for the day and for the week (UTC), the same for everybody. Each one is about
	something that a life already counts (see Levels.Life), so there is nothing to activate:
	they advance when a life ends, and what they give arrives on its own.
]]

export type Kind = {
	Stat: string,
	Goals: { number }, -- one of them each time
}

export type Group = {
	Count: number, -- how many there are at once, all of them different
	Points: number, -- for the pass
	Sparks: number,
	Kinds: { Kind },
}

local DAY: Group = {
	Count = 3,
	Points = 150,
	Sparks = 40,
	Kinds = {
		{ Stat = "Pellets", Goals = { 300, 450, 600 } },
		{ Stat = "Absorbed", Goals = { 8, 12, 16 } },
		{ Stat = "Seconds", Goals = { 600, 900 } },
		{ Stat = "BestMass", Goals = { 400, 600, 900 } }, -- in a single life
		{ Stat = "KingSeconds", Goals = { 40, 60 } },
		{ Stat = "Rounds", Goals = { 2, 3 } },
	},
}

local WEEK: Group = {
	Count = 3,
	Points = 600,
	Sparks = 150,
	Kinds = {
		{ Stat = "Pellets", Goals = { 2500, 3500 } },
		{ Stat = "Absorbed", Goals = { 60, 90 } },
		{ Stat = "Seconds", Goals = { 3600, 5400 } },
		{ Stat = "BestMass", Goals = { 1500, 2000 } },
		{ Stat = "KingSeconds", Goals = { 240, 420 } },
		{ Stat = "Rounds", Goals = { 8, 12 } },
		{ Stat = "Wins", Goals = { 1, 2 } },
	},
}

return { Day = DAY, Week = WEEK }
