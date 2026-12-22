--!strict
--[[
	Body
	All the cells of one player and what they do by themselves in one tick: throw mass,
	divide, move, push each other and join. This is the only place where cells move: the
	server runs it to decide where everybody is and the client runs the same code to
	predict its own cells, so both reach the same result from the same intent.

	It must stay deterministic: no time, no random numbers, no instances. What changes from
	one mode to another comes in the Ground. The arena is a flat circle, therefore only X
	and Z exist here. States are updated in place to avoid creating garbage on every tick.
]]

local Config = require(script.Parent.Parent.Config)
local CellId = require(script.Parent.CellId)
local CellMath = require(script.Parent.CellMath)
local Ground = require(script.Parent.Ground)
local Intent = require(script.Parent.Intent)
local Whirlpools = require(script.Parent.Whirlpools)

local CELL = Config.Cell
local SPLIT, MERGE, THROW = CELL.Split, CELL.Merge, CELL.Throw
local TICK_SECONDS = 1 / Config.Net.TickRate

-- What fades by a fraction every second, for one tick.
local DECAY = CELL.DecayRate * TICK_SECONDS
local RESPONSE = 1 - math.exp(-CELL.Response * TICK_SECONDS)
local DRAG = 1 - math.exp(-SPLIT.LaunchDrag * TICK_SECONDS)
local ATTRACTION = MERGE.Attraction * TICK_SECONDS
local MOST_PUSH = MERGE.PushSpeed * TICK_SECONDS

-- A cell that goes this many times faster than it can move by itself has been launched.
local LAUNCHED = 1.1

export type Piece = {
	Slot: number, -- from 0; see CellId
	X: number,
	Z: number,
	VX: number,
	VZ: number,
	Mass: number,
	Radius: number, -- always the one of its mass
	MergeTick: number, -- from this tick on it can join another piece
}

export type Body = {
	Pieces: { Piece },
	NextSlot: number, -- of the next piece, if it is free
	ThrowTick: number, -- from this tick on it can throw again
}

-- Told about what happens during a tick. `X, Z` is the place where the mass will land.
export type Observer = {
	Thrown: (piece: Piece, fromX: number, fromZ: number, x: number, z: number) -> (),
	Joined: (piece: Piece, into: Piece) -> (),
	Drained: (piece: Piece, mass: number, whirlpool: number) -> (),
}

local Body = {}

local function ignore() end
local NOBODY: Observer = { Thrown = ignore, Joined = ignore, Drained = ignore }

function Body.new(): Body
	return { Pieces = {}, NextSlot = 0, ThrowTick = 0 }
end

-- Changes the mass of a piece, and its radius with it.
function Body.setMass(piece: Piece, mass: number)
	piece.Mass = math.clamp(mass, 1, CELL.MaxMass)
	piece.Radius = CellMath.radius(piece.Mass)
end

function Body.find(body: Body, slot: number): Piece?
	for _, piece in body.Pieces do
		if piece.Slot == slot then
			return piece
		end
	end
	return nil
end

function Body.add(body: Body, x: number, z: number, mass: number, mergeTick: number): Piece
	local slot = body.NextSlot
	while Body.find(body, slot) do
		slot = (slot + 1) % CellId.SLOTS
	end
	body.NextSlot = (slot + 1) % CellId.SLOTS
	local piece: Piece = {
		Slot = slot,
		X = x,
		Z = z,
		VX = 0,
		VZ = 0,
		Mass = mass,
		Radius = CellMath.radius(mass),
		MergeTick = mergeTick,
	}
	table.insert(body.Pieces, piece)
	return piece
end

-- Makes `to` equal to `from`, reusing its tables.
function Body.copy(from: Body, to: Body)
	local target = to.Pieces
	for index, piece in from.Pieces do
		local copy = target[index]
		if copy == nil then
			target[index] = {
				Slot = piece.Slot,
				X = piece.X,
				Z = piece.Z,
				VX = piece.VX,
				VZ = piece.VZ,
				Mass = piece.Mass,
				Radius = piece.Radius,
				MergeTick = piece.MergeTick,
			}
		else
			copy.Slot = piece.Slot
			copy.X, copy.Z = piece.X, piece.Z
			copy.VX, copy.VZ = piece.VX, piece.VZ
			copy.Mass, copy.Radius = piece.Mass, piece.Radius
			copy.MergeTick = piece.MergeTick
		end
	end
	for index = #target, #from.Pieces + 1, -1 do
		target[index] = nil
	end
	to.NextSlot, to.ThrowTick = from.NextSlot, from.ThrowTick
