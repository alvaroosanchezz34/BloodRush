--!strict
--[[
	CellViewController
	Draws the cells and the crystals. They form one stack, sorted by size: the big ones are
	over the small ones, and a cell smaller than a crystal hides under it. Views of cells
	that disappear are reused.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Crystals = require(ReplicatedStorage.Shared.Simulation.Crystals)

local ArenaBlueprint = require(script.Parent.Parent.View.ArenaBlueprint)
local Canvas = require(script.Parent.Parent.View.Canvas)
local CellView = require(script.Parent.Parent.View.CellView)
local CrystalView = require(script.Parent.Parent.View.CrystalView)
local CameraController = require(script.Parent.CameraController)
local EventController = require(script.Parent.EventController)
local ProfileController = require(script.Parent.ProfileController)
local QualityController = require(script.Parent.QualityController)
local RankingController = require(script.Parent.RankingController)
local ScreenController = require(script.Parent.ScreenController)
local WorldController = require(script.Parent.WorldController)

local HALO_HEIGHT = ArenaBlueprint.LEVEL -- just over the food
local TRAIL_LEVELS = 9 -- layers between the halos and the cells, for the trails
local CRYSTAL_RADIUS = Config.Hazards.Crystals.Radius
-- How much bigger another cell of the same player has to be to take the hat from the one
-- that wears it.
local LEAD_MARGIN = 1.04

-- Names take about the same fraction of any screen, within what is comfortable to read.
local TEXT_FRACTION = 0.018
local MIN_TEXT_SIZE = 12
local MAX_TEXT_SIZE = 28

local folder = Instance.new("Folder")
folder.Name = "Cells"

local canvas = Canvas.new()
local frame: CellView.Frame = { -- reused on every frame
	Canvas = canvas,
	Quality = QualityController.Current,
	HaloHeight = HALO_HEIGHT,
	TextSize = MIN_TEXT_SIZE,
	Names = true,
	Masses = true,
	Time = 0,
}
local views: { CellView.CellView } = {}
local viewOf: { [WorldController.Cell]: CellView.CellView } = {}
local pool: { CellView.CellView } = {}
local crystalViews: { CrystalView.CrystalView } = {}
local stack: { any } = {} -- cells and crystals, from bottom to top
local leaders: { [number]: WorldController.Cell } = {}

local CellViewController = {
	Priority = 40,
	HALO_HEIGHT = HALO_HEIGHT,
	TRAIL_LEVELS = TRAIL_LEVELS,
	Folder = folder,
	Top = HALO_HEIGHT, -- first height that is above every cell
	Leaders = leaders, -- by owner: their biggest cell of the ones that are known
}

local function takeView(cell: WorldController.Cell): CellView.CellView
	local used = table.remove(pool)
	local isCompanion = WorldController:IsCompanion(cell.Contender)
	if used then
		used:Show(cell :: any, isCompanion)
		return used
	end
	local view = CellView.new(cell :: any, isCompanion)
	view:SetParent(folder)
	return view
end

local function onCellAdded(cell: WorldController.Cell)
	local view = takeView(cell)
	viewOf[cell] = view
	table.insert(views, view)
end

local function onCellRemoved(cell: WorldController.Cell)
	local view = viewOf[cell]
	if view then
		view:Vanish()
	end
end

local function onAbsorb(event: any)
	local view = if event.Cell then viewOf[event.Cell] else nil
	if view and event.Eater then
		view:SinkInto(event.Eater)
	end
end

local function onContenderChanged(contender: WorldController.Contender)
	for cell, view in viewOf do
		-- When it is the player who changes, the others can be or not be in their group.
		if cell.Contender == contender or contender == WorldController.Me then
			view:Dress(WorldController:IsCompanion(cell.Contender))
		end
	end
end

-- Only the biggest cell of each player wears the hat, or the crown.
local function chooseLeaders()
	table.clear(leaders)
	for cell, view in viewOf do
		local leader = leaders[cell.Owner]
		local weight = view.Radius * (if view.Leads then LEAD_MARGIN else 1)
		if leader == nil or weight > leader.Radius * (if viewOf[leader].Leads then LEAD_MARGIN else 1) then
			leaders[cell.Owner] = cell
		end
	end
	local king = RankingController.Ranking.King
	for cell, view in viewOf do
		view.Leads = leaders[cell.Owner] == cell
		view.Crowned = view.Leads and cell.Owner == king
	end
end

local function updateCells(dt: number)
	for cell, view in viewOf do
		if not view:Animate(dt) then
			view:Hide(canvas)
			viewOf[cell] = nil
			table.remove(views, table.find(views, view))
			table.insert(pool, view)
		end
	end
	chooseLeaders()
end

-- True when some own cell is big enough to be shattered by a crystal.
local function isBreakable(): boolean
	for _, cell in WorldController.OwnCells do
		if cell.Radius > CRYSTAL_RADIUS then
			return true
		end
	end
	return false
end

local function updateCrystals(dt: number)
	local crystals, now = EventController.Crystals, WorldController.DrawTick
	local isDanger = isBreakable()
	for index, view in crystalViews do
		local x, z = crystals:At(index, now)
		view:Animate(dt, crystals:IsStanding(index), x, z, isDanger)
		-- A player who takes shelter under a crystal has to see their own cell.
		for _, cell in WorldController.OwnCells do
			local own = viewOf[cell]
			if own and own.Order < CRYSTAL_RADIUS and (cell.X - x) ^ 2 + (cell.Z - z) ^ 2 < CRYSTAL_RADIUS ^ 2 then
				own.Order = CRYSTAL_RADIUS + own.Order / 1000
			end
		end
	end
end

-- Order of drawing, from bottom to top. Things of the same size need a fixed order too:
-- without it they would swap places on every frame and flicker where they overlap.
local function isBelow(a: any, b: any): boolean
	if a.Order ~= b.Order then
		return a.Order < b.Order
	end
	return a.Id < b.Id
end

function CellViewController.Init(_self: any)
	folder.Parent = Workspace
	for index = 1, Crystals.COUNT do
		crystalViews[index] = CrystalView.new(folder, index)
	end
	WorldController.CellAdded:Connect(onCellAdded)
	WorldController.CellRemoved:Connect(onCellRemoved)
	WorldController.ContenderChanged:Connect(onContenderChanged)
	EventController.Absorb:Connect(onAbsorb)
	EventController.Push:Connect(function(event: any)
		crystalViews[event.Crystal]:Hit()
	end)
end

function CellViewController.Update(self: any, dt: number)
	canvas:Begin(CameraController)
	updateCells(dt)
	updateCrystals(dt)

	table.clear(stack)
	table.move(views, 1, #views, 1, stack)
	table.move(crystalViews, 1, #crystalViews, #stack + 1, stack)
	table.sort(stack, isBelow)

	local camera = Workspace.CurrentCamera :: Camera
	local textSize = math.round(camera.ViewportSize.Y * TEXT_FRACTION)
	frame.TextSize = math.clamp(textSize, MIN_TEXT_SIZE, MAX_TEXT_SIZE)
	frame.Quality = QualityController.Current
	-- Behind a menu they would get mixed up with its texts.
	frame.Names = not ScreenController.Dimmed and ProfileController:Setting("Names") == 1
	frame.Masses = not ScreenController.Dimmed and ProfileController:Setting("Masses") == 1
	frame.Time += dt
	local height = HALO_HEIGHT + (1 + TRAIL_LEVELS) * canvas.Step
	for _, view in stack do
		if view.Hit then
			height = view:Draw(canvas, height, HALO_HEIGHT, frame.Time, frame.Quality.Discs)
		else
			height = view:Draw(frame, height)
		end
	end
	self.Top = height
	canvas:Flush()
end

return CellViewController
