--!strict
--[[
	CellViewController
	Gives every cell a CellView and moves all of them with a single engine call per frame.
	Bigger cells are drawn over smaller ones. Views of cells that disappear are reused.
]]

local Workspace = game:GetService("Workspace")

local ArenaBlueprint = require(script.Parent.Parent.View.ArenaBlueprint)
local CellView = require(script.Parent.Parent.View.CellView)
local CameraController = require(script.Parent.CameraController)
local WorldController = require(script.Parent.WorldController)

local HALO_HEIGHT = ArenaBlueprint.LEVEL -- just over the food

-- Distance between layers: the least that the depth buffer can tell apart, which grows
-- with the square of the distance to the camera.
local MIN_STEP = 0.02
local STEP_PER_SQUARE_STUD = 2.4e-7

-- Names take about the same fraction of any screen, within what is comfortable to read.
local TEXT_FRACTION = 0.018
local MIN_TEXT_SIZE = 12
local MAX_TEXT_SIZE = 28

local folder = Instance.new("Folder")
folder.Name = "Cells"

local frame: CellView.Frame = { -- reused on every frame
	Parts = {},
	Places = {},
	CameraX = 0,
	CameraZ = 0,
	Altitude = 1,
	HaloHeight = HALO_HEIGHT,
	Step = MIN_STEP,
	TextSize = MIN_TEXT_SIZE,
}
local views: { CellView.CellView } = {} -- everything on screen, sorted by size
local viewOf: { [WorldController.Cell]: CellView.CellView } = {}
local pool: { CellView.CellView } = {}

local CellViewController = {
	Priority = 40,
	Folder = folder,
	Top = HALO_HEIGHT, -- first height over the floor that is above every cell
}

local function takeView(cell: WorldController.Cell): CellView.CellView
	local view = table.remove(pool)
	if view then
		view:Show(cell)
		return view
	end
	return CellView.new(cell)
end

local function onCellAdded(cell: WorldController.Cell)
	local view = takeView(cell)
	view:SetParent(folder)
	viewOf[cell] = view
	table.insert(views, view)
end

local function onCellRemoved(cell: WorldController.Cell)
	local view = viewOf[cell]
	if view then
		viewOf[cell] = nil
		view:Vanish()
	end
end

-- Order of drawing, from bottom to top. Cells of the same size need a fixed order too:
-- without it they would swap places on every frame and flicker where they overlap.
local function isBelow(a: CellView.CellView, b: CellView.CellView): boolean
	if a.Radius ~= b.Radius then
		return a.Radius < b.Radius
	end
	return a.Id < b.Id
end

function CellViewController.Init(_self: any)
	folder.Parent = Workspace
	WorldController.CellAdded:Connect(onCellAdded)
	WorldController.CellRemoved:Connect(onCellRemoved)
end

function CellViewController.Update(self: any, dt: number)
	for index = #views, 1, -1 do
		local view = views[index]
		if not view:Animate(dt) then
			view:SetParent(nil)
			table.remove(views, index)
			table.insert(pool, view)
		end
	end
	if #views == 0 then
		return
	end
	table.sort(views, isBelow)

	local altitude = CameraController.Altitude
	local camera = Workspace.CurrentCamera :: Camera
	local textSize = math.round(camera.ViewportSize.Y * TEXT_FRACTION)
	table.clear(frame.Parts)
	table.clear(frame.Places)
	frame.CameraX, frame.CameraZ, frame.Altitude = CameraController.X, CameraController.Z, altitude
	frame.Step = math.max(MIN_STEP, altitude * altitude * STEP_PER_SQUARE_STUD)
	frame.TextSize = math.clamp(textSize, MIN_TEXT_SIZE, MAX_TEXT_SIZE)
	for index, view in views do
		view:Draw(frame, HALO_HEIGHT + (1 + (index - 1) * CellView.STEPS) * frame.Step)
	end
	self.Top = HALO_HEIGHT + (1 + #views * CellView.STEPS) * frame.Step
	Workspace:BulkMoveTo(frame.Parts, frame.Places, Enum.BulkMoveMode.FireCFrameChanged)
end

return CellViewController
