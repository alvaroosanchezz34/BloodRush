--!strict
--[[
	WildBrain
	Decides what a wild cell does. It has the same eyes and the same hands as a player: it
	only knows what is around it and it can only point at a place, divide and throw mass.
	In order of importance: run from who can absorb it, hunt, eat, wander. Once it has all
	the mass that it wants it does not hunt nor look for food, and throws away what is left.
	It neither hunts nor runs over a player who has just begun (Spared, in ArenaWorld).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Body = require(Shared.Simulation.Body)
local CellMath = require(Shared.Simulation.CellMath)
local Crystals = require(Shared.Simulation.Crystals)
local Intent = require(Shared.Simulation.Intent)
local Pellets = require(Shared.Simulation.Pellets)
local Sight = require(Shared.Simulation.Sight)
local Whirlpools = require(Shared.Simulation.Whirlpools)

local ArenaWorld = require(script.Parent.ArenaWorld)

local BOTS = Config.Bots
local TICK_RATE = Config.Net.TickRate
local CRYSTAL_RADIUS = Config.Hazards.Crystals.Radius
local WHIRLPOOL_RADIUS = Config.Hazards.Whirlpools.Radius

local ALARM_GAP = 42 -- studs from the edge of a danger at which it starts to run
local CRYSTAL_GAP = 16 -- distance that the big ones keep from a crystal
local SPARED_GAP = 25 -- and from whoever they leave alone
local WHIRLPOOL_MASS = 150 -- the smaller ones can cross a whirlpool
local BORDER_GAP = 70
local FORESIGHT = 3 * TICK_RATE -- ticks ahead at which it looks at a border that is closing in
local FOOD_GAP = 45 -- studs from its edge at which it looks for food
local SURE = 1.12 -- how much more than the minimum it wants to weigh before attacking
local STRIDE = 90 -- studs ahead at which it points when it is not going to a fixed place
local GIVING = 0.12 -- chance to throw mass, each time that it thinks and has more than enough
local CONFIDENCE = BOTS.ThinkTicks / (BOTS.CarelessSeconds * TICK_RATE) -- caution lost each time

local WildBrain = {}
WildBrain.__index = WildBrain

export type WildBrain = typeof(setmetatable(
	{} :: {
		_world: ArenaWorld.ArenaWorld,
		_owner: number,
		_random: () -> number,
		_courage: number, -- chance to divide when that would catch somebody
		_caution: number, -- how soon it runs away, from 0 to 1
		_ambition: number, -- mass with which it is satisfied
		_thinkTick: number,
		_x: number, -- where it is going
		_z: number,
		_actions: number,
		_wanderX: number,
		_wanderZ: number,
		_pushX: number, -- direction in which the dangers around push it
		_pushZ: number,
	},
	WildBrain
))

local found: { number } = {} -- reused in every search
local spared: { ArenaWorld.Cell } = {} -- the same: who it could absorb and leaves alone

local function between(range: { Min: number, Max: number }, random: () -> number): number
	return range.Min + (range.Max - range.Min) * random()
end

function WildBrain.new(world: ArenaWorld.ArenaWorld, owner: number, random: () -> number): WildBrain
	local ambition = BOTS.Ambition
	return setmetatable({
		_world = world,
		_owner = owner,
		_random = random,
		_courage = between(BOTS.Courage, random),
		_caution = between(BOTS.Caution, random),
		-- As many between 100 and 200 as between 500 and 1000.
		_ambition = ambition.Min * (ambition.Max / ambition.Min) ^ random(),
		_thinkTick = 0,
		_x = 0,
		_z = 0,
		_actions = 0,
		_wanderX = 0,
		_wanderZ = 0,
		_pushX = 0,
		_pushZ = 0,
	}, WildBrain)
end

-- Adds a push away from (x, z), given as an offset from the cell. It is stronger the
-- closer the edge of the danger is; nothing happens beyond `alarm` studs.
function WildBrain._avoid(self: WildBrain, dx: number, dz: number, radius: number, alarm: number, strength: number)
	local distance = math.max(math.sqrt(dx * dx + dz * dz), 1e-3)
	local closeness = 1 - (distance - radius) / alarm
	if closeness > 0 then
		local push = math.min(closeness, 1.5) * strength
		self._pushX -= dx / distance * push
		self._pushZ -= dz / distance * push
	end
end

-- The same for a danger that stays in its place. When it is in the way to (toX, toZ), a
-- direction, the push is turned to one side: it goes round instead of stopping before it.
function WildBrain._goRound(
	self: WildBrain,
	dx: number,
	dz: number,
	radius: number,
	alarm: number,
	strength: number,
	toX: number,
	toZ: number
)
	local beforeX, beforeZ = self._pushX, self._pushZ
	self:_avoid(dx, dz, radius, alarm, strength)
	local pushX, pushZ = self._pushX - beforeX, self._pushZ - beforeZ
	local against = -(pushX * toX + pushZ * toZ)
	if against > 0 then
		local turned = against / math.sqrt(pushX * pushX + pushZ * pushZ)
		turned = if pushX * toZ - pushZ * toX < 0 then -turned else turned
		self._pushX -= pushZ * turned
		self._pushZ += pushX * turned
	end
end

-- Close to the border, whatever pushes it outwards is turned to one side: it goes round
-- instead of staying in a corner.
function WildBrain._avoidBorder(self: WildBrain, x: number, z: number, radius: number)
	local fromCenter = math.sqrt(x * x + z * z)
	local border = self._world.Ground:RadiusAt(self._world.Tick + FORESIGHT)
	local toBorder = border - fromCenter - radius
	local gap = math.min(BORDER_GAP, border / 3) -- in a tiny arena there is no way to be far from it
	if toBorder >= gap or fromCenter < 1 then
		return
	end
	local closeness = math.min(1 - toBorder / gap, 2)
	local normalX, normalZ = x / fromCenter, z / fromCenter
	local outwards = self._pushX * normalX + self._pushZ * normalZ
	if outwards > 0 then
		local side = self._pushZ * normalX - self._pushX * normalZ
		local turned = outwards * closeness * (if side < 0 then -2 else 2)
		self._pushX -= normalZ * turned
		self._pushZ += normalX * turned
	end
	self._pushX -= normalX * closeness
	self._pushZ -= normalZ * closeness
end

-- Dangers that do not move by themselves, only for those who are big enough to fear them.
function WildBrain._avoidPlaces(
	self: WildBrain,
	x: number,
	z: number,
	biggest: Body.Piece,
	mass: number,
	toX: number,
	toZ: number
)
	local world = self._world
	if biggest.Radius > CRYSTAL_RADIUS * 0.95 then
		for index = 1, Crystals.COUNT do
			if world.Crystals:IsStanding(index) then
				local crystalX, crystalZ = world.Crystals:At(index, world.Tick)
				self:_goRound(crystalX - x, crystalZ - z, biggest.Radius, CRYSTAL_GAP, 1.6, toX, toZ)
			end
		end
	end
	if mass > WHIRLPOOL_MASS then
		for index = 1, Whirlpools.count(world.Ground) do
			local whirlpoolX, whirlpoolZ = Whirlpools.place(world.Ground, index, world.Tick)
			local reach = 0.6 * WHIRLPOOL_RADIUS
			self:_goRound(whirlpoolX - x, whirlpoolZ - z, reach, reach, 1.3, toX, toZ)
		end
	end
end

-- Looks at the other cells. Returns how much danger there is, from 0, and the best prey.
function WildBrain._look(
	self: WildBrain,
	own: ArenaWorld.Colony,
	x: number,
	z: number,
	sight: number,
	biggest: Body.Piece,
	smallest: Body.Piece
): (number, ArenaWorld.Cell?)
	local danger, prey, best = 0, nil :: ArenaWorld.Cell?, 0
	table.clear(spared)
	for _, cell in self._world.Cells do
		if not ArenaWorld.areAllies(cell, own) then
			local dx, dz = cell.X - x, cell.Z - z
			local distance = math.sqrt(dx * dx + dz * dz)
			if distance - cell.Radius < sight then
				if not cell.Shielded and CellMath.outweighs(cell.Mass, smallest.Mass) then
					local alarm = ALARM_GAP
					if CellMath.outweighs(cell.Mass / 2, smallest.Mass) then
						alarm += 0.5 * CellMath.launchDistance(cell.Radius * 0.7) -- it can jump
					end
					alarm *= self._caution
					local closeness = 1 - (distance - cell.Radius) / alarm
					if closeness > 0 then
						danger = math.max(danger, closeness)
						self:_avoid(dx, dz, cell.Radius, alarm, 2)
					end
				elseif CellMath.outweighs(biggest.Mass, cell.Mass) then
					local colony = self._world.Colonies[cell.Owner]
					local isSure = CellMath.outweighs(biggest.Mass, cell.Mass * SURE)
					local value = cell.Mass / (distance + 25)
					if colony.BestMass < colony.Spared then
						table.insert(spared, cell)
					elseif isSure and not cell.Shielded and value > best then
						prey, best = cell, value
					end
				end
			end
		end
	end
	return danger, prey
end

function WildBrain._hunt(self: WildBrain, prey: ArenaWorld.Cell, hunter: Body.Piece, pieces: number)
	-- Towards where it is going to be.
	self._x, self._z = prey.X + prey.VX * 0.4, prey.Z + prey.VZ * 0.4
	local half = hunter.Mass / 2
	if pieces > 2 or half < Config.Cell.StartMass or not CellMath.outweighs(half, prey.Mass * SURE) then
		return
	end
	local distance = math.sqrt((prey.X - hunter.X) ^ 2 + (prey.Z - hunter.Z) ^ 2)
	local reach = 0.8 * CellMath.launchDistance(CellMath.radius(half))
	if distance > hunter.Radius and distance < reach and self._random() < self._courage then
		self._actions = Intent.SPLIT
	end
end

-- Goes to the best pellet around. Returns false when there is none.
function WildBrain._graze(self: WildBrain, piece: Body.Piece): boolean
	local food = self._world.Food
	local best = 0
	for index = 1, food:Find(piece.X, piece.Z, piece.Radius + FOOD_GAP, found) do
		local pellet = found[index]
		local squared = (food.X[pellet] - piece.X) ^ 2 + (food.Z[pellet] - piece.Z) ^ 2
		local value = Pellets.mass(pellet) / (squared + 40)
		if value > best then
			best = value
			self._x, self._z = food.X[pellet], food.Z[pellet]
		end
	end
	return best > 0
end

function WildBrain._wander(self: WildBrain, x: number, z: number)
	if (self._wanderX - x) ^ 2 + (self._wanderZ - z) ^ 2 < 60 ^ 2 or self._random() < 0.01 then
		local distance = 0.85 * self._world.Ground:RadiusAt(self._world.Tick + FORESIGHT) * math.sqrt(self._random())
		local angle = 2 * math.pi * self._random()
		self._wanderX, self._wanderZ = distance * math.cos(angle), distance * math.sin(angle)
	end
	self._x, self._z = self._wanderX, self._wanderZ
end

function WildBrain._think(self: WildBrain, colony: ArenaWorld.Colony)
	local x, z, viewHeight = Sight.of(colony.Pieces)
	local biggest, smallest = colony.Pieces[1], colony.Pieces[1]
	for _, piece in colony.Pieces do
		biggest = if piece.Mass > biggest.Mass then piece else biggest
		smallest = if piece.Mass < smallest.Mass then piece else smallest
	end

	self._caution = math.max(self._caution - CONFIDENCE, 0)
	self._pushX, self._pushZ = 0, 0
	local danger, prey = self:_look(colony, x, z, viewHeight * BOTS.Sight, biggest, smallest)
	local hungry = colony.Mass <= self._ambition
	if danger > 0 then
		self._x, self._z = x + self._pushX, z + self._pushZ
	elseif hungry and prey then
		self:_hunt(prey, biggest, #colony.Pieces)
	elseif not (hungry and self:_graze(biggest)) then
		self:_wander(x, z)
	end
	if not hungry and danger == 0 and self._random() < GIVING then
		self._actions = Intent.THROW
	end

	local toX, toZ = self._x - x, self._z - z
	local distance = math.max(math.sqrt(toX * toX + toZ * toZ), 1e-3)
	toX, toZ = toX / distance, toZ / distance
	for _, cell in spared do
		self:_goRound(cell.X - x, cell.Z - z, biggest.Radius, SPARED_GAP, 1.6, toX, toZ)
	end
	self:_avoidPlaces(x, z, biggest, colony.Mass, toX, toZ)
	self:_avoidBorder(x, z, biggest.Radius)
	local push = math.sqrt(self._pushX ^ 2 + self._pushZ ^ 2)
	if push > 0.05 then
		-- The wanted direction counts as much as a push of 1; who runs away only has pushes.
		local weight = if danger > 0 then 0 else 1
		local dx, dz = toX * weight + self._pushX, toZ * weight + self._pushZ
		local length = math.max(math.sqrt(dx * dx + dz * dz), 1e-3)
		self._x, self._z = x + dx / length * STRIDE, z + dz / length * STRIDE
		if push > 0.5 then
			self._actions = 0
		end
	end
end

function WildBrain.Consume(self: WildBrain, tick: number): (number, number, number)
	local colony = self._world.Colonies[self._owner]
	if colony and tick >= self._thinkTick then
		self._thinkTick = tick + BOTS.ThinkTicks
		self:_think(colony)
	end
	local actions = self._actions
	self._actions = 0
	if colony and actions == Intent.THROW then
		-- To one side, because it would eat again what it throws ahead.
		local x, z = Body.center(colony)
		return x - (self._z - z), z + (self._x - x), actions
	end
	return self._x, self._z, actions
end

return WildBrain
