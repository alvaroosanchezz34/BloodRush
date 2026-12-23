--!strict
--[[
	Scroll
	Where the content of a scrolling frame is, and how to move it until something is in view.

	Everything here is in the pixels of the interface, and it is measured. CanvasPosition is
	not used to know where things are: nothing says whether Roblox counts it in the pixels of
	the interface or in those of the screen, which are not the same when it is enlarged.
]]

local Ui = require(script.Parent.Ui)
local areaOf = require(script.Parent.areaOf)
local create = require(script.Parent.create)

local RULER = 100 -- pixels of the frame that measures
local SPEED = 16 -- how fast it gets to where it has to go: what is left is 2.7 times less in 1 / SPEED seconds
local MOST = 0.5 -- of what is left, in a frame: it must not go past it with either unit
local SECONDS = 0.7 -- at the most, for it to get there

type Goal = { Place: Vector2, Time: number }
type Watch = { Place: Vector2?, Moved: (place: Vector2) -> () }

local goals: { [ScrollingFrame]: Goal } = {}
local watches: { [ScrollingFrame]: Watch } = {}

local Scroll = {}

-- An invisible frame in the corner of the content.
local function originOf(list: ScrollingFrame): Frame
	local found = list:FindFirstChild("Origin")
	if found then
		return found :: Frame
	end
	return create("Frame", {
		Name = "Origin",
		Size = UDim2.fromOffset(RULER, 0),
		BackgroundTransparency = 1,
		Parent = list,
	})
end

-- What is seen of a list, in the pixels of the interface: the place of its content that is in
-- the upper left corner and how much fits. And how many pixels of the screen each one takes.
local function look(list: ScrollingFrame): (Vector2, Vector2, number)
	local start, ruler = areaOf(originOf(list))
	local corner, size = areaOf(list)
	local scale = if ruler.X > 0 then ruler.X / RULER else 1
	return (corner - start) / scale, size / scale, scale
end

-- How far the content can go.
local function lastOf(list: ScrollingFrame, view: Vector2): Vector2
	local size = list.CanvasSize
	return Vector2.new(math.max(size.X.Offset - view.X, 0), math.max(size.Y.Offset - view.Y, 0))
end

local function clamp(place: Vector2, last: Vector2): Vector2
	return Vector2.new(math.clamp(place.X, 0, last.X), math.clamp(place.Y, 0, last.Y))
end

-- Calls that function whenever the content is in another place.
function Scroll.watch(list: ScrollingFrame, moved: (place: Vector2) -> ())
	watches[list] = { Place = nil, Moved = moved }
end

-- Moves the content, in a moment, until that place is in the corner.
function Scroll.to(list: ScrollingFrame, place: Vector2)
	goals[list] = { Place = place, Time = 0 }
end

-- Moves the content right now.
function Scroll.push(list: ScrollingFrame, pixels: Vector2)
	goals[list] = nil
	local at, view, scale = look(list)
	list.CanvasPosition += (clamp(at + pixels, lastOf(list, view)) - at) * scale
end

local function fit(at: number, view: number, from: number, size: number): number
	if from < at or size > view then
		return from
	end
	return math.max(at, from + size - view)
end

-- Moves the content as little as it takes to see all of an element, with a margin around it.
function Scroll.show(list: ScrollingFrame, element: GuiObject, margin: number)
	local at, view, scale = look(list)
	local start = areaOf(originOf(list))
	local corner, size = areaOf(element)
	local from = (corner - start) / scale - Vector2.new(margin, margin)
	size = size / scale + 2 * Vector2.new(margin, margin)
	local goal = goals[list]
	at = if goal then goal.Place else at
	local place = Vector2.new(fit(at.X, view.X, from.X, size.X), fit(at.Y, view.Y, from.Y, size.Y))
	Scroll.to(list, clamp(place, lastOf(list, view)))
end

-- Whether the middle of an element is inside of the frame.
function Scroll.isSeen(list: ScrollingFrame, element: GuiObject): boolean
	local corner, view = areaOf(list)
	local from, size = areaOf(element)
	local middle = from + size / 2 - corner
	return middle.X >= 0 and middle.X <= view.X and middle.Y >= 0 and middle.Y <= view.Y
end

-- Whether there is more than what fits.
function Scroll.isLonger(list: ScrollingFrame): boolean
	local _, view = look(list)
	return lastOf(list, view).Magnitude > 1
end

function Scroll.update(dt: number)
	for list, goal in goals do
		goal.Time += dt
		local at, view, scale = look(list)
		local rest = clamp(goal.Place, lastOf(list, view)) - at
		if rest.Magnitude < 0.75 or goal.Time > SECONDS then
			goals[list] = nil
		else
			list.CanvasPosition += rest * scale * math.min(1 - math.exp(-SPEED * dt), MOST)
		end
	end
	for list, watch in watches do
		if Ui.isShown(list) then
			local place = look(list)
			if place ~= watch.Place then
				watch.Place = place
				watch.Moved(place)
			end
		end
	end
end

return Scroll
