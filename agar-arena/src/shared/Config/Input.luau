--!strict
--[[
	Config.Input
	How the mouse and the touch joystick become a movement direction.
]]

return {
	-- Mouse: distance from the cell to the cursor, measured in cell radii.
	Pointer = {
		Deadzone = 0.2, -- closer than this the cell stops
		FullSpeed = 1.6, -- farther than this the cell moves at full speed
	},

	-- Touch: a joystick that appears under the finger anywhere on the screen.
	Joystick = {
		ScreenFraction = 0.15, -- radius as a fraction of the shorter screen side
		MinRadius = 46, -- pixels
		MaxRadius = 110, -- pixels
		Deadzone = 0.14, -- fraction of the radius
		-- false: lifting the finger stops the cell. true: it keeps its last direction.
		KeepDirectionOnRelease = false,
	},
}
