--[[
	layout
	Where each piece of interface ends up on the screen, computed with the same rules as
	Roblox: position, size, anchor and UIScale. The emulator has no layout of its own.
]]

local layout = {
	-- Nothing says whether Roblox counts CanvasPosition in the pixels of the screen or in
	-- those of an interface that has been enlarged. The game has to work with both.
	CanvasInScreenPixels = true,
}

export type Box = {
	Instance: any,
	Left: number,
	Top: number,
	Right: number,
	Bottom: number,
	Scale: number, -- of all the UIScale above it and its own
}

-- In the order in which they are drawn: the ones with a higher ZIndex go over their siblings.
local function inOrder(parent: any): { any }
	local children, places = {}, {}
	for index, child in parent:GetChildren() do
		if child:IsA("GuiObject") and child.Visible then
			table.insert(children, child)
			places[child] = index
		end
	end
	table.sort(children, function(a: any, b: any)
		return if a.ZIndex ~= b.ZIndex then a.ZIndex < b.ZIndex else places[a] < places[b]
	end)
	return children
end

local function boxOf(gui: any, parent: Box): Box
	local own = gui:FindFirstChildOfClass("UIScale")
	local scale = parent.Scale * (if own then own.Scale else 1)
	local width, height = parent.Right - parent.Left, parent.Bottom - parent.Top
	local ratio = scale / parent.Scale
	local sizeX = width * gui.Size.X.Scale * ratio + gui.Size.X.Offset * scale
	local sizeY = height * gui.Size.Y.Scale * ratio + gui.Size.Y.Offset * scale
	-- Its own scale does not move it: it grows from its anchor.
	local x = parent.Left + width * gui.Position.X.Scale + gui.Position.X.Offset * parent.Scale
	local y = parent.Top + height * gui.Position.Y.Scale + gui.Position.Y.Offset * parent.Scale
	local left, top = x - sizeX * gui.AnchorPoint.X, y - sizeY * gui.AnchorPoint.Y
	return { Instance = gui, Left = left, Top = top, Right = left + sizeX, Bottom = top + sizeY, Scale = scale }
end

-- Where the children of something are placed: for a scrolling frame it is its canvas, which is
-- never smaller than the frame.
local function insideOf(gui: any, box: Box): Box
	if not gui:IsA("ScrollingFrame") then
		return box
	end
	local unit = if layout.CanvasInScreenPixels then 1 else box.Scale
	local left, top = box.Left - gui.CanvasPosition.X * unit, box.Top - gui.CanvasPosition.Y * unit
	return {
		Instance = gui,
		Left = left,
		Top = top,
		Right = left + math.max(gui.CanvasSize.X.Offset * box.Scale, box.Right - box.Left),
		Bottom = top + math.max(gui.CanvasSize.Y.Offset * box.Scale, box.Bottom - box.Top),
		Scale = box.Scale,
	}
end

local function measure(gui: any, parent: Box, list: { Box })
	local box = boxOf(gui, parent)
	table.insert(list, box)
	local inside = insideOf(gui, box)
	for _, child in inOrder(gui) do
		measure(child, inside, list)
	end
end

local function screenOf(screenGui: any): Box
	local size = screenGui.AbsoluteSize
	return { Instance = screenGui, Left = 0, Top = 0, Right = size.X, Bottom = size.Y, Scale = 1 }
end

-- The box of something, visible or not.
function layout.box(gui: any): Box
	local parent = gui.Parent
	if parent and parent:IsA("GuiObject") then
		return boxOf(gui, insideOf(parent, layout.box(parent)))
	elseif parent and parent:IsA("ScreenGui") then
		return boxOf(gui, screenOf(parent))
	end
	return boxOf(gui, { Instance = gui, Left = 0, Top = 0, Right = 0, Bottom = 0, Scale = 1 })
end

-- Whether all of something that is inside of a scrolling frame can be seen in it. What is
-- chosen is a little bigger than its place.
function layout.isInView(list: any, gui: any): boolean
	local frame, box = layout.box(list), layout.box(gui)
	local wide, tall = 0.03 * (box.Right - box.Left) + 1, 0.03 * (box.Bottom - box.Top) + 1
	return box.Left >= frame.Left - wide
		and box.Right <= frame.Right + wide
		and box.Top >= frame.Top - tall
		and box.Bottom <= frame.Bottom + tall
