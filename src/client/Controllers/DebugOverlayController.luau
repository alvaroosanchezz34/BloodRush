--!strict
--[[
	DebugOverlayController
	Movement telemetry for playtests (toggle with the ToggleDebug action, F3 by default).
	Visible by default in Studio, hidden in live servers.

	Shows mode, speeds, ground/coyote/buffer/jump/dash/wall data, FPS, ping, a 3-second
	horizontal speed graph (momentum loss is visible at a glance) and course times
	measured by Movement Lab gates (parts tagged "LabGate" with a "Gate" attribute of
	the form "<Course>:Start" or "<Course>:Finish").
]]

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GameConfig = require(Shared:WaitForChild("Config"):WaitForChild("GameConfig") :: ModuleScript)
local MovementConfig = require(Shared.Config:WaitForChild("MovementConfig") :: ModuleScript)

local InputController = require(script.Parent:WaitForChild("InputController") :: ModuleScript)
local MovementController = require(script.Parent:WaitForChild("MovementController") :: ModuleScript)

local GATE_TAG = "LabGate"
local GRAPH_SAMPLES = 90
local GRAPH_INTERVAL = 1 / 30 -- 90 samples = 3 seconds
local TEXT_INTERVAL = 0.1
local GRAPH_MAX_SPEED = 70
local TEXT_COLOR = Color3.fromRGB(232, 226, 214) -- dirty white
local ACCENT = Color3.fromRGB(176, 24, 28) -- industrial red

local DebugOverlayController = {
	Priority = 40,
}

type CourseTimes = { StartedAt: number?, Last: number?, Best: number? }

local gui: ScreenGui? = nil
local label: TextLabel? = nil
local bars: { Frame } = {}
local samples: { number } = table.create(GRAPH_SAMPLES, 0)
local courses: { [string]: CourseTimes } = {}
local insideGate: { [BasePart]: boolean } = {}
local fps = 60
local textTimer = 0
local graphTimer = 0

local function createGui(): ScreenGui
	local screen = Instance.new("ScreenGui")
	screen.Name = "BloodRushDebug"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 100

	local panel = Instance.new("Frame")
	panel.Name = "Panel"
	panel.Position = UDim2.fromOffset(12, 12)
	panel.Size = UDim2.fromOffset(330, 300)
	panel.BackgroundColor3 = Color3.new(0, 0, 0)
	panel.BackgroundTransparency = 0.35
	panel.BorderSizePixel = 0
	panel.Parent = screen

	local text = Instance.new("TextLabel")
	text.Name = "Telemetry"
	text.BackgroundTransparency = 1
	text.Position = UDim2.fromOffset(10, 8)
	text.Size = UDim2.new(1, -20, 0, 200)
	text.FontFace = Font.fromEnum(Enum.Font.Code)
	text.TextSize = 14
	text.TextColor3 = TEXT_COLOR
	text.TextXAlignment = Enum.TextXAlignment.Left
	text.TextYAlignment = Enum.TextYAlignment.Top
	text.Text = ""
	text.Parent = panel
	label = text

	local graph = Instance.new("Frame")
	graph.Name = "SpeedGraph"
	graph.Position = UDim2.new(0, 10, 1, -82)
	graph.Size = UDim2.new(1, -20, 0, 72)
	graph.BackgroundColor3 = Color3.fromRGB(20, 18, 18)
	graph.BorderSizePixel = 0
	graph.ClipsDescendants = true
	graph.Parent = panel

	-- Reference line at the base run speed.
	local runLine = Instance.new("Frame")
	runLine.Name = "RunSpeed"
	runLine.AnchorPoint = Vector2.new(0, 1)
	runLine.Position = UDim2.fromScale(0, 1 - MovementConfig.Ground.MaxSpeed / GRAPH_MAX_SPEED)
	runLine.Size = UDim2.new(1, 0, 0, 1)
	runLine.BackgroundColor3 = TEXT_COLOR
	runLine.BackgroundTransparency = 0.6
	runLine.BorderSizePixel = 0
	runLine.ZIndex = 2
	runLine.Parent = graph

	for index = 1, GRAPH_SAMPLES do
		local bar = Instance.new("Frame")
		bar.AnchorPoint = Vector2.new(0, 1)
		bar.Position = UDim2.fromScale((index - 1) / GRAPH_SAMPLES, 1)
		bar.Size = UDim2.fromScale(1 / GRAPH_SAMPLES, 0)
		bar.BackgroundColor3 = ACCENT
		bar.BorderSizePixel = 0
		bar.Parent = graph
		bars[index] = bar
	end

	screen.Enabled = RunService:IsStudio()
	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
	return screen
end

local function formatTime(value: number?): string
	return if value then string.format("%.2fs", value) else "--"
end

