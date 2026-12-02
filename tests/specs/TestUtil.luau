--[[
	TestUtil
	Helpers shared by spec files. Not a spec itself (no ".spec" suffix).
]]

local TestUtil = {}

-- Mutable deep copy of a (possibly frozen) config table. Non-table values such as
-- Color3 and EnumItem are immutable and copied by reference.
function TestUtil.deepCopy(value: any): any
	if type(value) ~= "table" then
		return value
	end
	local copy = {}
	for key, child in value do
		copy[key] = TestUtil.deepCopy(child)
	end
	return copy
end

-- True when any message in `errors` contains `fragment` (plain-text match).
function TestUtil.hasError(errors: { string }, fragment: string): boolean
	for _, message in errors do
		if string.find(message, fragment, 1, true) then
			return true
		end
	end
	return false
end

return TestUtil
