--!strict
--[[
	Crystals
	Where the crystals are. They only move when somebody pushes them: then they slide for a
	moment, and where they are during that time depends only on the tick. Server and
	clients keep the same list.
]]

local Config = require(script.Parent.Parent.Config)

local CRYSTALS = Config.Hazards.Crystals

type Crystal = {
	Standing: boolean, -- false while it is broken
	FromX: number,
	FromZ: number,
	X: number, -- where it is, or where it is sliding to
	Z: number,
	PushTick: number,
}

local Crystals = {
	COUNT = CRYSTALS.Count, -- the most in any arena; the others are always broken
}
Crystals.__index = Crystals

export type Crystals = typeof(setmetatable({} :: { _list: { Crystal } }, Crystals))

function Crystals.new(): Crystals
	local list = table.create(CRYSTALS.Count) :: { Crystal }
	for index = 1, CRYSTALS.Count do
		list[index] = { Standing = false, FromX = 0, FromZ = 0, X = 0, Z = 0, PushTick = -math.huge }
	end
	return setmetatable({ _list = list }, Crystals)
end

function Crystals.IsStanding(self: Crystals, index: number): boolean
	return self._list[index].Standing
end

function Crystals.Place(self: Crystals, index: number, x: number, z: number)
	local crystal = self._list[index]
	crystal.Standing = true
	crystal.FromX, crystal.FromZ = x, z
	crystal.X, crystal.Z = x, z
	crystal.PushTick = -math.huge
end

function Crystals.Break(self: Crystals, index: number)
	self._list[index].Standing = false
end

function Crystals.Clear(self: Crystals)
	for index = 1, CRYSTALS.Count do
		self:Break(index)
	end
end

-- Where a crystal is on a tick, which can be between two of them.
function Crystals.At(self: Crystals, index: number, tick: number): (number, number)
	local crystal = self._list[index]
	local rest = 1 - math.clamp((tick - crystal.PushTick) / CRYSTALS.PushTicks, 0, 1)
	local progress = 1 - rest * rest
	return crystal.FromX + (crystal.X - crystal.FromX) * progress,
		crystal.FromZ + (crystal.Z - crystal.FromZ) * progress
end

-- Makes it slide from where it is on this tick to (x, z).
function Crystals.Push(self: Crystals, index: number, tick: number, x: number, z: number)
	local crystal = self._list[index]
	crystal.FromX, crystal.FromZ = self:At(index, tick)
	crystal.X, crystal.Z = x, z
	crystal.PushTick = tick
end

-- Where it will be once it stops.
function Crystals.Destination(self: Crystals, index: number): (number, number)
	local crystal = self._list[index]
	return crystal.X, crystal.Z
end

return Crystals
