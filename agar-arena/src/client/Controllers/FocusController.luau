--!strict
--[[
	FocusController
	The interface with a gamepad. One of the buttons of the screen is chosen; the left stick
	or the cross choose another one, A presses it, B goes back, L1 and R1 change the part of a
	window and the right stick moves what does not fit.

	Roblox has a navigation of its own. This one is used instead because that one has had
	trouble with the buttons that a list has out of view, and because it could not be tested
	without a console. It only looks at where the buttons are.
]]

local GuiService = game:GetService("GuiService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)

local Scroll = require(script.Parent.Parent.View.Scroll)
local Tabs = require(script.Parent.Parent.View.Tabs)
local Ui = require(script.Parent.Parent.View.Ui)
local areaOf = require(script.Parent.Parent.View.areaOf)
local create = require(script.Parent.Parent.View.create)
local InputController = require(script.Parent.InputController)
local MenuController = require(script.Parent.MenuController)
local PartyViewController = require(script.Parent.PartyViewController)
local RewardController = require(script.Parent.RewardController)

local INPUT = Config.Input
-- Seconds that a screen has to be there before it can be used. After a life it is longer: the
-- player could still be pressing the buttons of the game.
local PAUSE = { AfterLife = 0.9, Other = 0.3 }
local MARGIN = 14 -- pixels around the chosen button that are also shown
local STEP = 90 -- pixels that a text moves when there is nothing to choose
local CROSS: { [Enum.KeyCode]: Vector2 } = {
	[Enum.KeyCode.DPadUp] = Vector2.new(0, -1),
	[Enum.KeyCode.DPadDown] = Vector2.new(0, 1),
	[Enum.KeyCode.DPadLeft] = Vector2.new(-1, 0),
	[Enum.KeyCode.DPadRight] = Vector2.new(1, 0),
}

-- The screens that are one over another, and what was chosen in each one.
type Layer = { Root: GuiObject, Chosen: GuiObject? }

local layers: { Layer } = {}
local mark: Frame? = nil -- around the chosen one

local FocusController = {
	Priority = 70,
	Chosen = nil :: GuiObject?,
	_pause = 0, -- seconds until the screen can be used
	_direction = Vector2.zero, -- in which the player is moving
	_wait = 0, -- seconds until it moves again
}

-- The scrolling frames where it is, from the smallest one.
local function listsOf(element: GuiObject, root: GuiObject): { ScrollingFrame }
	local lists: { ScrollingFrame } = {}
	local current: any = element.Parent
	while current and current ~= root do
		if current:IsA("ScrollingFrame") then
			table.insert(lists, current)
		end
		current = current.Parent
	end
	return lists
end

-- Whether it can be seen without moving anything but `scope`, a list where it is.
local function isInView(element: GuiObject, root: GuiObject, scope: GuiObject): boolean
	for _, list in listsOf(element, root) do
		if (list :: GuiObject) == scope then
			return true
		elseif not Scroll.isSeen(list, element) then
			return false
		end
	end
	return true
end

-- Everything that can be chosen in a screen, or in a part of it.
local function candidates(root: GuiObject, scope: GuiObject): { GuiObject }
	local list: { GuiObject } = {}
	for element in Ui.Presses do
		if element ~= root and element:IsDescendantOf(scope) and Ui.isShown(element, root) then
			if isInView(element, root, scope) then
				table.insert(list, element)
			end
		end
	end
	return list
end

-- The two sides of something in a direction, and those of the other axis.
local function sidesOf(element: GuiObject, direction: Vector2): (number, number, number, number)
	local from, size = areaOf(element)
	local to = from + size
	if direction.X > 0 then
		return from.X, to.X, from.Y, to.Y
	elseif direction.X < 0 then
		return -to.X, -from.X, from.Y, to.Y
	elseif direction.Y > 0 then
		return from.Y, to.Y, from.X, to.X
	end
	return -to.Y, -from.Y, from.X, to.X
end

-- How far another one is in a direction. nil when it is not in that direction.
local function distance(from: GuiObject, to: GuiObject, direction: Vector2): number?
	local near, far, first, last = sidesOf(from, direction)
	local toNear, toFar, toFirst, toLast = sidesOf(to, direction)
	local aside = math.max(toFirst - last, first - toLast, 0)
	-- What is right in front can begin before the end of this one. What is to a side cannot:
	-- otherwise the cross of a window, over a column, would be on the right of all of it. The
	-- chosen one is a little bigger than its place.
	local shared = if aside == 0 then math.min(far - near, toFar - toNear) / 2 else 0.05 * (far - near) + 1
	if toFar <= far + 1 or toNear < far - shared then
		return nil
	end
	-- And what is in front goes before what is nearer but to a side.
	local offset = math.abs(toFirst + toLast - first - last) / 2
	return math.max(toNear - far, 0) + 3 * aside + 0.2 * offset
end

-- The one that comes next, first in the list where the chosen one is, and then out of it.
local function find(root: GuiObject, from: GuiObject, direction: Vector2): GuiObject?
	local scopes: { GuiObject } = listsOf(from, root) :: any
	table.insert(scopes, root)
	for _, scope in scopes do
		local best: GuiObject?, least = nil, math.huge
		for _, element in candidates(root, scope) do
			local far = if element ~= from then distance(from, element, direction) else nil
			if far and far < least then
				best, least = element, far
			end
		end
		if best then
			return best
		end
	end
	return nil
end

-- The one to begin with: the most important one and, among those that are as important, the
-- first one that would be read.
local function first(root: GuiObject): GuiObject?
	local best: GuiObject? = nil
	for _, element in candidates(root, root) do
		if best == nil then
			best = element
			continue
		end
		local order = element.SelectionOrder - best.SelectionOrder
		local place, bestPlace = areaOf(element), areaOf(best)
		local down, right = place.Y - bestPlace.Y, place.X - bestPlace.X
		if order < 0 or (order == 0 and (down < -1 or (down <= 1 and right < 0))) then
			best = element
		end
	end
	return best
end

local function middleOf(element: GuiObject): Vector2
	local place, size = areaOf(element)
	return place + size / 2
end

-- The nearest one to something that cannot be chosen any more.
local function nearest(root: GuiObject, lost: GuiObject): GuiObject?
	local place = middleOf(lost)
	local best: GuiObject?, least = nil, math.huge
	for _, element in candidates(root, root) do
		local far = (middleOf(element) - place).Magnitude
		if far < least then
			best, least = element, far
		end
	end
	return best
end

local function newMark(): Frame
	return create("Frame", {
		Name = "Focus",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.new(1, -3, 1, -3), -- its line goes outwards and lists cut what is out of them
		BackgroundTransparency = 1,
		ZIndex = 60,
	}, {
		create("UICorner", {}),
		create("UIStroke", {
			Color = Config.Theme.Ui.Text,
			Thickness = 3,
			ApplyStrokeMode = Enum.ApplyStrokeMode.Border,
		}),
	})
end

-- Marks another one, or none.
function FocusController._mark(self: any, element: GuiObject?)
	if element == self.Chosen then
		return
	elseif self.Chosen then
		Ui.setHover(self.Chosen, false)
	end
	self.Chosen = element
	if element == nil then
		if mark then
			mark.Parent = nil
		end
		return
	end
	if mark == nil or mark.Parent == nil then
		-- It is destroyed with the button that had it.
		mark = newMark()
	end
	local corner = element:FindFirstChildOfClass("UICorner")
	local frame = mark :: Frame
	(frame:FindFirstChildOfClass("UICorner") :: any).CornerRadius = if corner
		then (corner :: any).CornerRadius
		else UDim.new(0, 4)
	frame.Parent = element
	Ui.setHover(element, true)
end

function FocusController._choose(self: any, element: GuiObject)
	layers[#layers].Chosen = element
	self:_mark(element)
end

-- Chooses it and makes sure that it can be seen.
function FocusController._goTo(self: any, element: GuiObject)
	self:_choose(element)
	for _, list in listsOf(element, layers[#layers].Root) do
		Scroll.show(list, element, MARGIN)
	end
end

-- The list that the right stick moves: that of the chosen one, or the first one that has
-- something out of view.
local function movable(root: GuiObject, chosen: GuiObject?): ScrollingFrame?
	local lists: { ScrollingFrame } = if chosen then listsOf(chosen, root) else {} :: { any }
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("ScrollingFrame") then
			table.insert(lists, descendant :: any)
		end
	end
	for _, list in lists do
		if Ui.isShown(list, root) and Scroll.isLonger(list) then
			return list
		end
	end
	return nil
end

function FocusController._move(self: any, direction: Vector2)
	local root = layers[#layers].Root
	local chosen: GuiObject? = self.Chosen
	if chosen == nil then
		return
	end
	local found = find(root, chosen, direction)
	if found then
		self:_goTo(found)
		return
	end
	local list = movable(root, chosen)
	if list then
		Scroll.push(list, direction * STEP)
	end
end

-- Whether the player can use what is on screen.
function FocusController._isReady(self: any): boolean
	return #layers > 0 and self._pause <= 0
end

local function writing(): TextBox?
	return UserInputService:GetFocusedTextBox()
end

local function goBack()
	if RewardController.Showing then
		RewardController:Continue()
	else
		MenuController:Back()
	end
end

local function turn(step: number)
	local root = layers[#layers].Root
	for _, tabs in Tabs.All do
		local button = tabs.Buttons[1]
		if button:IsDescendantOf(root) and Ui.isShown(button, root) then
			FocusController:_goTo(tabs.Turn(step))
			return
		end
	end
end

local function onButton(key: Enum.KeyCode)
	local box = writing()
	if box then
		if table.find(INPUT.Press, key) or table.find(INPUT.Decline, key) then
			box:ReleaseFocus(table.find(INPUT.Press, key) ~= nil)
		end
		return
	elseif table.find(INPUT.Decline, key) and PartyViewController:Decline() then
		return -- that can also be in the middle of a match
	elseif not FocusController:_isReady() then
		return
	end
	local chosen: GuiObject? = FocusController.Chosen
	if CROSS[key] then
		FocusController._direction, FocusController._wait = CROSS[key], INPUT.Repeat.FirstSeconds
		FocusController:_move(CROSS[key])
	elseif table.find(INPUT.Decline, key) then
		goBack()
	elseif table.find(INPUT.PreviousTab, key) then
		turn(-1)
	elseif table.find(INPUT.NextTab, key) then
		turn(1)
	elseif table.find(INPUT.Press, key) then
		if chosen then
			Ui.press(chosen)
		elseif RewardController.Showing then
			RewardController:Continue()
		end
	end
end

-- Where the player is pointing at: one of the four directions, or none.
local function directionNow(): Vector2
	for key, direction in CROSS do
		if InputController:IsHeld(key) then
			return direction
		end
	end
	local x, y = InputController:GetStick(true)
	if math.max(math.abs(x), math.abs(y)) < INPUT.Stick.Choose then
		return Vector2.zero
	end
	return if math.abs(x) > math.abs(y) then Vector2.new(math.sign(x), 0) else Vector2.new(0, math.sign(y))
end

-- The screens that there are now. What was chosen in the one that comes back is chosen again.
function FocusController._follow(self: any, root: GuiObject?)
	local top = layers[#layers]
	if (if top then top.Root else nil) == root then
		return
	elseif root == nil then
		self:_mark(nil)
		table.clear(layers)
		return
	end
	self._pause = if top then PAUSE.Other else PAUSE.AfterLife
	self:_mark(nil)
	for index, layer in layers do
		if layer.Root == root then
			for last = #layers, index + 1, -1 do
				layers[last] = nil
			end
			return
		end
	end
	table.insert(layers, { Root = root, Chosen = nil })
end

function FocusController.Init(_self: any)
	GuiService.GuiNavigationEnabled = false
	GuiService.AutoSelectGuiEnabled = false
	InputController.ButtonPressed:Connect(onButton)
end

function FocusController.Update(self: any, dt: number)
	local root: GuiObject? = nil
	if InputController.Scheme == "Gamepad" then
		root = RewardController:Root() or MenuController:Root()
	end
	self:_follow(root)
	if root == nil then
		return
	end
	self._pause -= dt
	if self._pause > 0 or writing() then
		return
	end

	local chosen: GuiObject? = self.Chosen
	local layer = layers[#layers]
	if chosen == nil or not Ui.isShown(chosen, root) then
		-- It has just appeared, or what was chosen is not there any more.
		local found = if chosen
			then nearest(root, chosen)
			elseif layer.Chosen and Ui.isShown(layer.Chosen, root) then layer.Chosen
			else first(root)
		if found then
			self:_goTo(found)
		else
			self:_mark(nil)
		end
	end

	local direction = directionNow()
	if direction ~= self._direction then
		self._direction, self._wait = direction, INPUT.Repeat.FirstSeconds
		if direction ~= Vector2.zero then
			self:_move(direction)
		end
	elseif direction ~= Vector2.zero then
		self._wait -= dt
		if self._wait <= 0 then
			self._wait += INPUT.Repeat.Seconds
			self:_move(direction)
		end
	end

	local x, y = InputController:GetStick(false)
	if x ~= 0 or y ~= 0 then
		local list = movable(root, self.Chosen)
		if list then
			Scroll.push(list, Vector2.new(x, y) * INPUT.ScrollSpeed * dt)
		end
		-- What is chosen has to be in view.
		chosen = self.Chosen
		if chosen and not isInView(chosen, root, root) then
			local found = nearest(root, chosen)
			if found then
				self:_choose(found)
			end
		end
	end
end

return FocusController
