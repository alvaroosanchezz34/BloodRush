--!strict
--[[
	Pass
	The rules of the pass: which season it is, how far a number of points gets and what each
	tier gives.
]]

local Config = require(script.Parent.Parent.Config)
local Goods = require(script.Parent.Parent.Config.Goods)
local Choices = require(script.Parent.Parent.Progress.Choices)
local Calendar = require(script.Parent.Calendar)

local PASS = Config.Pass

export type Track = string -- "Free" or "Premium"

local Pass = {
	TRACKS = table.freeze({ "Free", "Premium" }),
}

-- Position in Config.Pass.Seasons of the season of a month (see Calendar).
function Pass.season(month: number): number
	return month % #PASS.Seasons + 1
end

-- Points that are given now for some experience or for a mission: at the end of the season
-- there are more.
function Pass.points(amount: number, now: number): number
	local left = Calendar.endOf("Month", now) - now
	return if left <= PASS.FinalDays * 86400 then amount * PASS.FinalBoost else amount
end

-- Tiers completed, and the points of the next one. On the last one, both are the most.
function Pass.tier(points: number): (number, number)
	local tier = math.min(math.floor(points / PASS.Points), PASS.Tiers)
	return tier, if tier == PASS.Tiers then PASS.Points else points - tier * PASS.Points
end

-- What a tier gives in a season, or nil when there is nothing on that track.
function Pass.reward(season: number, track: Track, tier: number): Goods.Good?
	local item = (PASS.Seasons[season] :: any)[track][tier]
	if item then
		return Goods.item(item)
	end
	return if track == "Free" then PASS.Free[tier] else nil
end

-- How a tier is remembered once it has been claimed.
function Pass.key(track: Track, tier: number): string
	return string.sub(track, 1, 1) .. tier
end

-- Whether somebody has every cosmetic of the premium track of a season: when it comes back,
-- there is nothing new there for them.
function Pass.isComplete(season: number, owned: Choices.Names): boolean
	for _, id in PASS.Seasons[season].Premium do
		if not owned[id] then
			return false
		end
	end
	return true
end

-- What the player has completed in a month and has not claimed yet.
function Pass.pending(term: Choices.Term): { { Key: string, Track: Track, Good: Goods.Good } }
	local season, completed = Pass.season(term.Period), Pass.tier(term.Points)
	local tracks: { Track } = if term.Premium then Pass.TRACKS else { "Free" }
	local list: { { Key: string, Track: Track, Good: Goods.Good } } = {}
	for tier = 1, completed do
		for _, track in tracks do
			local good, key = Pass.reward(season, track, tier), Pass.key(track, tier)
			if good and not term.Claimed[key] then
				table.insert(list, { Key = key, Track = track, Good = good })
			end
		end
	end
	return list
end

return Pass
