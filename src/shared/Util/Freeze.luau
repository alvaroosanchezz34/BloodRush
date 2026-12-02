--!strict
--[[
	Freeze
	Deep-freezes configuration tables so no system can mutate tuning values at runtime.
	Mutating a frozen table raises an error, which surfaces accidental writes immediately.
]]

local Freeze = {}

function Freeze.deep<T>(value: T): T
	if type(value) == "table" then
		local tbl = (value :: any) :: { [any]: any }
		if not table.isfrozen(tbl) then
			for _, child in tbl do
				Freeze.deep(child)
			end
			table.freeze(tbl)
		end
	end
	return value
end

return Freeze