local function updateGates(root: BasePart)
	local now = os.clock()
	for _, instance in CollectionService:GetTagged(GATE_TAG) do
		if instance:IsA("BasePart") then
			local localPosition = instance.CFrame:PointToObjectSpace(root.Position)
			local half = instance.Size / 2
			local inside = math.abs(localPosition.X) <= half.X
				and math.abs(localPosition.Y) <= half.Y
				and math.abs(localPosition.Z) <= half.Z
			if inside and not insideGate[instance] then
				local gate = instance:GetAttribute("Gate")
				local course, point
				if type(gate) == "string" then
					course, point = string.match(gate, "^(.-):(%a+)$")
				end
				if course and point then
					local times = courses[course]
					if times == nil then
						times = {}
						courses[course] = times
					end
					if point == "Start" then
						times.StartedAt = now
					elseif point == "Finish" and times.StartedAt then
						local elapsed = now - times.StartedAt
						times.Last = elapsed
						times.Best = if times.Best then math.min(times.Best, elapsed) else elapsed
						times.StartedAt = nil
					end
				end
			end
			insideGate[instance] = inside
		end
	end
end

local function renderText(root: BasePart)
	local currentLabel = label
	if currentLabel == nil then
		return
	end
	local state = MovementController:GetState()
	local velocity = state.Velocity
	local horizontalSpeed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
	local groundAngle = math.deg(math.acos(math.clamp(state.GroundNormal.Y, -1, 1)))
	local ping = Players.LocalPlayer:GetNetworkPing() * 1000

	local lines = {
		string.format(
			"%s %s  FPS %3d  PING %3d ms",
			GameConfig.Title,
			GameConfig.Milestone,
			math.floor(fps + 0.5),
			math.floor(ping + 0.5)
		),
		string.format("MODE     %-9s CROUCH %s", state.Mode, if state.Crouched then "yes" else "no"),
		string.format("SPEED    H %5.1f   V %6.1f", horizontalSpeed, velocity.Y),
		string.format("GROUND   %-3s  %4.1f deg", if state.Grounded then "yes" else "no", groundAngle),
		string.format(
			"COYOTE   %.2f   BUFFER %.2f",
			if state.Grounded then 0 else math.min(state.TimeSinceGrounded, 9.99),
			state.JumpBuffer
		),
		string.format(
			"AIRJUMP  %d   WALLJUMP %d   WALL %s",
			state.AirJumpsLeft,
			state.WallJumpsLeft,
			if MovementController:GetWallNormal() then "yes" else "no"
		),
		string.format("DASH     %.2f / %d", state.DashCharges, MovementConfig.Dash.Charges),
		string.format("POS      %.1f, %.1f, %.1f", root.Position.X, root.Position.Y, root.Position.Z),
	}

	local names = {}
	for name in courses do
		table.insert(names, name)
	end
	table.sort(names)
	for _, name in names do
		local times = courses[name]
		local running = if times.StartedAt then string.format(" (running %.2fs)", os.clock() - times.StartedAt) else ""
		table.insert(
			lines,
			string.format("%-8s last %s  best %s%s", name, formatTime(times.Last), formatTime(times.Best), running)
		)
	end
	table.insert(lines, "F3 overlay  Backspace restart")
	currentLabel.Text = table.concat(lines, "\n")
end

local function renderGraph()
	for index, bar in bars do
		bar.Size = UDim2.fromScale(1 / GRAPH_SAMPLES, math.clamp(samples[index] / GRAPH_MAX_SPEED, 0, 1))
	end
end

local function update(dt: number)
	if dt > 0 then
		fps += (1 / dt - fps) * math.min(dt * 4, 1)
	end
	if InputController:ConsumePress("ToggleDebug") then
		local screen = gui
		if screen then
			screen.Enabled = not screen.Enabled
		end
	end

	local root = MovementController:GetRoot()
	if root == nil then
		return
	end
	updateGates(root)

	local screen = gui
	if screen == nil or not screen.Enabled then
		return
	end

	graphTimer += dt
	if graphTimer >= GRAPH_INTERVAL then
		graphTimer = 0
		local velocity = MovementController:GetState().Velocity
		table.remove(samples, 1)
		table.insert(samples, Vector3.new(velocity.X, 0, velocity.Z).Magnitude)
		renderGraph()
	end

	textTimer += dt
	if textTimer >= TEXT_INTERVAL then
		textTimer = 0
		renderText(root)
	end
end

function DebugOverlayController.Init(_self)
	CollectionService:GetInstanceRemovedSignal(GATE_TAG):Connect(function(instance)
		insideGate[instance :: BasePart] = nil
	end)
end

function DebugOverlayController.Start(_self)
	gui = createGui()
	RunService.RenderStepped:Connect(update)
end

return DebugOverlayController
