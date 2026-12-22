--!strict
--[[
	Intent
	What a player wants during one tick: a place of the arena to go to and the actions to
	do. It is the only thing that a client says about its cells.
]]

export type Intent = {
	X: number,
	Z: number,
	Actions: number, -- sum of the constants below
}

local Intent = {
	SPLIT = 1,
	THROW = 2,
	ALL = 3,
}

function Intent.has(actions: number, action: number): boolean
	return bit32.btest(actions, action)
end

return Intent
