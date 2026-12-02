--!strict
--[[
	MovementLab
	Graybox test level for Milestone 2, generated from code so every station is exact,
	reviewable in diffs and reproducible. See docs/TESTING.md section 4.3.

	Layout (spawn at the hub facing -Z / north):
	  North lanes (x from -32 to 32, separated by tall walls):
	    SPRINT  100-stud timed lane
	    GAPS    8 / 14 / 20 / 28 stud gaps over a pit
	    STEPS   0.5 / 1.0 / 1.5 stud step-ups
	    TUNNEL  30-stud slide tunnel with a 2.5-stud ceiling
	  West:  12-stud wide wall-jump shaft, 32 studs high, timed bottom -> top
	  East:  15 / 30 / 45 / 55 degree ramps up to a 12-stud platform

	Timed courses use gates: non-colliding parts tagged "LabGate" with a "Gate"
	attribute ("<Course>:Start" / "<Course>:Finish"), measured by the client overlay.
]]

local MovementLab = {}

export type LevelInfo = {
	Model: Model,
	Spawn: CFrame,
	KillHeight: number,
}

type Style = {
	Color: Color3,
	Material: Enum.Material,
}

local STYLES: { [string]: Style } = {
	Floor = { Color = Color3.fromRGB(96, 94, 91), Material = Enum.Material.Concrete },
	Wall = { Color = Color3.fromRGB(64, 62, 62), Material = Enum.Material.Concrete },
	Platform = { Color = Color3.fromRGB(120, 117, 112), Material = Enum.Material.DiamondPlate },
	Accent = { Color = Color3.fromRGB(150, 22, 26), Material = Enum.Material.Metal },
	Ramp = { Color = Color3.fromRGB(108, 104, 98), Material = Enum.Material.Slate },
}

local GATE_COLOR = Color3.fromRGB(200, 30, 34)
local SIGN_TEXT_COLOR = Color3.fromRGB(232, 226, 214)
local KILL_HEIGHT = -30
local LANE_WIDTH = 16
local LANE_START_Z = -40 -- the hub's north edge

local function box(parent: Instance, name: string, size: Vector3, cframe: CFrame, style: string): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Anchored = true
	part.Size = size
	part.CFrame = cframe
	part.Color = STYLES[style].Color
	part.Material = STYLES[style].Material
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

-- Box whose top surface sits at `topY`, spanning x0..x1 and z0..z1 down to `bottomY`.
local function slab(
	parent: Instance,
	name: string,
	x0: number,
	x1: number,
	z0: number,
	z1: number,
	topY: number,
	bottomY: number,
	style: string
): Part
	local size = Vector3.new(math.abs(x1 - x0), topY - bottomY, math.abs(z1 - z0))
	local center = Vector3.new((x0 + x1) / 2, (topY + bottomY) / 2, (z0 + z1) / 2)
	return box(parent, name, size, CFrame.new(center), style)
end

local function gate(parent: Instance, course: string, point: string, center: Vector3, size: Vector3)
	local part = Instance.new("Part")
	part.Name = `Gate_{course}_{point}`
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Transparency = 0.8
	part.Material = Enum.Material.Neon
	part.Color = GATE_COLOR
	part.Size = size
	part.CFrame = CFrame.new(center)
	part:SetAttribute("Gate", `{course}:{point}`)
	part:AddTag("LabGate")
	part.Parent = parent
end

-- A sign readable from the +Z side (from the hub looking north) unless rotated.
local function sign(parent: Instance, text: string, cframe: CFrame)
	local board = box(parent, "Sign", Vector3.new(14, 3, 0.4), cframe, "Accent")
	board.CanQuery = false
	local surface = Instance.new("SurfaceGui")
	surface.Face = Enum.NormalId.Back
	surface.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	surface.PixelsPerStud = 40
	surface.LightInfluence = 0
	surface.Parent = board
	local textLabel = Instance.new("TextLabel")
	textLabel.BackgroundTransparency = 1
	textLabel.Size = UDim2.fromScale(1, 1)
	textLabel.FontFace = Font.fromEnum(Enum.Font.Code)
	textLabel.TextScaled = true
	textLabel.TextColor3 = SIGN_TEXT_COLOR
	textLabel.Text = text
	textLabel.Parent = surface
