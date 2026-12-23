--!strict
--[[
	Cup
	The rules of the weekly cup (Config.Cup): what each life is worth, which ones count, who
	is in which place and what each place wins. The server and its clients use the same ones,
	so a player sees where they are as soon as a life ends.
]]

local Config = require(script.Parent.Parent.Config)
local Goods = require(script.Parent.Parent.Config.Goods)
local Items = require(script.Parent.Parent.Progress.Items)
local Levels = require(script.Parent.Parent.Progress.Levels)

local CUP = Config.Cup

-- Somebody in the list of a week.
export type Entry = { UserId: number, Name: string, Points: number }

-- What the clients know about the cup (see CupService).
export type State = {
	Available: boolean, -- false when the list cannot be read
	Counts: boolean, -- false in a private server: nothing of what happens there does
	Week: number, -- see Calendar
	List: { Entry }, -- from the first one to the last one
	Winners: { Entry }, -- the first ones of the week before, once it is decided
}

local Cup = {}

-- Points of a life. Nothing of it depends on the friends nor on the day of the week.
function Cup.worth(life: Levels.Life): number
	local worth = Levels.worth(life, 0) * Config.Modes[life.Mode].Cup
	return math.floor(if worth > CUP.Full then math.sqrt(worth * CUP.Full) else worth)
end

-- The lives that count out of two lists of them, from the best one to the worst.
function Cup.best(lives: { number }, more: { number }): { number }
	local all = table.move(more, 1, #more, #lives + 1, table.clone(lives))
	table.sort(all, function(a: number, b: number)
		return a > b
	end)
	for index = #all, CUP.Lives + 1, -1 do
		all[index] = nil
	end
	return all
end

-- What the lives that count add up to.
function Cup.points(lives: { number }): number
	local points = 0
	for _, worth in lives do
		points += worth
	end
	return points
end

-- The place that corresponds to somebody with those points, or nil when they would not be
-- in the list. Those who have the same points share the best place.
function Cup.place(list: { Entry }, userId: number, points: number): number?
	local place = 1
	for _, entry in list do
		if entry.UserId ~= userId and entry.Points > points then
			place += 1
		end
	end
	return if points >= CUP.MinPoints and place <= CUP.Places then place else nil
end

-- The list with the points that a player has now: it takes some minutes for them to get to
-- the one of all the servers.
function Cup.with(list: { Entry }, own: Entry): { Entry }
	local all: { Entry } = {}
	local points = own.Points
	for _, entry in list do
		if entry.UserId == own.UserId then
			points = math.max(points, entry.Points)
		else
			table.insert(all, entry)
		end
	end
	if points >= CUP.MinPoints then
		local index = 1
		while all[index] and all[index].Points >= points do
			index += 1
		end
		table.insert(all, index, { UserId = own.UserId, Name = own.Name, Points = points })
	end
	for index = #all, CUP.Places + 1, -1 do
		all[index] = nil
	end
	return all
end

-- The place of somebody in a list that is not going to change, or nil when they are not in it.
function Cup.finalPlace(list: { Entry }, userId: number): number?
	for _, entry in list do
		if entry.UserId == userId then
			return Cup.place(list, userId, entry.Points)
		end
	end
	return nil
end

-- How many more points are needed to be in a list that does not have the player.
function Cup.missing(list: { Entry }, points: number): number
	local last = list[CUP.Places]
	return (if last then math.max(last.Points, CUP.MinPoints) else CUP.MinPoints) - points
end

-- What a place wins: nothing when it is too far from the first one.
function Cup.prize(place: number): { Goods.Good }
	for _, prize in CUP.Prizes do
		if place <= prize.Place then
			local goods = table.clone(prize.Goods)
			for _, item in Items.from("Cup") do
				if place <= item.Unlock.Value then
					table.insert(goods, Goods.item(item.Id))
				end
			end
			return goods
		end
	end
	return {}
end

return Cup
