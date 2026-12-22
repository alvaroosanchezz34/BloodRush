--!strict
--[[
	Dice
	Numbers that look random but always come out the same from the same seeds. With them, the
	server and its clients work out the offers and the missions of each day on their own.

	Never use it for what is won in a chest: anybody could find out in advance.
]]

local MAX = 2 ^ 32

local Dice = {}

-- The lowest 32 bits of a product: the whole of it would not fit exactly in a number.
local function multiply(a: number, b: number): number
	local low, high = a % 65536, math.floor(a / 65536)
	return (low * b + (high * b) % 65536 * 65536) % MAX
end

-- Mixes a number so that a small change alters all of it (the last step of MurmurHash3).
local function mix(value: number): number
	value = bit32.bxor(value, bit32.rshift(value, 16))
	value = multiply(value, 0x85EBCA6B)
	value = bit32.bxor(value, bit32.rshift(value, 13))
	value = multiply(value, 0xC2B2AE35)
	return bit32.bxor(value, bit32.rshift(value, 16))
end

-- A number from 0 to 1, which it never reaches. Seeds are whole numbers.
function Dice.roll(...: number): number
	local hash = 0x9E3779B9
	for _, seed in { ... } do
		hash = mix(bit32.bxor(multiply(hash, 31), seed % MAX))
	end
	return hash / MAX
end

-- One of the numbers from 1 to `count`.
function Dice.pick(count: number, ...: number): number
	return math.floor(Dice.roll(...) * count) + 1
end

-- The numbers from 1 to `count`, shuffled.
function Dice.shuffle(count: number, ...: number): { number }
	local order = table.create(count, 0)
	for index = 1, count do
		local other = math.floor(Dice.roll(index, ...) * index) + 1
		order[index] = order[other]
		order[other] = index
	end
	return order
end

-- One of the numbers from 1 to `count` for each turn: all of them come out before any is
-- repeated.
function Dice.take(count: number, turn: number, ...: number): number
	local round = math.floor(turn / count)
	return Dice.shuffle(count, round, ...)[turn % count + 1]
end

return Dice
