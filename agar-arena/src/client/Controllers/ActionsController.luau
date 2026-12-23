--!strict
--[[
	ActionsController
	The two buttons of the touch screens: divide, and throw mass for as long as it is held.
	They are where the right thumb rests; the joystick works with any other finger.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Intent = require(Shared.Simulation.Intent)

local Fader = require(script.Parent.Parent.View.Fader)
local Pictures = require(script.Parent.Parent.View.Pictures)
local Ui = require(script.Parent.Parent.View.Ui)
local say = require(script.Parent.Parent.View.say)
local InputController = require(script.Parent.InputController)
local ScreenController = require(script.Parent.ScreenController)
local WorldController = require(script.Parent.WorldController)

local COLORS = Config.Theme.Ui
local FADE_SECONDS = 0.25
local PRESSED_COLOR = COLORS.AccentStart

local fader: Fader.Fader
local marks: { [string]: (isMarked: boolean) -> () } = {}
local pressed: { [InputObject]: () -> () } = {} -- what to do when each touch ends

local ActionsController = {
	Priority = 53,
}

type Picture = (parent: GuiObject, color: Color3) -> ()

-- `onPress` returns what has to be done when the button is released.
local function newButton(
	name: string,
	x: number,
	y: number,
	size: number,
	picture: Picture,
	onPress: () -> () -> ()
): TextButton
	local icon = Ui.group({
		Name = "Icon",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.42),
		Size = UDim2.fromScale(0.5, 0.5),
	})
	picture(icon, COLORS.AccentStart)
	local outline = Ui.outline(0.25)
	local button = Ui.plainButton({
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -x, 1, -y),
		Size = UDim2.fromOffset(size, size),
		BackgroundColor3 = COLORS.Panel,
		BackgroundTransparency = 0.35,
	}, {
		Ui.pill(),
		outline,
		icon,
		Ui.text({
			Name = "Label",
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.79),
			Size = UDim2.new(1, 0, 0, 14),
			Font = Config.Theme.Fonts.Strong,
			TextSize = 11,
			Text = say(name),
		}),
	})
	local rest = outline.Color -- of its line, when nobody presses it
	marks[name] = function(isMarked: boolean)
		rest = if isMarked then PRESSED_COLOR else COLORS.Outline
		outline.Color, outline.Thickness = rest, if isMarked then 4 else 1.5
	end
	button.InputBegan:Connect(function(input: InputObject)
		if input.UserInputType == Enum.UserInputType.Touch then
			outline.Color = PRESSED_COLOR
			local release = onPress()
			pressed[input] = function()
				outline.Color = rest
				release()
			end
		end
	end)
	return button
end

local function refresh()
	fader:Set(WorldController.Playing and InputController.Scheme == "Touch", FADE_SECONDS)
end

-- Marks one of the buttons, "Split" or "Throw", because somebody has to be told about it.
function ActionsController.Highlight(_self: any, name: string?)
	for each, mark in marks do
		mark(each == name)
	end
end

function ActionsController.Init(_self: any)
	local group = Ui.group({ Name = "Actions", Size = UDim2.fromScale(1, 1) }, {
		newButton("Split", 84, 84, 104, Pictures.divide, function()
			InputController:Press(Intent.SPLIT)
			return function() end
		end),
		newButton("Throw", 196, 66, 82, Pictures.throw, function()
			InputController:Press(Intent.THROW) -- once at least, however short the press is
			InputController:Hold("ThrowButton", true)
			return function()
				InputController:Hold("ThrowButton", false)
			end
		end),
	})
	group.Parent = ScreenController.Canvas
	fader = Fader.new(group)

	-- A finger can slide out of the button before it is lifted.
	UserInputService.InputEnded:Connect(function(input: InputObject)
		local release = pressed[input]
		if release then
			pressed[input] = nil
			release()
		end
	end)
	WorldController.StateChanged:Connect(refresh)
	InputController.SchemeChanged:Connect(refresh)
	refresh()
end

return ActionsController
