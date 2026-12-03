--!strict
--[[
	StyleMeter
	Pure Style Rank model (no instances). ScoreService owns one per player; specs drive
	it with an explicit clock.

	  local meter = StyleMeter.new(StyleConfig)
	  StyleMeter.award(meter, "Kill", now)  -> points added to the meter (after repetition)
	  StyleMeter.damage(meter, healthLost)
	  StyleMeter.step(meter, dt, now)       -> decay + rank resolution
	  StyleMeter.rank(meter)                -> current rank config

	Rules (StyleConfig): repeated events inside Repetition.Window give diminishing points;
	the meter decays at the current rank's DecayPerSecond; damage removes
	DamagePenaltyPerHealth per health point; a rank rises immediately but only drops
	after it has been held for RankDropGrace; score = points * rank ScoreMultiplier.
]]

local Types = require(script.Parent.Parent.Types.Types)

export type Config = {
	MaxMeter: number,
	DamagePenaltyPerHealth: number,
	Repetition: { Window: number, Multipliers: { number } },
	RankDropGrace: number,
	Ranks: { Types.StyleRank },
	Events: { [string]: Types.StyleEvent },
}

export type Meter = {
	Config: Config,
	Value: number,
	Score: number,
	RankIndex: number,
	RankSince: number,
	History: { [string]: { number } }, -- event -> award times inside the window
}

local StyleMeter = {}

function StyleMeter.new(config: Config): Meter
	return {
		Config = config,
		Value = 0,
		Score = 0,
		RankIndex = 1,
		RankSince = 0,
		History = {},
	}
end

local function rankForValue(config: Config, value: number): number
	local index = 1
	for i, rank in config.Ranks do
		if value >= rank.Threshold then
			index = i
		end
	end
	return index
end

local function resolveRank(meter: Meter, now: number)
	local target = rankForValue(meter.Config, meter.Value)
	local rises = target > meter.RankIndex
	local drops = target < meter.RankIndex and now - meter.RankSince >= meter.Config.RankDropGrace
	if rises or drops then
		meter.RankIndex = target
		meter.RankSince = now
	end
end

function StyleMeter.rank(meter: Meter): Types.StyleRank
	return meter.Config.Ranks[meter.RankIndex]
end

-- Returns the points added to the meter (0 for unknown events).
function StyleMeter.award(meter: Meter, eventName: string, now: number): number
	local config = meter.Config
	local event = config.Events[eventName]
	if event == nil then
		return 0
	end
	local history = meter.History[eventName]
	if history == nil then
		history = {}
		meter.History[eventName] = history
	end
	for index = #history, 1, -1 do
		if now - history[index] > config.Repetition.Window then
			table.remove(history, index)
		end
	end
	local multipliers = config.Repetition.Multipliers
	local multiplier = multipliers[math.min(#history + 1, #multipliers)]
	table.insert(history, now)

	local points = event.Points * multiplier
	meter.Score += points * StyleMeter.rank(meter).ScoreMultiplier
	meter.Value = math.min(config.MaxMeter, meter.Value + points)
	resolveRank(meter, now)
	return points
end

function StyleMeter.damage(meter: Meter, healthLost: number)
	if healthLost > 0 then
		meter.Value = math.max(0, meter.Value - healthLost * meter.Config.DamagePenaltyPerHealth)
	end
end

function StyleMeter.step(meter: Meter, dt: number, now: number)
	meter.Value = math.max(0, meter.Value - StyleMeter.rank(meter).DecayPerSecond * dt)
	resolveRank(meter, now)
end

function StyleMeter.reset(meter: Meter)
	meter.Value = 0
	meter.RankIndex = 1
	meter.RankSince = 0
	table.clear(meter.History)
end

return StyleMeter
