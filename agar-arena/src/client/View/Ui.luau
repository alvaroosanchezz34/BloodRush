--!strict
--[[
	Ui
	The pieces with which every part of the interface is built, so all of them look alike.
	Sizes are in the pixels of a 1280 x 720 screen; ScreenController scales them.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)

local create = require(script.Parent.create)
local say = require(script.Parent.say)

local COLORS = Config.Theme.Ui
local FONTS = Config.Theme.Fonts
local WHITE = Color3.new(1, 1, 1)
local CENTER = Vector2.new(0.5, 0.5)
local QUICK = TweenInfo.new(0.15, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
local POP = TweenInfo.new(0.28, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

type Properties = { [string]: any }

local presses: { [GuiObject]: { () -> () } } = {}

local Ui = {
	Clicked = Signal.new(), -- any button has been pressed
	-- What there is to press and what each one does. FocusController presses them for whoever
	-- has a gamepad.
	Presses = presses,
}

local function set(instance: any, properties: Properties)
	for name, value in properties do
		instance[name] = value
	end
end

function Ui.corner(pixels: number): any
	return create("UICorner", { CornerRadius = UDim.new(0, pixels) })
end

-- Completely round ends.
function Ui.pill(): any
	return create("UICorner", { CornerRadius = UDim.new(1, 0) })
end

function Ui.gradient(from: Color3?, to: Color3?): any
	return create("UIGradient", {
		Color = ColorSequence.new(from or COLORS.AccentStart, to or COLORS.AccentEnd),
		Rotation = 15,
	})
end

function Ui.outline(transparency: number?, color: Color3?): any
	return create("UIStroke", {
		Color = color or COLORS.Outline,
		Thickness = 1.5,
		Transparency = transparency or 0.4,
		ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
	})
end

-- An invisible box that only groups what is inside.
function Ui.group(properties: Properties, children: { any }?): any
	local frame = create("Frame", { BackgroundTransparency = 1, BorderSizePixel = 0 }, children)
	set(frame, properties)
	return frame
end

function Ui.panel(properties: Properties, children: { any }?): Frame
	local frame = create("Frame", {
		BackgroundColor3 = COLORS.Panel,
		BackgroundTransparency = COLORS.PanelTransparency,
		BorderSizePixel = 0,
	}, children)
	set(frame, properties)
	return frame
end

function Ui.circle(properties: Properties, children: { any }?): Frame
	local frame = create("Frame", { AnchorPoint = CENTER, BorderSizePixel = 0 }, children)
	Ui.pill().Parent = frame
	set(frame, properties)
	return frame
end

-- Sizes are fixed: letting Roblox size texts by their content is unreliable inside a
-- scaled canvas. A text longer than its label is still drawn complete.
function Ui.text(properties: Properties, children: { any }?): TextLabel
	local label = create("TextLabel", {
		BackgroundTransparency = 1,
		Font = FONTS.Body,
		TextColor3 = COLORS.Text,
		TextSize = 16,
	}, children)
	set(label, properties)
	return label
end

-- A thin dark line around the letters, for texts that are directly over the arena.
function Ui.textShadow(): any
	return create("UIStroke", { Color = COLORS.Shade, Thickness = 1.5, Transparency = 0.5 })
end

-- A thicker one, for the figures that are over a picture.
function Ui.strongShadow(): any
	return create("UIStroke", { Color = COLORS.Shade, Thickness = 2.5, Transparency = 0.15 })
end

-- Something that can be pressed: a button, or a box to write in.
function Ui.addPress(element: GuiObject, act: () -> ())
	local list = presses[element]
	if list == nil then
		list = {}
		presses[element] = list
		element.Destroying:Once(function()
			presses[element] = nil
		end)
	end
	table.insert(list, act)
end

-- What a button does. Its event is not used on its own: a gamepad has to do the same.
function Ui.onPress(button: TextButton, act: () -> ())
	Ui.addPress(button, act)
	button.Activated:Connect(function()
		act()
	end)
end

-- How big a button is: a little more while it is chosen.
local function grow(button: Instance, value: number)
	local scale = button:FindFirstChildOfClass("UIScale")
	if scale then
		TweenService:Create(scale, QUICK, { Scale = value }):Play()
	end
end

function Ui.setHover(button: GuiObject, isOver: boolean)
	grow(button, if isOver then 1.05 else 1)
end

-- Does what a click on it would do.
function Ui.press(element: GuiObject)
	for _, act in presses[element] or {} :: { () -> () } do
		task.spawn(act)
	end
end

-- Whether nothing hides it: neither itself nor what it is inside of, up to `root`. False when
-- it is not inside of it.
function Ui.isShown(element: GuiObject, root: Instance?): boolean
	local current: any = element
	while current and current ~= root and current:IsA("GuiObject") do
		if not current.Visible then
			return false
		end
		current = current.Parent
	end
	return root == nil or current == root
end

-- Grows under the cursor and shrinks while pressed.
local function animate(button: TextButton)
	create("UIScale", { Parent = button })
	local function animateOn(event: RBXScriptSignal, value: number)
		event:Connect(function()
			grow(button, value)
		end)
	end
	animateOn(button.MouseEnter, 1.05)
	animateOn(button.MouseLeave, 1)
	animateOn(button.MouseButton1Down, 0.95)
	animateOn(button.MouseButton1Up, 1.05)
end

-- A button without any look of its own.
function Ui.plainButton(properties: Properties, children: { any }?): TextButton
	local button = create("TextButton", {
		AutoButtonColor = false,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Text = "",
	}, children)
	set(button, properties)
	animate(button)
	Ui.onPress(button, function()
		Ui.Clicked:Fire()
	end)
	return button
end

-- `style` is "Accent" for the main action of a screen and "Quiet" for the others.
function Ui.button(style: string, text: string, properties: Properties): TextButton
	local isAccent = style == "Accent"
	-- The gradient of a button also tints its text, so the text is a separate label.
	local label = Ui.text({
		Name = "Label",
		Size = UDim2.fromScale(1, 1),
		Font = FONTS.Strong,
		TextSize = if isAccent then 24 else 15,
		TextColor3 = if isAccent then COLORS.AccentText else COLORS.Text,
		Text = text,
	})
	local button = Ui.plainButton({
		AnchorPoint = CENTER,
		BackgroundColor3 = if isAccent then WHITE else COLORS.Panel,
		BackgroundTransparency = if isAccent then 0 else COLORS.PanelTransparency,
	}, { Ui.pill(), if isAccent then Ui.gradient() else Ui.outline(), label })
	set(button, properties)
	return button
end

-- A horizontal bar. Returns it and the function that fills it, from 0 to 1.
function Ui.bar(properties: Properties): (Frame, (fraction: number, seconds: number?) -> ())
	local fill = create("Frame", {
		Name = "Fill",
		Size = UDim2.fromScale(0, 1),
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
	}, { Ui.pill(), Ui.gradient() })
	local bar = create("Frame", {
		Name = "Bar",
		BackgroundColor3 = COLORS.Outline,
		BackgroundTransparency = 0.6,
		BorderSizePixel = 0,
	}, { Ui.pill(), fill })
	set(bar, properties)
	return bar,
		function(fraction: number, seconds: number?)
			local size = UDim2.fromScale(math.clamp(fraction, 0, 1), 1)
			if seconds then
				TweenService:Create(fill, TweenInfo.new(seconds, Enum.EasingStyle.Quad), { Size = size }):Play()
			else
				fill.Size = size
			end
		end
end

-- A small mark on the corner of a button: there is something new behind it.
function Ui.dot(properties: Properties): Frame
	local dot = Ui.circle({
		Name = "Dot",
		Position = UDim2.new(1, -7, 0, 7),
		Size = UDim2.fromOffset(13, 13),
		BackgroundColor3 = COLORS.Danger,
		ZIndex = 20,
	}, { create("UIStroke", { Color = COLORS.Shade, Thickness = 2 }) })
	set(dot, properties)
	return dot
end

-- Makes something appear by growing a little until its final scale. `scale` is a UIScale
-- that is inside of it.
function Ui.pop(scale: UIScale, final: number?)
	local target = final or 1
	scale.Scale = 0.86 * target
	TweenService:Create(scale, POP, { Scale = target }):Play()
end

-- 75 seconds: "1:15".
function Ui.duration(seconds: number): string
	local whole = math.floor(seconds)
	return string.format("%d:%02d", math.floor(whole / 60), whole % 60)
end

-- What is left until something changes, from days to seconds: "3 d 4 h", "4:05:12".
function Ui.countdown(seconds: number): string
	local whole = math.max(math.ceil(seconds), 0)
	local hours = math.floor(whole / 3600)
	if hours >= 24 then
		return string.format("%d d %d h", math.floor(hours / 24), hours % 24)
	end
	return string.format("%d:%02d:%02d", hours, math.floor(whole / 60) % 60, whole % 60)
end

-- 12345: "12,345", or with the mark that each language uses.
function Ui.number(value: number): string
	local digits = tostring(math.round(value))
	local text = string.gsub(string.reverse(digits), "(%d%d%d)", "%1 ")
	return (string.gsub(string.reverse(string.gsub(text, " $", "") :: string), " ", say("Thousands")))
end

return Ui
