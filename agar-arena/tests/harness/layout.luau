--[[
	layout
	Where each piece of interface ends up on the screen, computed with the same rules as
	Roblox: position, size, anchor and UIScale. The emulator has no layout of its own.
]]

local layout = {}

export type Box = {
	Instance: any,
	Left: number,
	Top: number,
	Right: number,
	Bottom: number,
	Scale: number, -- of all the UIScale above it and its own
}

local function measure(gui: any, parent: Box, list: { Box })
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
	local box: Box =
		{ Instance = gui, Left = left, Top = top, Right = left + sizeX, Bottom = top + sizeY, Scale = scale }
	table.insert(list, box)
	for _, child in gui:GetChildren() do
		if child:IsA("GuiObject") and child.Visible then
			measure(child, box, list)
		end
	end
end

-- Every visible piece inside a ScreenGui of this client, in the pixels of its screen.
function layout.of(screenGui: any): { Box }
	local list: { Box } = {}
	local size = screenGui.AbsoluteSize
	local all: Box = { Instance = screenGui, Left = 0, Top = 0, Right = size.X, Bottom = size.Y, Scale = 1 }
	for _, child in screenGui:GetChildren() do
		if child:IsA("GuiObject") and child.Visible then
			measure(child, all, list)
		end
	end
	return list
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

function layout.overlap(a: Box, b: Box): boolean
	return a.Left < b.Right and b.Left < a.Right and a.Top < b.Bottom and b.Top < a.Bottom
end

return layout