end

local function laneCenterX(index: number): number
	-- Lanes 1..4 from west to east: -24, -8, 8, 24
	return -32 + LANE_WIDTH * (index - 0.5)
end

local function buildHub(model: Model)
	slab(model, "HubFloor", -40, 40, -40, 40, 0, -4, "Floor")
	slab(model, "SpawnPad", -4, 4, 16, 24, 0.2, -1, "Accent")
	-- Above the lane walls, facing the spawn.
	sign(model, "MOVEMENT LAB  |  F3 TELEMETRY  |  BACKSPACE RESTART", CFrame.new(0, 21, LANE_START_Z))
end

local function buildLaneWalls(model: Model, length: number)
	for index = 0, 4 do
		local x = -32 + LANE_WIDTH * index
		slab(model, "LaneWall", x - 0.5, x + 0.5, LANE_START_Z, LANE_START_Z - length, 16, 0, "Wall")
	end
end

local function buildSprintLane(model: Model)
	local x = laneCenterX(1)
	local half = LANE_WIDTH / 2
	slab(model, "SprintFloor", x - half, x + half, LANE_START_Z, LANE_START_Z - 140, 0, -4, "Floor")
	gate(model, "Sprint", "Start", Vector3.new(x, 5, -45), Vector3.new(LANE_WIDTH - 1, 10, 1))
	gate(model, "Sprint", "Finish", Vector3.new(x, 5, -145), Vector3.new(LANE_WIDTH - 1, 10, 1))
	sign(model, "SPRINT 100", CFrame.new(x, 13, LANE_START_Z))
end

local function buildGapLane(model: Model)
	local x = laneCenterX(2)
	local half = LANE_WIDTH / 2
	-- Platforms between gaps of 8, 14, 20 and 28 studs.
	local segments = {
		{ -40, -60 },
		{ -68, -78 },
		{ -92, -102 },
		{ -122, -132 },
		{ -160, -180 },
	}
	for index, segment in segments do
		slab(model, `GapPlatform{index}`, x - half, x + half, segment[1], segment[2], 0, -4, "Platform")
	end
	gate(model, "Gaps", "Start", Vector3.new(x, 5, -55), Vector3.new(LANE_WIDTH - 1, 10, 1))
	gate(model, "Gaps", "Finish", Vector3.new(x, 5, -170), Vector3.new(LANE_WIDTH - 1, 10, 1))
	sign(model, "GAPS 8/14/20/28", CFrame.new(x, 13, LANE_START_Z))
end

local function buildStepLane(model: Model)
	local x = laneCenterX(3)
	local half = LANE_WIDTH / 2
	slab(model, "StepFloor", x - half, x + half, LANE_START_Z, LANE_START_Z - 80, 0, -4, "Floor")
	slab(model, "Step0_5", x - half, x + half, -50, -120, 0.5, 0, "Platform")
	slab(model, "Step1_0", x - half, x + half, -70, -120, 1.5, 0.5, "Platform")
	slab(model, "Step1_5", x - half, x + half, -90, -120, 3, 1.5, "Platform")
	sign(model, "STEPS 0.5 / 1.0 / 1.5", CFrame.new(x, 13, LANE_START_Z))
end

