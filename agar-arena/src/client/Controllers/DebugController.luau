--!strict
--[[
	DebugController
	F3 shows performance and network figures. In Roblox Studio there are also keys to try
	things that need other players or later phases: L grow, K shrink, R respawn.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)

local create = require(script.Parent.Parent.View.create)
local FoodViewController = require(script.Parent.FoodViewController)
local WorldController = require(script.Parent.WorldController)

local REFRESH_SECONDS = 0.25
local TOGGLE_KEY = Enum.KeyCode.F3
local STUDIO_COMMANDS: { [Enum.KeyCode]: string } = {
	[Enum.KeyCode.L] = "Grow",
	[Enum.KeyCode.K] = "Shrink",
	[Enum.KeyCode.R] = "Respawn",
}

local localPlayer = Players.LocalPlayer
local isStudio = RunService:IsStudio()
local gui: ScreenGui
local label: TextLabel

local DebugController = {
	Priority = 60,
	_frameTime = 1 / 60, -- smoothed
	_nextRefresh = 0,
}

local function describe(frameTime: number): string
	local prediction = WorldController.Prediction
	local cellCount = 0
	for _ in WorldController.Cells do
		cellCount += 1
	end
	local lines = {
		`{Config.Game.Title} {Config.Game.Version}`,
		string.format(
			"%.0f fps   %.0f ms ping   %d cells   %d pellets drawn",
			1 / frameTime,
			localPlayer:GetNetworkPing() * 1000,
			cellCount,
			FoodViewController.Shown
		),
	}
	if WorldController.Own then
		local speed = math.sqrt(prediction.VX ^ 2 + prediction.VZ ^ 2)
		table.insert(lines, string.format("x %.0f   z %.0f   speed %.0f", prediction.X, prediction.Z, speed))
		table.insert(
			lines,
			string.format(
				"tick %d   ahead %.1f   clock x%.3f",
				prediction:Tick(),
				prediction.Clock.Distance or 0,
				prediction.Clock.Rate
			)
		)
		table.insert(lines, `corrections {prediction.Corrections}   restarts {prediction.Restarts}`)
	end
	if isStudio then
		table.insert(lines, "L grow   K shrink   R respawn")
	end
	return table.concat(lines, "\n")
end

function DebugController.Init(_self: any)
	label = create("TextLabel", {
		AnchorPoint = Vector2.new(1, 0),
		Position = UDim2.new(1, -12, 0, 12),
		AutomaticSize = Enum.AutomaticSize.XY,
		BackgroundColor3 = Config.Theme.Ui.Panel,
		BackgroundTransparency = Config.Theme.Ui.PanelTransparency,
		Font = Config.Theme.Fonts.Mono,
		TextSize = 14,
		TextColor3 = Config.Theme.Ui.Text,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	}, {
		create("UICorner", { CornerRadius = UDim.new(0, 8) }),
		create("UIPadding", {
			PaddingTop = UDim.new(0, 8),
			PaddingBottom = UDim.new(0, 8),
			PaddingLeft = UDim.new(0, 10),
			PaddingRight = UDim.new(0, 10),
		}),
	})
	gui = create("ScreenGui", {
		Name = "Debug",
		ResetOnSpawn = false,
		DisplayOrder = 10,
		Enabled = false,
	}, { label })
	gui.Parent = localPlayer:WaitForChild("PlayerGui")

	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed then
			return
		end
		if input.KeyCode == TOGGLE_KEY then
			gui.Enabled = not gui.Enabled
		elseif isStudio and STUDIO_COMMANDS[input.KeyCode] then
			Shared.Remotes.DevCommand:FireServer(STUDIO_COMMANDS[input.KeyCode])
		end
	end)
end

function DebugController.Update(self: any, dt: number)
	self._frameTime += (dt - self._frameTime) * 0.05
	self._nextRefresh -= dt
	if gui.Enabled and self._nextRefresh <= 0 then
		self._nextRefresh = REFRESH_SECONDS
		label.Text = describe(self._frameTime)
	end
end

return DebugController
