--!strict
--[[
	MenuController
	What is on screen while the player is not in the arena: the start screen, its windows
	and, after a life, its summary. It only asks the server for a new cell; the screen
	changes when the server says that it is there.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Levels = require(Shared.Progress.Levels)

local onWorldEvent = require(script.Parent.Parent.Netcode.onWorldEvent)
local Fader = require(script.Parent.Parent.View.Fader)
local HelpWindow = require(script.Parent.Parent.View.HelpWindow)
local MenuView = require(script.Parent.Parent.View.MenuView)
local RecordsWindow = require(script.Parent.Parent.View.RecordsWindow)
local SettingsWindow = require(script.Parent.Parent.View.SettingsWindow)
local SkinsWindow = require(script.Parent.Parent.View.SkinsWindow)
local SummaryView = require(script.Parent.Parent.View.SummaryView)
local WindowView = require(script.Parent.Parent.View.WindowView)
local say = require(script.Parent.Parent.View.say)
local ProfileController = require(script.Parent.ProfileController)
local ScreenController = require(script.Parent.ScreenController)
local WorldController = require(script.Parent.WorldController)

-- See LifeService in the server.
type LifeOver = { By: number, Life: Levels.Life, Earned: number, Record: boolean }

local FADE_SECONDS = 0.3
-- When the cells disappear, the summary is about to arrive: the menu waits for it.
local SUMMARY_SECONDS = 1.5
-- Keys do nothing until a screen has been visible for this long: the player could still be
-- pressing the ones of the game.
local KEYS_SECONDS = 0.9
local PLAY_KEYS = { Enum.KeyCode.Return, Enum.KeyCode.KeypadEnter, Enum.KeyCode.Space }

local menu: MenuView.MenuView
local summary: SummaryView.SummaryView
local skins: SkinsWindow.SkinsWindow
local records: RecordsWindow.RecordsWindow
local settings: SettingsWindow.SettingsWindow
local windows: { [string]: WindowView.WindowView } = {}
local menuFader: Fader.Fader
local summaryFader: Fader.Fader

local lifeOver: LifeOver? = nil -- the last life, until the player leaves its summary
local newSkins: { number } = {} -- unlocked since the last life began
local opened: string? = nil -- window

local MenuController = {
	Priority = 54,
	_waiting = 0, -- seconds that the menu keeps waiting for the summary
	_shown = 0, -- seconds that the current screen has been visible
	_watched = -1,
}

local function nameOf(owner: number): string?
	local contender = WorldController.Contenders[owner]
	return if contender then contender.Name else nil
end

-- Decides which screen is visible.
local function refresh()
	local outside = WorldController.Joined and not WorldController.Playing
	local showsSummary = outside and lifeOver ~= nil
	local showsMenu = outside and lifeOver == nil and MenuController._waiting <= 0
	if (showsSummary and not summaryFader.Visible) or (showsMenu and not menuFader.Visible) then
		MenuController._shown = 0
	end
	if showsSummary and not summaryFader.Visible and lifeOver then
		summary.Show({
			Killer = nameOf(lifeOver.By),
			Life = lifeOver.Life,
			Earned = lifeOver.Earned,
			Record = lifeOver.Record,
			Experience = ProfileController.Profile.Experience,
			Skins = newSkins,
		})
	end
	if not showsMenu then
		opened = nil
	end
	for name, window in windows do
		if name ~= opened then
			window.Frame.Visible = false
		elseif not window.Frame.Visible then
			window.Open()
		end
	end
	summaryFader:Set(showsSummary, FADE_SECONDS)
	menuFader:Set(showsMenu and opened == nil, FADE_SECONDS)
	ScreenController:SetDimmed(showsSummary or showsMenu)
end

local function onStateChanged()
	if WorldController.Playing then
		lifeOver = nil
		MenuController._waiting = 0
		table.clear(newSkins)
	elseif WorldController.Life > 0 and lifeOver == nil then
		MenuController._waiting = SUMMARY_SECONDS
	end
	refresh()
end

local function showProfile()
	local profile = ProfileController.Profile
	menu.SetLevel(Levels.of(profile.Experience))
	menu.Notice.Text = if ProfileController.Arrived and not profile.Saved then say("NotSaved") else ""
	settings.Show(profile.Settings)
	records.Show(profile, ProfileController.Records)
	local me = WorldController.Me
	skins.Show(profile, Config.Theme.Cells[if me then me.ColorIndex else 1])
end

local function open(name: string?)
	opened = name
	refresh()
end

local function choose(name: string, value: any)
	ProfileController:Choose(name, value)
end

local function fit()
	for _, window in windows do
		window.Fit(ScreenController.Size)
	end
	summary.Fit(ScreenController.Size)
end

function MenuController.Init(_self: any)
	menu = MenuView.new(ScreenController.Canvas)
	summary = SummaryView.new(ScreenController.Canvas)
	skins = SkinsWindow.new(ScreenController.Canvas, choose)
	records = RecordsWindow.new(ScreenController.Canvas)
	settings = SettingsWindow.new(ScreenController.Canvas, choose)
	windows.Skins, windows.Records, windows.Settings = skins.Window, records.Window, settings.Window
	windows.Help = HelpWindow.new(ScreenController.Canvas)
	menuFader, summaryFader = Fader.new(menu.Frame), Fader.new(summary.Frame)

	for name, window in windows do
		menu.Tabs[name].Activated:Connect(function()
			open(name)
		end)
		window.Close.Activated:Connect(function()
			open(nil)
		end)
	end
	for _, button in { menu.Play, summary.PlayAgain } do
		button.Activated:Connect(function()
			WorldController:RequestSpawn()
		end)
	end
	summary.Menu.Activated:Connect(function()
		lifeOver = nil
		refresh()
	end)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		local isReady = (menuFader.Visible or summaryFader.Visible) and MenuController._shown > KEYS_SECONDS
		if isReady and not processed and table.find(PLAY_KEYS, input.KeyCode) then
			WorldController:RequestSpawn()
		end
	end)

	onWorldEvent("LifeOver", function(data: LifeOver)
		lifeOver = data
		refresh()
	end)
	ProfileController.SkinUnlocked:Connect(function(index: number)
		table.insert(newSkins, index)
	end)
	ProfileController.Changed:Connect(showProfile)
	ProfileController.RecordsChanged:Connect(showProfile)
	WorldController.ContenderChanged:Connect(function(contender: WorldController.Contender)
		if contender == WorldController.Me then
			showProfile()
		end
	end)
	WorldController.StateChanged:Connect(onStateChanged)
	ScreenController.Resized:Connect(fit)
	fit()
	showProfile()
	refresh()
end

function MenuController.Update(self: any, dt: number)
	self._shown += dt
	if self._waiting > 0 then
		self._waiting -= dt
		if self._waiting <= 0 then
			refresh()
		end
	end
	local watched = WorldController.Followed
	if menuFader.Visible and watched ~= self._watched then
		self._watched = watched
		local name = nameOf(watched)
		menu.Watching.Text = if name then say("Watching", { name = name }) else ""
	end
end

return MenuController