local function buildTunnelLane(model: Model)
	local x = laneCenterX(4)
	local half = LANE_WIDTH / 2
	slab(model, "TunnelFloor", x - half, x + half, LANE_START_Z, LANE_START_Z - 100, 0, -4, "Floor")
	-- Ceiling underside at 2.5 studs: passable only while sliding.
	slab(model, "TunnelRoof", x - half, x + half, -70, -100, 16, 2.5, "Wall")
	gate(model, "Tunnel", "Start", Vector3.new(x, 1.5, -65), Vector3.new(LANE_WIDTH - 1, 3, 1))
	gate(model, "Tunnel", "Finish", Vector3.new(x, 1.5, -105), Vector3.new(LANE_WIDTH - 1, 3, 1))
	sign(model, "SLIDE TUNNEL 2.5", CFrame.new(x, 13, LANE_START_Z))
end

local function buildWallJumpShaft(model: Model)
	local height = 32
	-- Floor connecting the hub to the shaft.
	slab(model, "ShaftFloor", -64, -40, -8, 8, 0, -4, "Floor")
	-- Interior: x -58..-46, z -6..6. Open toward the hub (east).
	slab(model, "ShaftWestWall", -64, -58, -7, 7, height, 0, "Wall") -- 6 thick: its top is the goal ledge
	slab(model, "ShaftNorthWall", -64, -46, -7, -6, height, 0, "Wall")
	slab(model, "ShaftSouthWall", -64, -46, 6, 7, height, 0, "Wall")
	slab(model, "ShaftLedgeMarker", -64, -58, -7, 7, height + 0.2, height, "Accent")
	gate(model, "Shaft", "Start", Vector3.new(-52, 3, 0), Vector3.new(11, 1, 11))
	gate(model, "Shaft", "Finish", Vector3.new(-61, height + 3, 0), Vector3.new(5, 5, 13))
	-- Rotated so the readable face points east, toward the hub.
	sign(model, "WALL-JUMP SHAFT 32", CFrame.new(-44, 13, 0) * CFrame.Angles(0, math.pi / 2, 0))
end

local function buildRamps(model: Model)
	local height = 12
	local width = 12
	local thickness = 1
	local startZ = 20 -- low end of every ramp
	slab(model, "RampFloor", 40, 100, -60, 40, 0, -4, "Floor")
	local angles = { 15, 30, 45, 55 }
	for index, degrees in angles do
		local x = 48 + (index - 1) * 14
		local angle = math.rad(degrees)
		local run = height / math.tan(angle) -- horizontal length
		local length = height / math.sin(angle) + 1 -- along the slope, slightly overlapping both ends
		-- Rotating by +angle about X raises the -Z end. Offset by half the thickness along the normal.
		local normal = Vector3.new(0, math.cos(angle), math.sin(angle))
		local surfaceMid = Vector3.new(x, height / 2, startZ - run / 2)
		local center = surfaceMid - normal * (thickness / 2)
		box(
			model,
			`Ramp{degrees}`,
			Vector3.new(width, thickness, length),
			CFrame.new(center) * CFrame.Angles(angle, 0, 0),
			"Ramp"
		)
		slab(
			model,
			`RampTop{degrees}`,
			x - width / 2,
			x + width / 2,
			startZ - run,
			startZ - run - 12,
			height,
			0,
			"Platform"
		)
		sign(model, `{degrees} DEG`, CFrame.new(x, 4, startZ + 6))
	end
end

-- Builds the lab under `parent` and returns its spawn and kill height.
function MovementLab.build(parent: Instance): LevelInfo
	local model = Instance.new("Model")
	model.Name = "MovementLab"

	buildHub(model)
	buildLaneWalls(model, 140)
	buildSprintLane(model)
	buildGapLane(model)
	buildStepLane(model)
	buildTunnelLane(model)
	buildWallJumpShaft(model)
	buildRamps(model)

	model.Parent = parent

	return {
		Model = model,
		-- Facing -Z (north) toward the lanes. Height is resolved by PlayerService.
		Spawn = CFrame.new(0, 0.2, 20),
		KillHeight = KILL_HEIGHT,
	}
end

return MovementLab
