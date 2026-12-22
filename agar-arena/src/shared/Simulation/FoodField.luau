--!strict
--[[
	FoodField
	Where the pellets are. The arena is divided into square buckets, so looking for what is
	under a cell or on a screen only visits the pellets around that place.

	The server uses it to decide who eats what. Each client keeps a copy to draw the food
	and to anticipate its own bites.
]]

local Config = require(script.Parent.Parent.Config)
local Pellets = require(script.Parent.Pellets)

local COUNT = Pellets.COUNT
local ARENA_RADIUS = Config.Arena.Radius
local BUCKET_SIZE = 50 -- studs
local LINES = math.ceil(2 * ARENA_RADIUS / BUCKET_SIZE) -- rows, and columns, of buckets

local FoodField = {}
FoodField.__index = FoodField

export type FoodField = typeof(setmetatable(
	{} :: {
		X: { number }, -- last known place of each pellet, even if it is not in the arena now
		Z: { number },
		_buckets: { { number } },
		_bucketOf: { number }, -- 0 when the pellet is not in the arena
	},
	FoodField
))

function FoodField.new(): FoodField
	local buckets = table.create(LINES * LINES) :: { { number } }
	for index = 1, LINES * LINES do
		buckets[index] = {}
	end
	return setmetatable({
		X = table.create(COUNT, 0),
		Z = table.create(COUNT, 0),
		_buckets = buckets,
		_bucketOf = table.create(COUNT, 0),
	}, FoodField)
end

-- Row or column of buckets where a coordinate falls, from 0.
function FoodField.line(coordinate: number): number
	return math.clamp(math.floor((coordinate + ARENA_RADIUS) / BUCKET_SIZE), 0, LINES - 1)
end

-- The pellets of one bucket, in no particular order. Do not change the table.
function FoodField.Bucket(self: FoodField, column: number, row: number): { number }
	return self._buckets[row * LINES + column + 1]
end

function FoodField.Has(self: FoodField, pellet: number): boolean
	return self._bucketOf[pellet] ~= 0
end

function FoodField.Remove(self: FoodField, pellet: number)
	local index = self._bucketOf[pellet]
	if index ~= 0 then
		local bucket = self._buckets[index]
		local last = #bucket
		bucket[table.find(bucket, pellet) :: number] = bucket[last]
		bucket[last] = nil
		self._bucketOf[pellet] = 0
	end
end

-- Puts a pellet in the arena, or moves it if it was already there.
function FoodField.Place(self: FoodField, pellet: number, x: number, z: number)
	self:Remove(pellet)
	self.X[pellet], self.Z[pellet] = x, z
	local index = FoodField.line(z) * LINES + FoodField.line(x) + 1
	table.insert(self._buckets[index], pellet)
	self._bucketOf[pellet] = index
end

-- Takes everything out of the arena.
function FoodField.Clear(self: FoodField)
	for pellet = 1, COUNT do
		self:Remove(pellet)
	end
end

-- Takes out what is farther than `radius` from the centre: the border has passed over it.
-- `remove` does it in another way, if something else has to know.
function FoodField.Trim(self: FoodField, radius: number, remove: ((pellet: number) -> ())?)
	local limit = radius * radius
	for pellet = 1, COUNT do
		if self:Has(pellet) and self.X[pellet] ^ 2 + self.Z[pellet] ^ 2 > limit then
			if remove then
				remove(pellet)
			else
				self:Remove(pellet)
			end
		end
	end
end

-- Writes in `found` the pellets whose centre is closer than `radius` to (x, z) and
-- returns how many there are. What was in `found` after them stays there: ignore it.
function FoodField.Find(self: FoodField, x: number, z: number, radius: number, found: { number }): number
	local count = 0
	local xs, zs, limit = self.X, self.Z, radius * radius
	for row = FoodField.line(z - radius), FoodField.line(z + radius) do
		for column = FoodField.line(x - radius), FoodField.line(x + radius) do
			for _, pellet in self:Bucket(column, row) do
				local dx, dz = xs[pellet] - x, zs[pellet] - z
				if dx * dx + dz * dz < limit then
					count += 1
					found[count] = pellet
				end
			end
		end
	end
	return count
end

return FoodField
