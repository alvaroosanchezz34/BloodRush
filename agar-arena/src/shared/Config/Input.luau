--!strict
--[[
	Config.Input
	Keys and touch controls.
]]

return {
	-- Any of these does the action.
	Split = { Enum.KeyCode.Space, Enum.UserInputType.MouseButton1 } :: { EnumItem },
	Throw = { Enum.KeyCode.W, Enum.KeyCode.E, Enum.UserInputType.MouseButton2 } :: { EnumItem },
	AcceptInvitation = Enum.KeyCode.Y, -- to a group; the mouse is busy during a match

	-- Touch: a joystick that appears under the finger anywhere on the screen.
	Joystick = {
		ScreenFraction = 0.15, -- radius as a fraction of the shorter screen side
		MinRadius = 46, -- pixels
		MaxRadius = 110, -- pixels
		Deadzone = 0.14, -- fraction of the radius
		-- false: lifting the finger stops the cells. true: they keep their last direction.
		KeepDirectionOnRelease = false,
	},
}