end

-- Centre of the cells, where each one counts as much as its mass, and the total mass.
function Body.center(body: Body): (number, number, number)
	local x, z, mass = 0, 0, 0
	for _, piece in body.Pieces do
		x += piece.X * piece.Mass
		z += piece.Z * piece.Mass
		mass += piece.Mass
	end
	if mass == 0 then
		return 0, 0, 0
	end
	return x / mass, z / mass, mass
end

-- Sends a piece flying in a direction, so that it travels about `distance` studs.
function Body.launch(piece: Piece, directionX: number, directionZ: number, distance: number)
	piece.VX = directionX * distance * SPLIT.LaunchDrag
	piece.VZ = directionZ * distance * SPLIT.LaunchDrag
end

local function isLaunched(piece: Piece, ground: Ground.Ground): boolean
	local limit = CellMath.maxSpeed(piece.Mass) * ground.Rules.Speed * LAUNCHED
	return piece.VX * piece.VX + piece.VZ * piece.VZ > limit * limit
end

-- Direction from a piece to a place, of length 1, and the distance.
local function direction(piece: Piece, x: number, z: number): (number, number, number)
	local dx, dz = x - piece.X, z - piece.Z
	local distance = math.sqrt(dx * dx + dz * dz)
	if distance > 1e-3 then
		return dx / distance, dz / distance, distance
	end
	return 0, -1, 0
end

local function throwMass(body: Body, tick: number, intent: Intent.Intent, ground: Ground.Ground, observer: Observer)
	if tick < body.ThrowTick then
		return
	end
	local limit = ground:RadiusAt(tick) - Config.Food.BorderMargin
	for _, piece in body.Pieces do
		if piece.Mass >= THROW.MinMass then
			local dx, dz = direction(piece, intent.X, intent.Z)
			local fromX, fromZ = piece.X + dx * piece.Radius, piece.Z + dz * piece.Radius
			local x, z = fromX + dx * THROW.Distance, fromZ + dz * THROW.Distance
			local far = math.sqrt(x * x + z * z)
			if far > limit then
				x, z = x * limit / far, z * limit / far
			end
			Body.setMass(piece, piece.Mass - THROW.Cost)
			body.ThrowTick = tick + THROW.CooldownTicks
			observer.Thrown(piece, fromX, fromZ, x, z)
		end
	end
end

local function isBigger(a: Piece, b: Piece): boolean
	if a.Mass ~= b.Mass then
		return a.Mass > b.Mass
	end
	return a.Slot < b.Slot
end

local function comesBefore(a: Piece, b: Piece): boolean
	return a.Slot < b.Slot
end

local function split(body: Body, tick: number, intent: Intent.Intent, ground: Ground.Ground)
	local dividing = table.clone(body.Pieces)
	local room = ground.Rules.MaxPieces - #dividing
	table.sort(dividing, isBigger) -- when there is not room for all, the biggest ones divide
	for index = #dividing, 1, -1 do
		if index > room or dividing[index].Mass < SPLIT.MinMass then
			dividing[index] = nil
		end
	end
	-- Always in the same order: the client may not know yet about something that one of them
	-- has just eaten, and that must not change which slot each half gets.
	table.sort(dividing, comesBefore)
	for _, piece in dividing do
		local dx, dz = direction(piece, intent.X, intent.Z)
		Body.setMass(piece, piece.Mass / 2)
		piece.MergeTick = tick + CellMath.mergeTicks(piece.Radius, ground.Rules.Merge)
		local half = Body.add(body, piece.X, piece.Z, piece.Mass, piece.MergeTick)
		Body.launch(half, dx, dz, CellMath.launchDistance(half.Radius))
	end
end

