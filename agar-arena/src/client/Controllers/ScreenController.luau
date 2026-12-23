--!strict
--[[
	ScreenController
	The canvas where the interface lives. Everything is designed for a screen of 1280 x 720
	and enlarged or reduced to the real one; the canvas always fills it, so each piece can
	stay next to its edge on a phone, on a tablet or on a big screen.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)

local Fader = require(script.Parent.Parent.View.Fader)
local Scroll = require(script.Parent.Parent.View.Scroll)
local create = require(script.Parent.Parent.View.create)

local DESIGN_SIZE = Vector2.new(1280, 720)
local MIN_SCALE = 0.8
local MAX_SCALE = 1.6
local LEAST_SIZE = Vector2.new(700, 390) -- everything fits in a canvas of this size
local FADE_SECONDS = 0.35

-- Parts of the Roblox interface that mean nothing in this game.
local HIDDEN_CORE_GUI = {
	Enum.CoreGuiType.PlayerList,
	Enum.CoreGuiType.Health,
	Enum.CoreGuiType.Backpack,
	Enum.CoreGuiType.EmotesMenu,
}

local scale: UIScale = create("UIScale", {})
local canvas: Frame = create("Frame", {
	Name = "Canvas",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
}, { scale })
local gui: ScreenGui
local backdrop: Fader.Fader

local ScreenController = {
	Priority = 49,
	Canvas = canvas,
	Size = DESIGN_SIZE, -- of the canvas, in its own pixels
	Resized = Signal.new(), -- Size has a new value
	Dimmed = false, -- the arena is behind a menu
	_screenSize = Vector2.zero,
}

-- Darkens the arena while something else asks for attention.
function ScreenController.SetDimmed(self: any, dimmed: boolean)
	self.Dimmed = dimmed
	backdrop:Set(dimmed, FADE_SECONDS)
end

function ScreenController._fit(self: any, screen: Vector2)
	self._screenSize = screen
	local fit = math.min(screen.X / DESIGN_SIZE.X, screen.Y / DESIGN_SIZE.Y)
	local most = math.min(screen.X / LEAST_SIZE.X, screen.Y / LEAST_SIZE.Y)
	scale.Scale = math.min(math.clamp(fit, MIN_SCALE, MAX_SCALE), most)
	canvas.Size = UDim2.fromScale(1 / scale.Scale, 1 / scale.Scale)
	-- Without the areas that a notch takes away.
	local area = gui.AbsoluteSize
	self.Size = (if area.X > 1 and area.Y > 1 then area else screen) / scale.Scale
	self.Resized:Fire()
end

function ScreenController.Init(_self: any)
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	local dark = create("Frame", {
		Name = "Backdrop",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Config.Theme.Ui.Shade,
		BackgroundTransparency = 0.4,
		BorderSizePixel = 0,
	})
	create("ScreenGui", {
		Name = "Backdrop",
		ScreenInsets = Enum.ScreenInsets.None,
		ResetOnSpawn = false,
		DisplayOrder = 1,
		Parent = playerGui,
	}, { dark })
	backdrop = Fader.new(dark)
	gui = create("ScreenGui", {
		Name = "Hud",
		-- Clear of notches, but centred on the whole screen.
		ScreenInsets = Enum.ScreenInsets.DeviceSafeInsets,
		ZIndexBehavior = Enum.ZIndexBehavior.Sibling,
		ResetOnSpawn = false,
		DisplayOrder = 2,
		Parent = playerGui,
	}, { canvas })
	gui:GetPropertyChangedSignal("AbsoluteSize"):Connect(function()
		ScreenController._screenSize = Vector2.zero -- it is measured again on the next frame
	end)
end

function ScreenController.Start(_self: any)
	for _, kind in HIDDEN_CORE_GUI do
		StarterGui:SetCoreGuiEnabled(kind, false)
	end
	-- There is no character to reset. The Roblox scripts that provide this option load on
	-- their own time, hence the retries.
	for _ = 1, 20 do
		if pcall(StarterGui.SetCore, StarterGui, "ResetButtonCallback", false) then
			break
		end
		task.wait(0.5)
	end
end

function ScreenController.Update(self: any, dt: number)
	Scroll.update(dt)
	local camera = Workspace.CurrentCamera
	if camera and camera.ViewportSize ~= self._screenSize and camera.ViewportSize.Y > 1 then
		self:_fit(camera.ViewportSize)
	end
end

return ScreenController
