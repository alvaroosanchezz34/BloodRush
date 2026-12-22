--!strict
--[[
	HudController
	Decides what the interface shows: a connection message, the start screen or, while the
	player has a cell, its mass and a short hint about the controls.
]]

local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local Fader = require(script.Parent.Parent.View.Fader)
local HudView = require(script.Parent.Parent.View.HudView)
local InputController = require(script.Parent.InputController)
local WorldController = require(script.Parent.WorldController)

local FADE_SECONDS = 0.35
local HINT_SECONDS = 6
local FLASH_SECONDS = 0.4 -- the mass lights up for this long when it grows

local UI = Config.Theme.Ui

-- Parts of the Roblox interface that mean nothing in this game.
local HIDDEN_CORE_GUI = {
	Enum.CoreGuiType.PlayerList,
	Enum.CoreGuiType.Health,
	Enum.CoreGuiType.Backpack,
	Enum.CoreGuiType.EmotesMenu,
}

local language = string.sub(LocalizationService.RobloxLocaleId, 1, 2)
local texts: { [string]: { [string]: string } } = Config.Text :: any
local strings = texts[language] or texts.en

local view: HudView.HudView
local backdrop: Fader.Fader
local menu: Fader.Fader
local mass: Fader.Fader
local hint: Fader.Fader

local HudController = {
	Priority = 50,
	_hintTime = 0, -- seconds the hint has left on screen
	_shownMass = -1,
	_flash = 0, -- from 1 to 0 after growing
	_screenSize = Vector2.zero,
}

local function refresh()
	local playing = WorldController.Own ~= nil
	local connecting = not WorldController.Joined
	backdrop:Set(not playing, FADE_SECONDS)
	menu:Set(not playing and not connecting, FADE_SECONDS)
	mass:Set(playing, FADE_SECONDS)
	if connecting then
		view.Hint.Text = strings.Connecting
	elseif playing then
		view.Hint.Text = if InputController.UsesTouch then strings.HintTouch else strings.HintPointer
		HudController._hintTime = HINT_SECONDS
	end
	hint:Set(connecting or playing, FADE_SECONDS)
end

local function play()
	if WorldController.Joined and WorldController.Own == nil then
		WorldController:RequestSpawn()
	end
end

function HudController.Init(_self: any)
	view = HudView.new(Players.LocalPlayer:WaitForChild("PlayerGui"), strings)
	backdrop = Fader.new(view.Backdrop)
	menu = Fader.new(view.Menu)
	mass = Fader.new(view.Mass)
	hint = Fader.new(view.Hint)

	view.Play.Activated:Connect(play)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if not processed and (input.KeyCode == Enum.KeyCode.Return or input.KeyCode == Enum.KeyCode.Space) then
			play()
		end
	end)
	WorldController.StateChanged:Connect(refresh)
	InputController.SchemeChanged:Connect(refresh)
	refresh()
end

function HudController.Start(_self: any)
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

function HudController.Update(self: any, dt: number)
	local camera = Workspace.CurrentCamera
	if camera and camera.ViewportSize ~= self._screenSize then
		self._screenSize = camera.ViewportSize
		view.SetScreenSize(self._screenSize)
	end

	if WorldController.Own then
		local current = math.round(WorldController.Prediction.Mass)
		if current ~= self._shownMass then
			self._flash = if current > self._shownMass then 1 else self._flash
			self._shownMass = current
			view.MassValue.Text = tostring(current)
		end
		if self._flash > 0 then
			self._flash = math.max(self._flash - dt / FLASH_SECONDS, 0)
			view.MassValue.TextColor3 = UI.Text:Lerp(UI.AccentStart, self._flash)
		end
		if self._hintTime > 0 then
			self._hintTime -= dt
			if self._hintTime <= 0 then
				hint:Set(false, FADE_SECONDS)
			end
		end
	end
end

return HudController