end

-- How far a list has been moved down, in the pixels of the interface.
function layout.scrolled(list: any): number
	local frame = layout.box(list)
	local first = list:FindFirstChildWhichIsA("GuiObject")
	local top = first.Position.Y.Offset - first.AnchorPoint.Y * first.Size.Y.Offset
	return top - (layout.box(first).Top - frame.Top) / frame.Scale
end

-- Every visible piece inside a ScreenGui of this client, in the pixels of its screen and in
-- the order in which they are drawn.
function layout.of(screenGui: any): { Box }
	local list: { Box } = {}
	local all = screenOf(screenGui)
	for _, child in inOrder(screenGui) do
		measure(child, all, list)
	end
	return list
end

-- What receives a click in the middle of a button: itself, unless something else is over it.
-- What can be scrolled can be put in view, so for that it is asked about all of the list.
function layout.reached(screenGui: any, button: any): any
	local outer, ancestor = button, button.Parent
	while ancestor ~= screenGui do
		if ancestor:IsA("ScrollingFrame") then
			outer = ancestor
		end
		ancestor = ancestor.Parent
	end
	local list = layout.of(screenGui)
	local box = layout.find(list, outer)
	local x, y = (box.Left + box.Right) / 2, (box.Top + box.Bottom) / 2
	local reached = nil
	for _, other in list do
		local isThere = x >= other.Left and x <= other.Right and y >= other.Top and y <= other.Bottom
		local isSolid = other.Instance.Active or other.Instance:IsA("GuiButton")
		if isThere and (isSolid or other.Instance:IsA("ScrollingFrame")) then
			reached = other.Instance
		end
	end
	if reached == outer or (reached and reached:IsDescendantOf(outer)) then
		return button
	end
	return reached
end

-- The box of one instance.
function layout.find(list: { Box }, instance: any): Box
	for _, box in list do
		if box.Instance == instance then
			return box
		end
	end
	error(`{instance:GetFullName()} is not visible`)
end

-- Whether two boxes share more than a pixel, which can be the result of rounding.
function layout.overlap(a: Box, b: Box): boolean
	return math.min(a.Right, b.Right) - math.max(a.Left, b.Left) > 1
		and math.min(a.Bottom, b.Bottom) - math.max(a.Top, b.Top) > 1
end

-- Problems ----------------------------------------------------------------------

-- Average width of a letter of each font, compared with its size. Measured on the same
-- fonts with texts like these; it is an estimate with some margin.
local WIDTHS = { GothamBlack = 0.74, GothamBold = 0.64, GothamMedium = 0.6 }
local LINE_HEIGHT = 1.15 -- compared with the size of the letters
local LETTER_HEIGHT = 0.8 -- what they cover of it
local LEAST_BUTTON, LEAST_LETTERS = 26, 8 -- pixels

-- What the letters of a label cover, and how many of its lines do not fit in it.
local function extent(box: Box): (Box, number)
	local label = box.Instance
	local width, height = box.Right - box.Left, box.Bottom - box.Top
	local size = label.TextSize * box.Scale
	local length, lines = 0, 0
	for _, paragraph in string.split(label.Text, "\n") do
		local each = (utf8.len(paragraph) or 0) * size * WIDTHS[label.Font.Name]
		length = math.max(length, each)
		-- Lines are cut between words, so part of each one is lost.
		lines += if each <= width or not label.TextWrapped then 1 else math.ceil(each / (width * 0.92))
	end
	local fits = if label.TextWrapped then math.max(math.floor(height / size / LINE_HEIGHT), 1) else 1
	local wide = if label.TextWrapped then math.min(length, width) else length
	if label.TextTruncate.Name ~= "None" then
		wide = math.min(wide, width)
	end
	local tall = size * ((lines - 1) * LINE_HEIGHT + LETTER_HEIGHT)
	local alignX, alignY = label.TextXAlignment.Name, label.TextYAlignment.Name
	local left = if alignX == "Left"
		then box.Left
		elseif alignX == "Right" then box.Right - wide
		else (box.Left + box.Right - wide) / 2
	local top = if alignY == "Top"
		then box.Top + size * (1 - LETTER_HEIGHT) / 2
		elseif alignY == "Bottom" then box.Bottom - tall
		else (box.Top + box.Bottom - tall) / 2
	local covered: Box =
		{ Instance = label, Left = left, Top = top, Right = left + wide, Bottom = top + tall, Scale = box.Scale }
	return covered, math.max(lines - fits, 0)
