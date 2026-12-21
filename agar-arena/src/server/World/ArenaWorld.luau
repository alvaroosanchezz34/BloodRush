--!strict
--[[
	ArenaWorld
	The authoritative state of the arena: every cell as plain numbers, advanced one fixed
	tick at a time. It knows nothing about players, remotes or instances, which keeps it
	cheap (no physics, nothing replicated by the engine) and testable outside Roblox.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local CellMotion = require(ReplicatedStorage.Shared.Simulation.CellMotion)

local MAX_ID = 65535 -- ids travel as 16-bit integers

export type Cell = CellMotion.Motion & {
	Id: number,
	OwnerId: number,
	InputX: number, -- direction applied on every tick until it is replaced
	InputZ: number,
}

local ArenaWorld = {}
ArenaWorld.__index = ArenaWorld

export type ArenaWorld = typeof(setmetatable(
	{} :: {
		Tick: number,
		Cells: { Cell },
		_lastId: number,
		_byId: { [number]: Cell },
	},
	ArenaWorld
))

function ArenaWorld.new(): ArenaWorld
	return setmetatable({
		Tick = 0,
		Cells = {},
		_lastId = 0,
		_byId = {},
	}, ArenaWorld)
end

function ArenaWorld.AddCell(self: ArenaWorld, ownerId: number, x: number, z: number, mass: number): Cell
	local id = self._lastId
	repeat
		id = id % MAX_ID + 1
	until self._byId[id] == nil
	self._lastId = id

	local cell: Cell = {
		Id = id,
		OwnerId = ownerId,
		Mass = mass,
		X = x,
		Z = z,
		VX = 0,
		VZ = 0,
		InputX = 0,
		InputZ = 0,
	}
	CellMotion.confine(cell)
	self._byId[id] = cell
	table.insert(self.Cells, cell)
	return cell
end

function ArenaWorld.RemoveCell(self: ArenaWorld, cell: Cell)
	local index = table.find(self.Cells, cell)
	if index then
		table.remove(self.Cells, index)
		self._byId[cell.Id] = nil
	end
end

function ArenaWorld.Step(self: ArenaWorld, dt: number)
	self.Tick += 1
	for _, cell in self.Cells do
		CellMotion.step(cell, cell.InputX, cell.InputZ, dt)
	end
end

return ArenaWorld
