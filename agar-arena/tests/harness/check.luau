--[[
	check
	Assertions for the specs. Each one raises an error with a readable message.
]]

local check = {}

local function fail(message: string)
	error(message, 3)
end

local function describe(value: any): string
	return if type(value) == "string" then `"{value}"` else tostring(value)
end

function check.that(condition: any, message: string)
	if not condition then
		fail(message)
	end
end

function check.equal(actual: any, expected: any, what: string?)
	if actual ~= expected then
		fail(`{what or "value"}: expected {describe(expected)}, got {describe(actual)}`)
	end
end

function check.near(actual: number, expected: number, tolerance: number, what: string?)
	-- Written so that NaN fails too.
	if not (math.abs(actual - expected) <= tolerance) then
		fail(`{what or "value"}: expected {expected} +- {tolerance}, got {actual}`)
	end
end

function check.between(actual: number, low: number, high: number, what: string?)
	if not (actual >= low and actual <= high) then
		fail(`{what or "value"}: expected from {low} to {high}, got {actual}`)
	end
end

function check.throws(callback: () -> ...any, what: string?)
	if pcall(callback) then
		fail(`{what or "call"}: expected an error`)
	end
end

return check
