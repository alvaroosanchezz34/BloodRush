--!strict
--[[
	GuideController
	Explains the game while it is played, to whoever is in one of their first lives: one card
	at a time, when what it says is about to be useful, and each one only once. The others only
	get a reminder of the keys, and after some lives not even that.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Crystals = require(Shared.Simulation.Crystals)
local Intent = require(Shared.Simulation.Intent)
local Whirlpools = require(Shared.Simulation.Whirlpools)

local GuideView = require(script.Parent.Parent.View.GuideView)
local Pictures = require(script.Parent.Parent.View.Pictures)
local say = require(script.Parent.Parent.View.say)
local ActionsController = require(script.Parent.ActionsController)
local EventController = require(script.Parent.EventController)
local InputController = require(script.Parent.InputController)
local ProfileController = require(script.Parent.ProfileController)
local ScreenController = require(script.Parent.ScreenController)
local WorldController = require(script.Parent.WorldController)

local GUIDE = Config.Guide
local MOST_WIDTH = 440
local SIDE = 16
-- What there is in the lower right corner: the buttons of a touch screen or the map.
local CORNER = { Touch = 246, Other = 186 }

type Lesson = GuideView.Lesson & {
	IsReady: () -> boolean, -- it is time to explain it
	-- What the player has to do. Without any of these, there is only something to know.
	IsDone: (() -> boolean)?,
	Action: number?, -- see Intent
	Button: string?, -- the one of a touch screen that does it
}

local view: GuideView.GuideView
local current: Lesson? = nil -- in the card
local known: { [string]: boolean } = {} -- the lessons that are over, by Id
local tried: { [string]: boolean } = {} -- those that did not work in this life
local firstMass: number? = nil -- of this life

local GuideController = {
	Priority = 57,
	_teaches = false,
	_isDone = false, -- what the card asks for
	_left = 0, -- seconds that the card or the reminder have left
	_rest = 0, -- seconds until there can be another card
}

local function masses(): (number, number)
	local total, biggest = 0, 0
	for _, cell in WorldController.OwnCells do
		total += cell.Mass
		biggest = math.max(biggest, cell.Mass)
	end
	return total, biggest
end

-- Whether that place is near one of the cells of the player.
local function isNear(x: number, z: number): boolean
	for _, cell in WorldController.OwnCells do
		if (cell.X - x) ^ 2 + (cell.Z - z) ^ 2 < GUIDE.Near ^ 2 then
			return true
		end
	end
	return false
end

local LESSONS: { Lesson } = {
	{
		Id = "Move",
		Draw = Pictures.eat,
		Keys = Config.Input.Move,
		IsReady = function()
			return true
		end,
		IsDone = function()
			return firstMass ~= nil and masses() >= firstMass + GUIDE.Grow
		end,
	},
	{
		Id = "Absorb",
		Draw = Pictures.absorb,
		IsReady = function()
			for _, cell in WorldController.Cells do
				if cell.Owner ~= WorldController.Followed then
					return true
				end
			end
			return false
		end,
	},
	{
		Id = "Split",
		Draw = Pictures.divide,
		Keys = Config.Input.Split,
		Action = Intent.SPLIT,
		Button = "Split",
		IsReady = function()
			local _, biggest = masses()
			return biggest >= GUIDE.SplitMass
		end,
	},
	{
		Id = "Throw",
		Draw = Pictures.throw,
		Keys = Config.Input.Throw,
		Action = Intent.THROW,
		Button = "Throw",
		IsReady = function()
			local _, biggest = masses()
			return biggest >= GUIDE.ThrowMass
		end,
	},
	{
		Id = "Crystal",
		Draw = Pictures.crystal,
		IsReady = function()
			local crystals = EventController.Crystals
			for index = 1, Crystals.COUNT do
				if crystals:IsStanding(index) and isNear(crystals:At(index, WorldController.DrawTick)) then
					return true
				end
			end
			return false
		end,
	},
	{
		Id = "Whirlpool",
		Draw = Pictures.whirlpool,
		IsReady = function()
			local ground = WorldController.Ground
			for index = 1, Whirlpools.count(ground) do
				if isNear(Whirlpools.place(ground, index, WorldController.DrawTick)) then
					return true
				end
			end
			return false
		end,
	},
}

local function show(lesson: Lesson)
	-- How to move is the only thing that is different with each device.
	local text = say("Guide" .. lesson.Id .. if lesson.Id == "Move" then InputController.Scheme else "")
	view.Show(lesson.Id, text)
	ActionsController:Highlight(lesson.Button)
end

local function hide()
	current = nil
	GuideController._rest = GUIDE.RestSeconds
	view.Hide()
	ActionsController:Highlight(nil)
end

local function finish()
	GuideController._isDone, GuideController._left = true, GUIDE.DoneSeconds
	view.Finish()
	ActionsController:Highlight(nil)
end

local function place()
	local screen = ScreenController.Size
	local right = screen.X - (if InputController.Scheme == "Touch" then CORNER.Touch else CORNER.Other)
	local width = math.min(MOST_WIDTH, right - SIDE)
	view.Place(math.min(screen.X / 2, right - width / 2), width)
end

local function onStateChanged()
	hide()
	view.Remind(false)
	table.clear(tried)
	firstMass = nil
	GuideController._teaches, GuideController._left = false, 0
	if not WorldController.Playing then
		return
	end
	local lives = ProfileController.Profile.Lives
	if lives < GUIDE.NewLives then
		GuideController._teaches, GuideController._rest = true, 0
	elseif lives < GUIDE.HintLives and InputController.Scheme ~= "Touch" then
		GuideController._left = GUIDE.HintSeconds
		view.Remind(true)
	end
end

function GuideController.Init(_self: any)
	view = GuideView.new(ScreenController.Canvas, LESSONS :: { any })
	WorldController.StateChanged:Connect(onStateChanged)
	InputController.SchemeChanged:Connect(function()
		place()
		if current and not GuideController._isDone then
			show(current)
		end
	end)
	InputController.Acted:Connect(function(action: number)
		local _, biggest = masses()
		local least = if action == Intent.SPLIT then Config.Cell.Split.MinMass else Config.Cell.Throw.MinMass
		if biggest < least then
			return -- nothing has happened
		end
		for _, lesson in LESSONS do
			if lesson.Action == action and not known[lesson.Id] then
				known[lesson.Id] = true
				if lesson == current then
					finish()
				end
			end
		end
	end)
	ScreenController.Resized:Connect(place)
	place()
end

function GuideController._teach(self: any, dt: number)
	local lesson = current
	if lesson == nil then
		self._rest -= dt
		if self._rest > 0 then
			return
		end
		for _, each in LESSONS do
			if not known[each.Id] and not tried[each.Id] and each.IsReady() then
				local isTask = each.IsDone ~= nil or each.Action ~= nil
				current, self._isDone = each, false
				self._left = if isTask then GUIDE.TaskSeconds else GUIDE.TipSeconds
				show(each)
				return
			end
		end
		return
	end
	if not self._isDone and lesson.IsDone and lesson.IsDone() then
		known[lesson.Id] = true
		finish()
	end
	self._left -= dt
	if self._left <= 0 then
		local isTask = lesson.IsDone ~= nil or lesson.Action ~= nil
		if isTask and not self._isDone then
			tried[lesson.Id] = true -- perhaps in the next life
		else
			known[lesson.Id] = true
		end
		hide()
	end
end

function GuideController.Update(self: any, dt: number)
	if not WorldController.Playing then
		return
	elseif self._teaches then
		local total = masses()
		if firstMass == nil and total > 0 then
			firstMass = total
		end
		self:_teach(dt)
	elseif self._left > 0 then
		self._left -= dt
		if self._left <= 0 then
			view.Remind(false)
		end
	end
end

return GuideController
