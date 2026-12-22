--!strict
--[[
	Wear
	The colours with which the cells of somebody are drawn, from what they wear and from
	their team. In the modes with teams everybody has the colour of their own; the skins that
	have colours of their own keep them, and show the team around the edge.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Figure = require(Shared.Config.Figure)
local Choices = require(Shared.Progress.Choices)

local tone = require(script.Parent.tone)

local THEME = Config.Theme
local STYLE = THEME.CellStyle

export type Colors = {
	Body: Color3,
	Rim: Color3, -- of the membrane
	Core: Color3, -- of the nucleus
	Glow: Color3, -- around the cell; also the one that stands for it in lists and maps
	Cycle: { Color3 }?, -- through which the body goes
	CycleSeconds: number,
}

local Wear = {}

local function lightness(color: Color3): number
	return 0.3 * color.R + 0.59 * color.G + 0.11 * color.B
end

-- `team` is 0 when there are none.
function Wear.colors(outfit: Choices.Outfit, team: number): Colors
	local skin, paint = Config.Skins[outfit.Skin], Config.Paints[outfit.Paint]
	local ofTeam: Color3? = THEME.Teams[team]
	local body: Color3 = skin.Body or ofTeam or paint.Color
	local shade = tone(body, -STYLE.MembraneShade)
	if ofTeam then
		return {
			Body = body,
			Rim = if skin.Body then ofTeam else shade,
			Core = tone(body, STYLE.CoreTint),
			Glow = ofTeam,
			Cycle = nil,
			CycleSeconds = 0,
		}
	end
	local rim: Color3 = skin.Rim or shade
	local core = tone(body, STYLE.CoreTint)
	if skin.Body == nil then
		rim = paint.Rim or shade
		core = paint.Core or core
	end
	return {
		Body = body,
		Rim = rim,
		Core = core,
		-- Dark cells with a bright edge glow like the edge.
		Glow = if lightness(rim) > lightness(body) then rim else body,
		Cycle = if skin.Body == nil then paint.Cycle :: any else nil,
		CycleSeconds = paint.CycleSeconds,
	}
end

-- The colour that stands for somebody.
function Wear.tint(contender: Choices.Contender): Color3
	return Wear.colors(contender.Outfit, contender.Team).Glow
end

-- The colour of the body at a moment, in seconds.
function Wear.at(colors: Colors, time: number): Color3
	local cycle = colors.Cycle
	if cycle == nil then
		return colors.Body
	end
	local position = time / colors.CycleSeconds % 1 * #cycle
	local index = math.floor(position)
	return cycle[index % #cycle + 1]:Lerp(cycle[(index + 1) % #cycle + 1], position - index)
end

-- The colour of a piece that is drawn over `base`.
function Wear.ink(shape: Figure.Shape, base: Color3): Color3
	return shape.Color or tone(base, shape.Tone)
end

return Wear