local function move(piece: Piece, tick: number, intent: Intent.Intent, ground: Ground.Ground, observer: Observer)
	local flowX, flowZ, drain, whirlpool = Whirlpools.flow(ground, tick, piece.X, piece.Z)
	local spare = math.max(piece.Mass - CELL.StartMass, 0)
	local drained = spare * drain * TICK_SECONDS
	if spare > 0 then
		Body.setMass(piece, piece.Mass - spare * DECAY * ground.Rules.Decay - drained)
	end
	if drained > 0 then
		observer.Drained(piece, drained, whirlpool)
	end

	local dx, dz, distance = direction(piece, intent.X, intent.Z)
	local deadzone, full = CELL.Deadzone * piece.Radius, CELL.FullSpeed * piece.Radius
	local maxSpeed = CellMath.maxSpeed(piece.Mass) * ground.Rules.Speed
	local wanted = maxSpeed * math.clamp((distance - deadzone) / (full - deadzone), 0, 1)
	local blend = if isLaunched(piece, ground) then DRAG else RESPONSE
	piece.VX += (dx * wanted - piece.VX) * blend
	piece.VZ += (dz * wanted - piece.VZ) * blend
	piece.X += (piece.VX + flowX) * TICK_SECONDS
	piece.Z += (piece.VZ + flowZ) * TICK_SECONDS
end

-- Pushes two pieces away from each other or attracts them. Returns true when they join.
local function meet(a: Piece, b: Piece, tick: number, ground: Ground.Ground): boolean
	local dx, dz = b.X - a.X, b.Z - a.Z
	local distance = math.sqrt(dx * dx + dz * dz)
	local touching = a.Radius + b.Radius
	local shift: number
	if tick >= a.MergeTick and tick >= b.MergeTick then
		if distance < CellMath.reach(math.max(a.Radius, b.Radius), math.min(a.Radius, b.Radius)) then
			return true
		elseif distance > 2 * touching then
			return false
		end
		shift = -ATTRACTION
	else
		if distance >= touching or isLaunched(a, ground) or isLaunched(b, ground) then
			return false
		end
		shift = math.min((touching - distance) * MERGE.Push, MOST_PUSH)
	end
	if distance < 1e-3 then
		dx, distance = 1, 1
	end
	-- The lighter one moves more.
	local ofA = shift * b.Mass / (a.Mass + b.Mass) / distance
	local ofB = shift * a.Mass / (a.Mass + b.Mass) / distance
	a.X -= dx * ofA
	a.Z -= dz * ofA
	b.X += dx * ofB
	b.Z += dz * ofB
	return false
end

local function settle(body: Body, tick: number, ground: Ground.Ground, observer: Observer)
	local pieces = body.Pieces
	local first = 1
	while first < #pieces do
		local second = first + 1
		while second <= #pieces do
			local a, b = pieces[first], pieces[second]
			if meet(a, b, tick, ground) then
				if b.Mass > a.Mass then
					a, b = b, a
					pieces[first] = a
				end
				Body.setMass(a, a.Mass + b.Mass)
				table.remove(pieces, second)
				observer.Joined(b, a)
			else
				second += 1
			end
		end
		first += 1
	end
end

-- Keeps the whole cell inside an arena of this radius. Speed along the border is preserved,
-- so a cell that hits it at an angle slides instead of stopping.
function Body.confine(piece: Piece, radius: number)
	local limit = math.max(radius - piece.Radius, 0)
	local distance = math.sqrt(piece.X * piece.X + piece.Z * piece.Z)
	if distance <= limit then
		return
	end
	local normalX, normalZ = piece.X / distance, piece.Z / distance
	piece.X, piece.Z = normalX * limit, normalZ * limit
	local outward = piece.VX * normalX + piece.VZ * normalZ
	if outward > 0 then
		piece.VX -= outward * normalX
		piece.VZ -= outward * normalZ
	end
end

-- Advances the body to `tick`.
function Body.step(body: Body, tick: number, intent: Intent.Intent, ground: Ground.Ground, observer: Observer?)
	local told = observer or NOBODY
	if Intent.has(intent.Actions, Intent.THROW) then
		throwMass(body, tick, intent, ground, told)
	end
	if Intent.has(intent.Actions, Intent.SPLIT) then
		split(body, tick, intent, ground)
	end
	for _, piece in body.Pieces do
		move(piece, tick, intent, ground, told)
	end
	settle(body, tick, ground, told)
	local radius = ground:RadiusAt(tick)
	for _, piece in body.Pieces do
		Body.confine(piece, radius)
	end
end

return Body
