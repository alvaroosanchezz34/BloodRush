--!strict
--[[
	MenuController
	What is on screen while the player is not in the arena: the start screen, its windows
	and, after a life or a round, its summary. It only asks the server for a new cell; the
	screen changes when the server says that it is there.

	Other controllers can add windows (see Add). They are not built until they are opened.

	Whoever comes for the first time does not see any of this: they play at once, and the menu
	and what they are given wait until that first life is over. Until it is known who has come,
	it says that the arena is on its way.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Goods = require(Shared.Config.Goods)
local Calendar = require(Shared.Economy.Calendar)
local Missions = require(Shared.Economy.Missions)
local Choices = require(Shared.Progress.Choices)
local Items = require(Shared.Progress.Items)
local Levels = require(Shared.Progress.Levels)
local Signal = require(Shared.Util.Signal)

local onWorldEvent = require(script.Parent.Parent.Netcode.onWorldEvent)
local CupWindow = require(script.Parent.Parent.View.CupWindow)
local Fader = require(script.Parent.Parent.View.Fader)
local HelpWindow = require(script.Parent.Parent.View.HelpWindow)
local MenuView = require(script.Parent.Parent.View.MenuView)
local SettingsWindow = require(script.Parent.Parent.View.SettingsWindow)
local SummaryView = require(script.Parent.Parent.View.SummaryView)
local Ui = require(script.Parent.Parent.View.Ui)
local WindowView = require(script.Parent.Parent.View.WindowView)
local describeBonus = require(script.Parent.Parent.View.describeBonus)
local describeMission = require(script.Parent.Parent.View.describeMission)
local say = require(script.Parent.Parent.View.say)
local CupController = require(script.Parent.CupController)
local PartyController = require(script.Parent.PartyController)
local ProfileController = require(script.Parent.ProfileController)
local RewardController = require(script.Parent.RewardController)
local RoundController = require(script.Parent.RoundController)
local ScreenController = require(script.Parent.ScreenController)
local WorldController = require(script.Parent.WorldController)

export type Page = {
	Window: WindowView.WindowView,
	Show: () -> (), -- draws what there is now
	Fit: ((screen: Vector2) -> ())?, -- instead of the one of its window
}

-- See LifeService and Economy in the server.
type LifeOver = {
	By: number,
	Life: Levels.Life,
	Outcome: {
		Earned: number,
		Sparks: number,
		Points: number,
		Cup: number,
		Record: boolean,
		Missions: { { Period: Calendar.Period, Index: number } },
		Won: { ProfileController.Won },
	},
}

-- When the cells disappear, the summary is about to arrive: the menu waits for it.
local SUMMARY_SECONDS = 1.5
-- Keys do nothing until a screen has been visible for this long: the player could still be
-- pressing the ones of the game.
local KEYS_SECONDS = 0.9
local FADE_SECONDS = 0.35
local GUIDE = Config.Guide
local PLAY_KEYS = { Enum.KeyCode.Return, Enum.KeyCode.KeypadEnter, Enum.KeyCode.Space }

local menu: MenuView.MenuView
local summary: SummaryView.SummaryView
local connecting: Fader.Fader
local builders: { [string]: () -> Page } = {}
local pages: { [string]: Page } = {} -- the windows that have been opened at some moment
local dots: { [string]: boolean } = {}

local lifeOver: LifeOver? = nil -- the last life, until the player leaves its summary
local unlocked: { Items.Item } = {} -- by playing, since the last life began
local opened: string? = nil -- window
local screen: string? = nil -- "Menu", "Summary" or nothing
local isDecided = false -- whether the player has to see the menu or play at once

local MenuController = {
	Priority = 54,
	Won = Signal.new(), -- the summary of a round that has been won appears
	_waiting = GUIDE.ProfileSeconds, -- seconds that the menu keeps waiting for something else
	_shown = 0, -- seconds that the current screen has been visible
	_second = 0, -- until what depends on the time is written again
}

local function nameOf(owner: number): string?
	local contender = WorldController.Contenders[owner]
	return if contender then contender.Name else nil
end

-- The paint of the player, for the pictures (position in Config.Paints).
function MenuController.Paint(_self: any): number
	local me = WorldController.Me
	return if me then me.Outfit.Paint else 1
end

-- What the round of the chosen arena is doing, for whoever is not in it.
local function statusOf(): string
	local round = RoundController.Round
	if round == nil then
		return ""
	end
	local seconds = RoundController:SecondsLeft()
	local time = if seconds then Ui.duration(math.ceil(seconds)) else nil
	if round.State == "Gathering" then
		return if time then say("StartsIn", { time = time }) else ""
	elseif round.State == "Over" then
		return say("NextRound", { time = time or "" })
	end
	return say(if WorldController.Waiting then "NextRoundAtMost" else "RoundEnds", { time = time or "" })
end

local function noticeOf(): string
	local profile = ProfileController.Profile
	if ProfileController.Arrived and not profile.Saved then
		return say("NotSaved")
	end
	return describeBonus(profile, ProfileController:Now())
end

local function countFriends(): number
	local count = 0
	for _, player in Players:GetPlayers() do
		if PartyController:IsFriend(player.UserId) then
			count += 1
		end
	end
	return count
end

local function showMenu()
	local profile = ProfileController.Profile
	local level, experience, needed = Levels.of(profile.Experience)
	local watched = nameOf(WorldController.Followed)
	menu.Show({
		Level = level,
		Experience = math.floor(experience),
		Needed = needed,
		Profile = profile,
		Arena = math.max(WorldController.WantedArena, 1),
		Crowds = WorldController.Crowds,
		Waiting = WorldController.Waiting,
		Status = statusOf(),
		Notice = noticeOf(),
		Watching = if watched then say("Watching", { name = watched }) else "",
		Outfit = Choices.outfit(profile.Look, MenuController:Paint()),
		Dots = dots,
		Members = PartyController.Members,
		Friends = countFriends(),
		Place = CupController:Place(),
		CupTime = Ui.countdown(CupController:SecondsLeft()),
	})
end

local function titleOf(over: LifeOver): (string, boolean)
	local round, killer = over.Life.Round, nameOf(over.By)
	local hasTeams = Config.Modes[over.Life.Mode].Teams > 0
	if round and round.Place == 1 then
		return say(if hasTeams then "TeamWon" else "YouWon"), true
	elseif round and hasTeams then
		return say("TeamPlace", { place = round.Place }), false
	elseif killer then
		return say("AbsorbedBy", { name = killer }), false
	end
	return say("LifeOver"), false
end

local function showSummary(over: LifeOver)
	local outcome, round = over.Outcome, over.Life.Round
	local experience = ProfileController.Profile.Experience
	local title, isVictory = titleOf(over)
	local notes: { string } = {}
	if round and round.Place > 1 and Config.Modes[over.Life.Mode].Teams == 0 then
		table.insert(notes, say("RoundPlace", { place = round.Place }))
	end
	if outcome.Record then
		table.insert(notes, say("NewRecord"))
	end
	local level = Levels.of(experience)
	if level > Levels.of(experience - outcome.Earned) then
		table.insert(notes, say("LevelUp", { level = level }))
	end
	if #unlocked == 1 then
		table.insert(notes, say("NewItem", { name = say("Item" .. unlocked[1].Id) }))
	elseif #unlocked > 1 then
		table.insert(notes, say("NewItems", { count = #unlocked }))
	end
	local missions: { string } = {}
	for _, done in outcome.Missions do
		local period = Calendar.period(done.Period, ProfileController:Now())
		local mission = Missions.at(done.Period, period)[done.Index]
		table.insert(missions, say("MissionDone", { mission = describeMission(mission), sparks = mission.Sparks }))
	end
	local prizes: { Goods.Good } = {}
	for _, won in outcome.Won do
		table.insert(prizes, { Kind = won.Kind, Count = won.Count, Item = won.Item })
	end
	summary.Show({
		Title = title,
		IsVictory = isVictory,
		Notes = notes,
		Life = over.Life,
		Earned = outcome.Earned,
		Sparks = outcome.Sparks,
		Points = outcome.Points,
		Cup = outcome.Cup,
		Experience = experience,
		Missions = missions,
		Prizes = prizes,
	})
	if isVictory then
		MenuController.Won:Fire()
	end
end

-- Decides what is visible.
local function refresh()
	local outside = WorldController.Joined and not WorldController.Playing
	local wanted: string? = nil
	if outside and lifeOver then
		wanted = "Summary"
	elseif outside and MenuController._waiting <= 0 then
		wanted = "Menu"
	end
	if wanted ~= "Menu" then
		opened = nil
	end
	if wanted ~= screen then
		screen = wanted
		MenuController._shown = 0
		summary.Frame.Visible = wanted == "Summary"
		if wanted == "Summary" and lifeOver then
			showSummary(lifeOver)
		elseif wanted == "Menu" then
			menu.Open()
		end
		ScreenController:SetDimmed(wanted ~= nil)
		if wanted then
			RewardController:Release()
		end
	end
	if wanted or WorldController.Playing then
		connecting:Set(false, FADE_SECONDS)
	end
	menu.Frame.Visible = wanted == "Menu" and opened == nil
	for name, page in pages do
		if name ~= opened then
			page.Window.Frame.Visible = false
		elseif not page.Window.Frame.Visible then
			page.Show()
			page.Window.Open()
		end
	end
	if wanted == "Menu" then
		showMenu()
	end
end

-- Asks for a new cell, or stops waiting for it.
local function play()
	if WorldController.Waiting then
		WorldController:CancelSpawn()
	else
		WorldController:RequestSpawn()
	end
end

-- When it is known who has come.
local function decide()
	if isDecided or not ProfileController.Arrived or not WorldController.Joined then
		return
	elseif PartyController.Expected and #PartyController.Members == 0 then
		return -- they have to play where their friend is
	end
	isDecided = true
	local profile = ProfileController.Profile
	MenuController._waiting = 0
	if GUIDE.PlaysAtOnce and profile.Saved and profile.Lives == 0 and not WorldController.Playing then
		MenuController._waiting = SUMMARY_SECONDS -- and then the menu, if there is no cell yet
		play()
	end
end

local function onStateChanged()
	decide()
	if WorldController.Playing then
		lifeOver = nil
		MenuController._waiting = 0
		table.clear(unlocked)
	elseif WorldController.Waiting then
		lifeOver = nil -- they want to play again; the menu tells when it will be
		MenuController._waiting = 0
	elseif WorldController.Life > 0 and lifeOver == nil and screen == nil then
		MenuController._waiting = SUMMARY_SECONDS
	end
	refresh()
end

-- Something of what is shown has changed.
local function redraw()
	if screen == "Menu" then
		showMenu()
		if opened then
			pages[opened].Show()
		end
	end
end

local function fitPage(page: Page)
	if page.Fit then
		page.Fit(ScreenController.Size)
	else
		page.Window.Fit(ScreenController.Size)
	end
end

local function fit()
	menu.Fit(ScreenController.Size)
	summary.Fit(ScreenController.Size)
	for _, page in pages do
		fitPage(page)
	end
end

-- Opens a window, or closes the one that is open.
function MenuController.Open(_self: any, name: string?)
	if name and pages[name] == nil then
		local page = builders[name]()
		pages[name] = page
		Ui.onPress(page.Window.Close, function()
			MenuController:Open(nil)
		end)
		fitPage(page)
	end
	opened = name
	refresh()
end

-- Whether the start screen is there, without any window.
function MenuController.IsAtStart(_self: any): boolean
	return screen == "Menu" and opened == nil
end

local function leaveSummary()
	lifeOver = nil
	refresh()
end

-- One step back: from a window or from the summary to the start screen.
function MenuController.Back(self: any)
	if opened then
		self:Open(nil)
	elseif screen == "Summary" then
		leaveSummary()
	end
end

-- What the player can use right now: a window, the start screen, the summary or nothing.
function MenuController.Root(_self: any): GuiObject?
	if opened then
		return pages[opened].Window.Frame
	elseif screen == "Menu" then
		return menu.Frame
	end
	return if screen == "Summary" then summary.Frame else nil
end

-- Adds the window that is opened with the button of that name.
function MenuController.Add(_self: any, name: string, build: () -> Page)
	builders[name] = build
	Ui.onPress(menu.Tabs[name], function()
		MenuController:Open(name)
	end)
end

-- Marks the button of a window: there is something new in it.
function MenuController.SetDot(_self: any, name: string, isNew: boolean)
	if dots[name] ~= isNew then
		dots[name] = isNew
		redraw()
	end
end

local function choose(name: string, value: any)
	ProfileController:Choose(name, value)
end

function MenuController.Init(self: any)
	menu = MenuView.new(ScreenController.Canvas)
	summary = SummaryView.new(ScreenController.Canvas)
	local waitText = Ui.text({
		Name = "Connecting",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -130),
		Size = UDim2.fromOffset(620, 26),
		TextSize = 18,
		Text = say("Connecting"),
		Parent = ScreenController.Canvas,
	}, { Ui.textShadow() })
	connecting = Fader.new(waitText)
	connecting:Set(true, 0)
	self:Add("Cup", function(): Page
		local cup = CupWindow.new(ScreenController.Canvas)
		return {
			Window = cup.Window,
			Show = function()
				cup.Show({
					Week = {
						Cup = CupController.State,
						List = CupController:List(),
						UserId = (Players.LocalPlayer :: Player).UserId,
						Place = CupController:Place(),
						Lives = CupController:Lives(),
						Claimed = ProfileController:Term("Week").Claimed,
					},
					Seconds = CupController:SecondsLeft(),
					Profile = ProfileController.Profile,
					Records = ProfileController.Records,
					Paint = MenuController:Paint(),
				})
			end,
		}
	end)
	self:Add("Settings", function(): Page
		local settings = SettingsWindow.new(ScreenController.Canvas, choose)
		return {
			Window = settings.Window,
			Show = function()
				settings.Show(ProfileController.Profile.Settings)
			end,
		}
	end)
	self:Add("Help", function(): Page
		return { Window = HelpWindow.new(ScreenController.Canvas), Show = function() end }
	end)

	for index, button in menu.Modes do
		Ui.onPress(button, function()
			WorldController:RequestArena(index)
			redraw()
		end)
	end
	Ui.onPress(menu.Play, play)
	Ui.onPress(summary.PlayAgain, play)
	Ui.onPress(summary.Menu, leaveSummary)
	UserInputService.InputBegan:Connect(function(input: InputObject, processed: boolean)
		if processed or table.find(PLAY_KEYS, input.KeyCode) == nil then
			return
		elseif RewardController.Showing then
			if RewardController.Seconds > KEYS_SECONDS then
				MenuController._shown = 0 -- the next time that they press it is not to play yet
				RewardController:Continue()
			end
		elseif screen ~= nil and opened == nil and MenuController._shown > KEYS_SECONDS then
			if not WorldController.Waiting then
				play()
			end
		end
	end)

	onWorldEvent("LifeOver", function(data: LifeOver)
		lifeOver = data
		screen = nil -- there can be another summary on screen, of a life that is not the last one
		refresh()
	end)
	ProfileController.Unlocked:Connect(function(item: Items.Item)
		table.insert(unlocked, item)
	end)
	for _, signal in
		{
			ProfileController.Changed,
			ProfileController.RecordsChanged,
			CupController.Changed,
			RoundController.Changed,
			WorldController.CrowdsChanged,
			PartyController.Changed,
		} :: { any }
	do
		signal:Connect(redraw)
	end
	WorldController.ContenderChanged:Connect(function(contender: WorldController.Contender)
		if contender == WorldController.Me then
			redraw()
		end
	end)
	WorldController.StateChanged:Connect(onStateChanged)
	for _, signal in { ProfileController.Changed, PartyController.Changed } :: { any } do
		signal:Connect(function()
			if not isDecided then
				decide()
				refresh()
			end
		end)
	end
	ScreenController.Resized:Connect(fit)
	fit()
	refresh()
end

function MenuController.Update(self: any, dt: number)
	self._shown += dt
	if self._waiting > 0 and WorldController.Joined then
		self._waiting -= dt
		if self._waiting <= 0 then
			isDecided = true
			refresh()
		end
	end
	self._second -= dt
	if self._second <= 0 then
		self._second = 1
		redraw()
	end
end

return MenuController
