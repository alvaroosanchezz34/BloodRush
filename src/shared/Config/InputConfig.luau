--!strict
--[[
	InputConfig
	Default bindings per logical action. Gameplay code never checks raw keys; it asks
	the InputController (Milestone 2) whether an ACTION is active. This keeps keyboard,
	mouse and gamepad support in one place and makes rebinding a data change.

	Each action lists KeyCodes (keyboard + gamepad buttons) and UserInputTypes
	(mouse buttons). Movement axes use MoveKeys / left thumbstick; look uses the mouse /
	right thumbstick.
]]

local Freeze = require(script.Parent.Parent.Util.Freeze)

export type Binding = {
	Keys: { Enum.KeyCode },
	Inputs: { Enum.UserInputType },
}

local function bind(keys: { Enum.KeyCode }, inputs: { Enum.UserInputType }?): Binding
	return { Keys = keys, Inputs = inputs or {} }
end

local InputConfig = {
	Actions = {
		Jump = bind({ Enum.KeyCode.Space, Enum.KeyCode.ButtonA }),
		Slide = bind({ Enum.KeyCode.LeftControl, Enum.KeyCode.C, Enum.KeyCode.ButtonB }),
		Dash = bind({ Enum.KeyCode.LeftShift, Enum.KeyCode.ButtonL1 }),
		Fire = bind({ Enum.KeyCode.ButtonR2 }, { Enum.UserInputType.MouseButton1 }),
		AltFire = bind({ Enum.KeyCode.ButtonL2 }, { Enum.UserInputType.MouseButton2 }),
		Parry = bind({ Enum.KeyCode.F, Enum.KeyCode.ButtonR1 }),
		Reload = bind({ Enum.KeyCode.R, Enum.KeyCode.ButtonX }),
		Weapon1 = bind({ Enum.KeyCode.One }),
		Weapon2 = bind({ Enum.KeyCode.Two }),
		Weapon3 = bind({ Enum.KeyCode.Three }),
		NextWeapon = bind({ Enum.KeyCode.ButtonY }), -- mouse wheel handled by the controller
		Restart = bind({ Enum.KeyCode.Backspace, Enum.KeyCode.ButtonSelect }),
		-- Escape is reserved by the Roblox core menu and cannot be bound reliably.
		Pause = bind({ Enum.KeyCode.P, Enum.KeyCode.ButtonStart }),
		ToggleDebug = bind({ Enum.KeyCode.F3 }), -- movement telemetry overlay
	},

	-- Keyboard movement keys. Gamepad movement uses the left thumbstick.
	MoveKeys = {
		Forward = { Enum.KeyCode.W },
		Back = { Enum.KeyCode.S },
		Left = { Enum.KeyCode.A },
		Right = { Enum.KeyCode.D },
	},

	Look = {
		MouseSensitivity = 0.2, -- degrees per pixel before the user's Roblox sensitivity
		GamepadSpeed = 260, -- degrees per second at full stick deflection
		GamepadDeadzone = 0.15,
		GamepadExponent = 1.8, -- response curve for fine aim near the centre
		InvertY = false,
	},
}

return Freeze.deep(InputConfig)
