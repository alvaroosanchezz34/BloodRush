--!strict
--[[
	PointerAim
	Turns the vector from the cell to the mouse cursor into a direction. Close to the cell
	the direction is shorter, which gives fine control and a natural way to stop.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local POINTER = Config.Input.Pointer

local PointerAim = {}

-- `dx, dz` in studs. Returns a vector of length 0 to 1.
function PointerAim.direction(dx: number, dz: number, cellRadius: number): (number, number)
	local distance = math.sqrt(dx * dx + dz * dz)
	local deadzone = POINTER.Deadzone * cellRadius
	if distance <= deadzone then
		return 0, 0
	end
	local fullSpeed = POINTER.FullSpeed * cellRadius
	local throttle = math.min((distance - deadzone) / (fullSpeed - deadzone), 1)
	return dx / distance * throttle, dz / distance * throttle
end

return PointerAim
