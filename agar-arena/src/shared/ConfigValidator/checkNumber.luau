--!strict
--[[
	checkNumber
	Reports a value that is not a number from `min` to `max`, or that is not whole when it has
	to be. Returns true when there is nothing to report.
]]

export type Check = (condition: boolean, message: string) -> ()

return function(check: Check, path: string, value: any, min: number, max: number, isWhole: boolean?): boolean
	local isInside = type(value) == "number" and value >= min and value <= max
	check(isInside, `{path} must be a number from {min} to {max} (got {tostring(value)})`)
	if not isInside or not isWhole then
		return isInside
	end
	check(value % 1 == 0, `{path} must be a whole number (got {value})`)
	return value % 1 == 0
end
