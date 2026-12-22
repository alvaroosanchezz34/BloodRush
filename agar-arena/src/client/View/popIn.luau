--!strict
--[[
	popIn
	Size of something that has just appeared, from 0 to 1. It overshoots a little before
	settling, for a lively look. `progress` goes from 0 to 1, or beyond.
]]

return function(progress: number): number
	local rest = math.min(progress, 1) - 1
	return 1 + 2.4 * rest ^ 3 + 1.4 * rest ^ 2
end
