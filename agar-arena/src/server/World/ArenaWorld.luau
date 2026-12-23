--!strict
--[[
	ArenaWorld
	The authoritative state of an arena: every cell, pellet and crystal as plain numbers,
	advanced one fixed tick at a time. It decides who eats, who is absorbed and what the
	dangers do. It knows nothing about players, remotes or instances, which keeps it cheap
	(no physics, nothing replicated by the engine) and testable outside Roblox. The server
	has one for each mode (see Ground).

	Everybody in the arena is a colony: the cells of one owner, whoever controls them. The
	colonies of the same team cannot absorb each other.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local EventCodec = require(Shared.Net.EventCodec)
local Position = require(Shared.Net.Position)
local Body = require(Shared.Simulation.Body)
local CellId = require(Shared.Simulation.CellId)
local CellMath = require(Shared.Simulation.CellMath)
local Crystals = require(Shared.Simulation.Crystals)
local FoodField = require(Shared.Simulation.FoodField)
local Ground = require(Shared.Simulation.Ground)
local Intent = require(Shared.Simulation.Intent)
local Pellets = require(Shared.Simulation.Pellets)
local Whirlpools = require(Shared.Simulation.Whirlpools)

local SpawnPlanner = require(script.Parent.SpawnPlanner)

local CELL = Config.Cell
local THROW = CELL.Throw
local THROWN = Config.Food.Thrown
local CRYSTALS = Config.Hazards.Crystals
local WHIRLPOOLS = Config.Hazards.Whirlpools
local TICK_RATE = Config.Net.TickRate
local SHIELD_TICKS = CELL.Spawn.ShieldSeconds * TICK_RATE
local REGROW_TICKS = CRYSTALS.RegrowSeconds * TICK_RATE
local SPOUT_TICKS = math.ceil(TICK_RATE / WHIRLPOOLS.SpoutsPerSecond)
local MAX_DRAINED = 20 * THROWN.Mass -- what a whirlpool can keep before throwing it
local TRIM_TICKS = 10 -- between two looks at what the border has passed over
local TURN = 2 * math.pi

export type Cell = Body.Piece & {
	Id: number,
	Owner: number,
	Team: number,
	Shielded: boolean,
	Gone: boolean?, -- absorbed during this tick
}

export type Colony = Body.Body & {
	Owner: number,
	Team: number, -- 0 when it is for itself
	Mass: number, -- of all its cells
	Intent: Intent.Intent, -- for the next tick; replaced on every one
	ShieldTick: number, -- nobody can absorb it before this tick, nor can it absorb anybody
	Spared: number, -- the wild cells leave it alone until it has reached this mass
	-- What it has done since it appeared. The last ones are counted by other services.
	BornTick: number,
	BestMass: number,
	Pellets: number,
	Players: number,
	Wild: number,
	Dethroned: number,
	KingSeconds: number,
	BestPlace: number,
}

export type Death = {
	Colony: Colony,
	By: number, -- owner of the cell that absorbed the last one
}

type Flight = { Event: EventCodec.Event, LandTick: number }

local ArenaWorld = {}
ArenaWorld.__index = ArenaWorld

export type ArenaWorld = typeof(setmetatable(
	{} :: {
		Ground: Ground.Ground,
		Tick: number,
		Colonies: { [number]: Colony }, -- by owner
		Cells: { Cell }, -- of all of them, from the biggest to the smallest
		Food: FoodField.FoodField,
		Crystals: Crystals.Crystals,
		_random: () -> number,
		_crystals: number, -- how many of them this arena has
		_observer: Body.Observer,
		_acting: number, -- owner of the colony that is moving
		_nextSlots: { [number]: number }, -- by owner, so that a new life uses other ids
		_events: { EventCodec.Event }, -- since TakeEvents was last called
		_deaths: { Death },
		_flights: { Flight }, -- thrown mass in the air, the first to land first
		_flying: { [number]: boolean }, -- by pellet
		_lastThrown: number,
		_regrowTicks: { number },
		_drained: { number }, -- mass that each whirlpool still has to throw
		_spoutTicks: { number },
	},
	ArenaWorld
))

local covered: { number } = {} -- pellets under a cell; reused in every search

-- `random` returns a number from 0 to 1.
function ArenaWorld.new(ground: Ground.Ground, random: () -> number): ArenaWorld
	local self = setmetatable({
		Ground = ground,
		Tick = 0,
		Colonies = {},
		Cells = {},
		Food = FoodField.new(),
		Crystals = Crystals.new(),
		_random = random,
		_crystals = math.min(ground.Rules.Crystals, Crystals.COUNT),
		_observer = nil :: any,
		_acting = 0,
		_nextSlots = {},
		_events = {},
		_deaths = {},
		_flights = {},
		_flying = {},
		_lastThrown = Config.Food.Count,
		_regrowTicks = table.create(Crystals.COUNT, 0),
		_drained = table.create(Whirlpools.MAX, 0),
		_spoutTicks = table.create(Whirlpools.MAX, 0),
	}, ArenaWorld)
	self._observer = {
		Thrown = function(piece: Body.Piece, fromX: number, fromZ: number, x: number, z: number)
			self:_throwAt(CellId.of(self._acting, piece.Slot), fromX, fromZ, x, z)
		end,
		Joined = function(piece: Body.Piece, into: Body.Piece)
			self:_tell("Absorb", {
				CellId = CellId.of(self._acting, piece.Slot),
				By = CellId.of(self._acting, into.Slot),
			})
		end,
		Drained = function(_piece: Body.Piece, mass: number, whirlpool: number)
			self._drained[whirlpool] = math.min(self._drained[whirlpool] + mass, MAX_DRAINED)
		end,
	}
	self:_fill()
	return self
end

-- Puts the food and the crystals in an empty arena.
function ArenaWorld._fill(self: ArenaWorld)
	local rules = self.Ground.Rules
	for pellet = 1, Config.Food.Count do
		if Pellets.isUsed(pellet, rules.Food) then
			self.Food:Place(pellet, SpawnPlanner.forPellet(self.Food, rules.Radius, self._random))
		end
	end
	for index = 1, self._crystals do
		self.Crystals:Place(index, SpawnPlanner.forCrystal(self :: any, index, self._random))
	end
end

-- Leaves the arena as if it was new, with nobody in it. What had happened is forgotten.
function ArenaWorld.Reset(self: ArenaWorld)
	for owner in self.Colonies do
		self:RemoveColony(owner)
	end
	self.Food:Clear()
	self.Crystals:Clear()
	table.clear(self._events)
	table.clear(self._deaths)
	table.clear(self._flights)
	table.clear(self._flying)
	for index in self._drained do
		self._drained[index] = 0
	end
	self:_fill()
end

function ArenaWorld._tell(self: ArenaWorld, kind: string, fields: { [string]: any })
	local event = fields :: any
	event.Kind = kind
	event.Tick = self.Tick
	table.insert(self._events, event)
end

-- Colonies --------------------------------------------------------------------

-- True when they belong to the same owner or to the same team.
function ArenaWorld.areAllies(a: { Owner: number, Team: number }, b: { Owner: number, Team: number }): boolean
	return a.Owner == b.Owner or (a.Team ~= 0 and a.Team == b.Team)
end

-- Puts a new colony in a safe place, with a single cell.
function ArenaWorld.AddColony(self: ArenaWorld, owner: number, mass: number, team: number?): Colony
	local x, z = SpawnPlanner.forCell(self :: any, CellMath.radius(mass), self._random)
	local colony: Colony = {
		Pieces = {},
		NextSlot = self._nextSlots[owner] or 0,
		ThrowTick = 0,
		Owner = owner,
		Team = team or 0,
		Mass = mass,
		Intent = { X = x, Z = z, Actions = 0 },
		ShieldTick = self.Tick + SHIELD_TICKS,
		Spared = 0,
		BornTick = self.Tick,
		BestMass = mass,
		Pellets = 0,
		Players = 0,
		Wild = 0,
		Dethroned = 0,
		KingSeconds = 0,
		BestPlace = 0,
	}
	Body.add(colony, x, z, mass, 0)
	self.Colonies[owner] = colony
	self:_gather()
	return colony
end

function ArenaWorld.RemoveColony(self: ArenaWorld, owner: number)
	local colony = self.Colonies[owner]
	if colony then
		self._nextSlots[owner] = colony.NextSlot
		self.Colonies[owner] = nil
		self:_gather()
	end
end

-- The owner will not come back: forgets the last thing that is known about it.
function ArenaWorld.Forget(self: ArenaWorld, owner: number)
	self:RemoveColony(owner)
	self._nextSlots[owner] = nil
end

local function isBigger(a: Cell, b: Cell): boolean
	if a.Mass ~= b.Mass then
		return a.Mass > b.Mass
	end
	return a.Id < b.Id
end

-- Makes the list of all the cells again.
function ArenaWorld._gather(self: ArenaWorld)
	local cells = self.Cells
	table.clear(cells)
	for owner, colony in self.Colonies do
		local mass = 0
		local shielded = self.Tick < colony.ShieldTick
		for _, piece in colony.Pieces do
			local cell = piece :: any
			cell.Id = CellId.of(owner, piece.Slot)
			cell.Owner = owner
			cell.Team = colony.Team
			cell.Shielded = shielded
			table.insert(cells, cell)
			mass += piece.Mass
		end
		colony.Mass = mass
		colony.BestMass = math.max(colony.BestMass, mass)
	end
	table.sort(cells, isBigger)
end

-- Thrown mass -----------------------------------------------------------------

-- A pellet that is not in the arena. When there is none, the one that was thrown first.
function ArenaWorld._takeThrown(self: ArenaWorld): number
	local first = Config.Food.Count
	local pellet = self._lastThrown
	for _ = 1, THROWN.Max do
		pellet = first + (pellet - first) % THROWN.Max + 1
		if not self.Food:Has(pellet) and not self._flying[pellet] then
			self._lastThrown = pellet
			return pellet
		end
	end
	repeat
		pellet = first + (pellet - first) % THROWN.Max + 1
	until not self._flying[pellet]
	self.Food:Remove(pellet)
	self._lastThrown = pellet
	return pellet
end

-- Throws a pellet from one place to another. It can be eaten once it lands.
function ArenaWorld._throw(
	self: ArenaWorld,
	cellId: number,
	fromX: number,
	fromZ: number,
	x: number,
	z: number,
	crystal: number
)
	if #self._flights >= THROWN.Max / 2 then
		return -- too much mass in the air; nobody will miss it
	end
	local limit = self.Ground:RadiusAt(self.Tick) - Config.Food.BorderMargin
	local far = math.sqrt(x * x + z * z)
	if far > limit then
		x, z = x * limit / far, z * limit / far
	end
	x, z = Position.quantize(x, z)
	local pellet = self:_takeThrown()
	self._flying[pellet] = true
	self:_tell("Throw", {
		Pellet = pellet,
		CellId = cellId,
		Crystal = crystal,
		FromX = fromX,
		FromZ = fromZ,
		X = x,
		Z = z,
	})
	table.insert(self._flights, {
		Event = self._events[#self._events],
		LandTick = self.Tick + THROW.FlightTicks,
	})
end

-- The same, but it stops at the first crystal on its way or under the place where it lands.
function ArenaWorld._throwAt(self: ArenaWorld, cellId: number, fromX: number, fromZ: number, x: number, z: number)
	local dx, dz = x - fromX, z - fromZ
	local length = math.max(math.sqrt(dx * dx + dz * dz), 1e-3)
	local first, hit = math.huge, 0
	for index = 1, self._crystals do
		if self.Crystals:IsStanding(index) then
			local crystalX, crystalZ = self.Crystals:At(index, self.Tick)
			crystalX -= fromX
			crystalZ -= fromZ
			local along = math.clamp((crystalX * dx + crystalZ * dz) / length, 0, length)
			local offX, offZ = crystalX - dx / length * along, crystalZ - dz / length * along
			if along < first and offX * offX + offZ * offZ < CRYSTALS.Radius * CRYSTALS.Radius then
				first, hit = along, index
			end
		end
	end
	local flown = math.min(first, length)
	self:_throw(cellId, fromX, fromZ, fromX + dx / length * flown, fromZ + dz / length * flown, hit)
end

-- Throws mass that belongs to nobody in any direction, between two distances from a place.
function ArenaWorld._scatter(self: ArenaWorld, x: number, z: number, near: number, far: number)
	local angle = TURN * self._random()
	local distance = near + (far - near) * self._random()
	self:_throw(0, x, z, x + distance * math.cos(angle), z + distance * math.sin(angle), 0)
end

function ArenaWorld._land(self: ArenaWorld)
	local flights = self._flights
	while flights[1] and flights[1].LandTick <= self.Tick do
		local event = (table.remove(flights, 1) :: Flight).Event
		self._flying[event.Pellet] = nil
		if event.Crystal == 0 then
			self.Food:Place(event.Pellet, event.X, event.Z)
		elseif self.Crystals:IsStanding(event.Crystal) then
			self:_push(event)
		end
	end
end

-- Dangers ---------------------------------------------------------------------

-- A pellet has hit a crystal, which slides in the same direction.
function ArenaWorld._push(self: ArenaWorld, throw: EventCodec.Event)
	local crystals, index = self.Crystals, throw.Crystal
	local dx, dz = throw.X - throw.FromX, throw.Z - throw.FromZ
	local length = math.sqrt(dx * dx + dz * dz)
	if length < 1e-3 then
		return
	end
	-- From where it was going to stop: several hits in a row add up.
	local x, z = crystals:Destination(index)
	x += dx / length * CRYSTALS.PushDistance
	z += dz / length * CRYSTALS.PushDistance
	local limit = self.Ground:RadiusAt(self.Tick) - CRYSTALS.Radius
	local far = math.sqrt(x * x + z * z)
	if far > limit then
		x, z = x * limit / far, z * limit / far
	end
	x, z = Position.quantize(x, z)
	crystals:Push(index, self.Tick, x, z)
	self:_tell("Push", { Crystal = index, X = x, Z = z })
end

-- Breaks a crystal and the cell that has touched it. Part of its mass is thrown around and
-- another part comes out as new cells, if the colony has room for them.
function ArenaWorld._shatter(self: ArenaWorld, cell: Cell, index: number)
	self.Crystals:Break(index)
	self._regrowTicks[index] = self.Tick + REGROW_TICKS
	self:_tell("Break", { Crystal = index, CellId = cell.Id })

	local pellets = math.clamp(math.round(cell.Mass * CRYSTALS.SpillShare / THROWN.Mass), 1, CRYSTALS.MaxSpill)
	Body.setMass(cell, cell.Mass - pellets * THROWN.Mass)
	for _ = 1, pellets do
		self:_scatter(cell.X, cell.Z, cell.Radius + 6, cell.Radius + 30)
	end

	local colony = self.Colonies[cell.Owner]
	local shared = cell.Mass * CRYSTALS.ShardShare
	local affordable = math.floor(shared / CELL.StartMass) -- no shard is smaller than a new cell
	local count = math.min(CRYSTALS.Shards, self.Ground.Rules.MaxPieces - #colony.Pieces, affordable)
	if count < 1 then
		return
	end
	Body.setMass(cell, cell.Mass - shared)
	cell.MergeTick = self.Tick + CellMath.mergeTicks(cell.Radius, self.Ground.Rules.Merge)
	local start = TURN * self._random()
	for shard = 1, count do
		local angle = start + TURN * shard / count
		local piece = Body.add(colony, cell.X, cell.Z, shared / count, cell.MergeTick)
		Body.launch(piece, math.cos(angle), math.sin(angle), cell.Radius + CRYSTALS.ShardDistance)
	end
end

function ArenaWorld._updateCrystals(self: ArenaWorld)
	local broken = false
	for index = 1, self._crystals do
		if self.Crystals:IsStanding(index) then
			local x, z = self.Crystals:At(index, self.Tick)
			for _, cell in self.Cells do
				if cell.Radius <= CRYSTALS.Radius then
					break -- and all the others are even smaller
				end
				local reach = CellMath.reach(cell.Radius, CRYSTALS.Radius)
				if (cell.X - x) ^ 2 + (cell.Z - z) ^ 2 < reach * reach then
					self:_shatter(cell, index)
					broken = true
					break
				end
			end
		elseif self.Tick >= self._regrowTicks[index] then
			local x, z = SpawnPlanner.forCrystal(self :: any, index, self._random)
			self.Crystals:Place(index, x, z)
			self:_tell("Grow", { Crystal = index, X = x, Z = z })
		end
	end
	if broken then
		self:_gather()
	end
end

-- Whirlpools throw away what they have taken from the cells.
function ArenaWorld._spout(self: ArenaWorld)
	for index, drained in self._drained do
		if drained >= THROWN.Mass and self.Tick >= self._spoutTicks[index] then
			self._drained[index] -= THROWN.Mass
			self._spoutTicks[index] = self.Tick + SPOUT_TICKS
			local x, z = Whirlpools.place(self.Ground, index, self.Tick)
			local near = WHIRLPOOLS.Radius + WHIRLPOOLS.SpoutGap
			self:_scatter(x, z, near, near + 40)
		end
	end
end

-- A border that closes in takes away the food that is left outside and the crystals that it
-- touches, for good. The clients do the same with their food, so nobody has to tell them.
function ArenaWorld._trim(self: ArenaWorld)
	local radius = self.Ground:RadiusAt(self.Tick)
	if radius == self.Ground.Rules.Radius or self.Tick % TRIM_TICKS ~= 0 then
		return
	end
	self.Food:Trim(radius)
	for index = 1, self._crystals do
		if self.Crystals:IsStanding(index) then
			local x, z = self.Crystals:Destination(index)
			if math.sqrt(x * x + z * z) + CRYSTALS.Radius > radius then
				self.Crystals:Break(index)
				self._regrowTicks[index] = math.huge
				self:_tell("Break", { Crystal = index, CellId = 0 })
			end
		end
	end
end

-- Eating ----------------------------------------------------------------------

function ArenaWorld._take(self: ArenaWorld, eater: Cell, prey: Cell)
	prey.Gone = true
	Body.setMass(eater, eater.Mass + prey.Mass)
	self:_tell("Absorb", { CellId = prey.Id, By = eater.Id })

	local colony = self.Colonies[prey.Owner]
	table.remove(colony.Pieces, table.find(colony.Pieces, prey :: Body.Piece))
	if #colony.Pieces == 0 then
		self._nextSlots[prey.Owner] = colony.NextSlot
		self.Colonies[prey.Owner] = nil
		table.insert(self._deaths, { Colony = colony, By = eater.Owner })
	end
end

-- From the biggest to the smallest: whoever is absorbed cannot absorb anybody any more.
function ArenaWorld._absorb(self: ArenaWorld)
	local cells = self.Cells
	local count, absorbed = #cells, false
	for index = 1, count do
		local eater = cells[index]
		if not eater.Gone and not eater.Shielded then
			for other = index + 1, count do
				local prey = cells[other]
				local dx = prey.X - eater.X
				if dx < eater.Radius and -dx < eater.Radius and not ArenaWorld.areAllies(eater, prey) then
					local dz = prey.Z - eater.Z
					local reach = CellMath.reach(eater.Radius, prey.Radius)
					if
						dx * dx + dz * dz < reach * reach
						and CellMath.outweighs(eater.Mass, prey.Mass)
						and not prey.Gone
						and not prey.Shielded
					then
						self:_take(eater, prey)
						absorbed = true
					end
				end
			end
		end
	end
	if absorbed then
		self:_gather()
	end
end

-- Gives every cell the pellets whose centre is under it. The smallest goes first, so a big
-- cell never takes the food of one that is over it.
function ArenaWorld._feed(self: ArenaWorld)
	local food, radius = self.Food, self.Ground:RadiusAt(self.Tick)
	for index = #self.Cells, 1, -1 do
		local cell = self.Cells[index]
		local count = food:Find(cell.X, cell.Z, cell.Radius, covered)
		if count > 0 then
			local mass = cell.Mass
			for found = 1, count do
				local pellet = covered[found]
				mass += Pellets.mass(pellet)
				food:Remove(pellet)
				if Pellets.isThrown(pellet) then
					self:_tell("Eaten", { Pellet = pellet, CellId = cell.Id })
				else
					local x, z = SpawnPlanner.forPellet(food, radius, self._random)
					food:Place(pellet, x, z)
					self:_tell("Bite", { Pellet = pellet, CellId = cell.Id, X = x, Z = z })
				end
			end
			Body.setMass(cell, mass)
			self.Colonies[cell.Owner].Pellets += count
		end
	end
end

-- The clock -------------------------------------------------------------------

-- Advances the arena to `tick`, or to the next one, with the current intent of each colony.
function ArenaWorld.Step(self: ArenaWorld, tick: number?)
	self.Tick = tick or self.Tick + 1
	for owner, colony in self.Colonies do
		self._acting = owner
		Body.step(colony, self.Tick, colony.Intent, self.Ground, self._observer)
	end
	self:_gather()
	self:_trim()
	self:_updateCrystals()
	self:_absorb()
	self:_land()
	self:_feed()
	self:_spout()
end

-- What has happened since the last call, in order.
function ArenaWorld.TakeEvents(self: ArenaWorld): { EventCodec.Event }
	local events = self._events
	self._events = {}
	return events
end

-- The colonies that have lost their last cell since the last call.
function ArenaWorld.TakeDeaths(self: ArenaWorld): { Death }
	local deaths = self._deaths
	self._deaths = {}
	return deaths
end

-- The mass that is in the air, as the events with which it was thrown.
function ArenaWorld.Flights(self: ArenaWorld): { EventCodec.Event }
	local events: { EventCodec.Event } = {}
	for _, flight in self._flights do
		table.insert(events, flight.Event)
	end
	return events
end

return ArenaWorld
