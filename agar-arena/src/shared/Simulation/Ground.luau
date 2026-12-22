--!strict
--[[
	Ground
	The arena where a game takes place: the rules of its mode and how far its border is on
	every tick. The server and its clients have the same one, so they always agree about it.

	Everything here depends only on the tick. The one thing that has to be told is when the
	border starts to close in, for the modes in which it does.
]]

local Config = require(script.Parent.Parent.Config)
local Modes = require(script.Parent.Parent.Config.Modes)

local TICK_RATE = Config.Net.TickRate

local Ground = {}
Ground.__index = Ground

export type Ground = typeof(setmetatable(
	{} :: {
		Mode: number, -- position in Config.Modes
		Rules: Modes.Mode,
		CloseTick: number, -- when the border starts to move; math.huge while it does not
	},
	Ground
))

function Ground.new(mode: number): Ground
	return setmetatable({ Mode = mode, Rules = Config.Modes[mode], CloseTick = math.huge }, Ground)
end

-- Distance from the centre to the border on a tick, which can be between two of them.
function Ground.RadiusAt(self: Ground, tick: number): number
	local rules = self.Rules
	local closing = if rules.Round then rules.Round.Closing else nil
	if closing == nil or tick <= self.CloseTick then
		return rules.Radius
	end
	local progress = math.min((tick - self.CloseTick) / (closing.Seconds * TICK_RATE), 1)
	return rules.Radius + (closing.Radius - rules.Radius) * progress
end

return Ground
