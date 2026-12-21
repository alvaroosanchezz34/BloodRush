--!strict
--[[
	Freeze
	Deep-freezes tables. Writing to a frozen table raises an error, so an accidental
	change to a configuration value surfaces immediately.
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
