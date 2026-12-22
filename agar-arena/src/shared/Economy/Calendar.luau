--!strict
--[[
	Calendar
	Days, weeks and months, as numbers that go up by one: what changes with time (offers,
	missions, gifts and the season of the pass) depends only on them, so the server and its
	clients agree without telling each other. Everything is UTC, in seconds since 1970.
]]

export type Period = string -- "Day", "Week" or "Month"

local DAY_SECONDS = 86400

local Calendar = {
	PERIODS = table.freeze({ "Day", "Week", "Month" }),
}

local function dayOf(now: number): number
	return math.floor(now / DAY_SECONDS)
end

-- Weeks start on Monday, and the day 0 was a Thursday.
local function weekOf(day: number): number
	return math.floor((day + 3) / 7)
end

-- Months since the year 0. It counts years from March, so that the day that is sometimes
-- added is the last one of the year.
local function monthOf(day: number): number
	local days = day + 719468 -- since the 1st of March of the year 0
	local era = math.floor(days / 146097) -- the calendar repeats itself every 400 years
	local dayOfEra = days - era * 146097
	local leaps = math.floor(dayOfEra / 1460) - math.floor(dayOfEra / 36524) + math.floor(dayOfEra / 146096)
	local yearOfEra = math.floor((dayOfEra - leaps) / 365)
	local dayOfYear = dayOfEra - (365 * yearOfEra + math.floor(yearOfEra / 4) - math.floor(yearOfEra / 100))
	local fromMarch = math.floor((5 * dayOfYear + 2) / 153)
	return (era * 400 + yearOfEra) * 12 + fromMarch + 2
end

-- First day of a month, given as in monthOf.
local function firstDay(month: number): number
	local shifted = month - 2 -- since March
	local year = math.floor(shifted / 12)
	local era = math.floor(year / 400)
	local yearOfEra = year - era * 400
	local dayOfYear = math.floor((153 * (shifted - year * 12) + 2) / 5)
	local dayOfEra = yearOfEra * 365 + math.floor(yearOfEra / 4) - math.floor(yearOfEra / 100) + dayOfYear
	return era * 146097 + dayOfEra - 719468
end

-- The number of the day, the week or the month in which `now` is.
function Calendar.period(kind: Period, now: number): number
	local day = dayOf(now)
	return if kind == "Day" then day elseif kind == "Week" then weekOf(day) else monthOf(day)
end

-- When the current one ends.
function Calendar.endOf(kind: Period, now: number): number
	local day = dayOf(now)
	local following = if kind == "Day"
		then day + 1
		elseif kind == "Week" then (weekOf(day) + 1) * 7 - 3
		else firstDay(monthOf(day) + 1)
	return following * DAY_SECONDS
end

function Calendar.isWeekend(now: number): boolean
	return (dayOf(now) + 3) % 7 >= 5
end

return Calendar
