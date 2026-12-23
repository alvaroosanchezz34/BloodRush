--!strict
--[[
	Config.Input
	Keys, gamepads and touch controls. When several keys do the same thing, the player is told
	about the first one of the device that they use.
]]

local Key = Enum.KeyCode

return {
	-- What moves the cells of whoever has a gamepad. It is only here to be shown.
	Move = { Key.Thumbstick1 } :: { EnumItem },
	-- Any of these does the action.
	Split = { Key.Space, Enum.UserInputType.MouseButton1, Key.ButtonA, Key.ButtonR2 } :: { EnumItem },
	Throw = { Key.W, Key.E, Enum.UserInputType.MouseButton2, Key.ButtonX, Key.ButtonL2 } :: { EnumItem },
	-- The answer to an invitation to a group: the mouse and the stick are busy during a match.
	Accept = { Key.Y, Key.ButtonY } :: { EnumItem },
	Decline = { Key.ButtonB } :: { EnumItem },

	-- The interface with a gamepad. Decline also goes back when nobody is asking anything.
	Press = { Key.ButtonA } :: { EnumItem },
	PreviousTab = { Key.ButtonL1 } :: { EnumItem },
	NextTab = { Key.ButtonR1 } :: { EnumItem },

	-- Touch: a joystick that appears under the finger anywhere on the screen.
	Joystick = {
		ScreenFraction = 0.15, -- radius as a fraction of the shorter screen side
		MinRadius = 46, -- pixels
		MaxRadius = 110, -- pixels
		Deadzone = 0.14, -- fraction of the radius
		-- false: lifting the finger stops the cells. true: they keep their last direction.
		KeepDirectionOnRelease = false,
	},

	-- The sticks of a gamepad, from 0 to 1. The left one moves the cells.
	Stick = {
		Deadzone = 0.18, -- they never rest exactly in their centre
		Full = 0.94, -- from here on it is full speed: not all of them reach 1
		Choose = 0.55, -- how far it has to go to choose another button
	},
	-- Choosing another button goes on while the direction is held.
	Repeat = { FirstSeconds = 0.38, Seconds = 0.12 },
	ScrollSpeed = 900, -- pixels of a screen of 1280 x 720 per second, with the right stick
}
