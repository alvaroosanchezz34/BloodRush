--!strict
--[[
	ArenaWorld
	The authoritative state of the arena: every cell and every pellet as plain numbers,
	advanced one fixed tick at a time. It knows nothing about players, remotes or
	instances, which keeps it cheap (no physics, nothing replicated by the engine) and
	testable outside Roblox.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local FoodCodec = require(Shared.Net.FoodCodec)
local CellMath = require(Shared.Simulation.CellMath)
local CellMotion = require(Shared.Simulation.CellMotion)
local FoodField = require(Shared.Simulation.FoodField)
local Pellets = require(Shared.Simulation.Pellets)

local SpawnPlanner = require(script.Parent.SpawnPlanner)

local MAX_ID = 65535 -- ids travel as 16-bit integers
local MAX_MASS = Config.Cell.MaxMass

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
		Food: FoodField.FoodField,
		_random: () -> number,
		_lastId: number,
		_byId: { [number]: Cell },
		_bites: { FoodCodec.Bite }, -- since TakeBites was last called
	},
	ArenaWorld
))

local covered: { number } = {} -- pellets under a cell; reused in every search

-- `random` returns a number from 0 to 1.
function ArenaWorld.new(random: () -> number): ArenaWorld
	local food = FoodField.new()
	for pellet = 1, Config.Food.Count do
		food:Place(pellet, SpawnPlanner.forPellet(food, random))
	end
	return setmetatable({
		Tick = 0,
		Cells = {},
		Food = food,
		_random = random,
		_lastId = 0,
		_byId = {},
		_bites = {},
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

-- Gives the cell the pellets whose centre is under it. They appear again somewhere else.
function ArenaWorld._feed(self: ArenaWorld, cell: Cell)
	local food = self.Food
	for index = 1, food:Find(cell.X, cell.Z, CellMath.radius(cell.Mass), covered) do
		local pellet = covered[index]
		cell.Mass = math.min(cell.Mass + Pellets.mass(pellet), MAX_MASS)
		food:Remove(pellet)
		local x, z = SpawnPlanner.forPellet(food, self._random)
		food:Place(pellet, x, z)
		table.insert(self._bites, { Pellet = pellet, CellId = cell.Id, X = x, Z = z })
	end
end

function ArenaWorld.Step(self: ArenaWorld, dt: number)
	self.Tick += 1
	local cells = self.Cells
	for turn = 1, #cells do
		-- A different cell goes first on every tick, so that nobody has priority over a
		-- pellet that two of them reach at once.
		local cell = cells[(self.Tick + turn) % #cells + 1]
		self:_feed(cell)
		CellMotion.step(cell, cell.InputX, cell.InputZ, dt)
	end
end

-- The pellets eaten since the last call, in order.
function ArenaWorld.TakeBites(self: ArenaWorld): { FoodCodec.Bite }
	local bites = self._bites
	self._bites = {}
	return bites
end

return ArenaWorld