end

-- Whether a text has the name of somebody: only those can be longer than their place.
local function isName(client: any, text: string): boolean
	for _, contender in client:Require("Client/Controllers/WorldController").Contenders do
		if string.find(text, contender.Name, 1, true) then
			return true
		end
	end
	return false
end

-- Everything that is wrong with what a client has on screen inside `root`, which can be its
-- canvas: something out of the screen, too small, cut, or over something else that has to be
-- read or pressed.
function layout.problems(client: any, root: any): { string }
	local gui = client.Player.PlayerGui.Hud
	local problems = {}
	local solid: { Box } = {} -- letters and buttons
	local areas: { [Box]: any } = {} -- the scrolling frame where each one is
	local screen = gui.AbsoluteSize
	local function say(text: string, ...: any)
		table.insert(problems, string.format(text, ...))
	end
	for _, box in layout.of(gui) do
		local instance = box.Instance
		if instance ~= root and not instance:IsDescendantOf(root) then
			continue
		end
		local area = instance:FindFirstAncestorOfClass("ScrollingFrame")
		local name = instance:GetFullName():match("Canvas%.(.*)$") or instance.Name
		if area == nil and (box.Left < -1 or box.Top < -1 or box.Right > screen.X + 1 or box.Bottom > screen.Y + 1) then
			say("%s is out of the screen (%.0f %.0f %.0f %.0f)", name, box.Left, box.Top, box.Right, box.Bottom)
		end
		local covered: Box? = nil
		if instance:IsA("GuiButton") and instance ~= root then
			covered = box
			local smallest = math.min(box.Right - box.Left, box.Bottom - box.Top)
			if smallest < LEAST_BUTTON then
				say("%s is only %.0f pixels big", name, smallest)
			end
		elseif instance:IsA("TextLabel") and instance.Text ~= "" then
			local extra
			covered, extra = extent(box)
			local width = box.Right - box.Left
			local length = (covered :: Box).Right - (covered :: Box).Left
			if instance.TextSize * box.Scale < LEAST_LETTERS then
				say("%s: %q has letters of %.1f pixels", name, instance.Text, instance.TextSize * box.Scale)
			end
			if instance.TextTruncate.Name ~= "None" then
				local whole = (utf8.len(instance.Text) or 0)
					* instance.TextSize
					* WIDTHS[instance.Font.Name]
					* box.Scale
				if whole > width + 1 and not isName(client, instance.Text) then
					say("%s: %q is cut", name, instance.Text)
				end
			elseif extra > 0 then
				say("%s: %q needs %d more lines", name, instance.Text, extra)
			elseif length > width + 1 then
				say("%s: %q needs %.0f pixels and has %.0f", name, instance.Text, length, width)
			end
		elseif instance:IsA("ScrollingFrame") or instance:IsA("ImageLabel") then
			covered = box
		end
		if covered then
			table.insert(solid, covered)
			areas[covered] = area
		end
	end
	-- The messages that go away by themselves can be over anything. An invitation waits for an
	-- answer: it can only hide a title.
	local canvas = client.Player.PlayerGui.Hud.Canvas
	local function canHide(below: any, above: any): boolean
		local isTitle = below.Name == "Title" or below.Name == "Heading"
		return above:IsDescendantOf(canvas.Toast) or (isTitle and above:IsDescendantOf(canvas.Invitation))
	end
	for index, a in solid do
		for other = index + 1, #solid do
			local b = solid[other]
			local related = a.Instance:IsDescendantOf(b.Instance) or b.Instance:IsDescendantOf(a.Instance)
			related = related or canHide(a.Instance, b.Instance)
			-- What is inside of a scrolling frame can be hidden by its edges.
			if areas[a] == areas[b] and not related and layout.overlap(a, b) then
				local text = if b.Instance:IsA("TextLabel") then ` "{b.Instance.Text}"` else ""
				say(
					"%s%s is over %s",
					b.Instance:GetFullName():match("Canvas%.(.*)$"),
					text,
					a.Instance:GetFullName():match("Canvas%.(.*)$")
				)
			end
		end
	end
	return problems
end

return layout
