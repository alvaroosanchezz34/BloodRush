--!strict
--[[
	RoundViewController
	Shows how the round goes while the player is in the arena (see RoundController).
]]

local Fader = require(script.Parent.Parent.View.Fader)
local RoundView = require(script.Parent.Parent.View.RoundView)
local Ui = require(script.Parent.Parent.View.Ui)
local say = require(script.Parent.Parent.View.say)
local NewsController = require(script.Parent.NewsController)
local RankingController = require(script.Parent.RankingController)
local RoundController = require(script.Parent.RoundController)
local ScreenController = require(script.Parent.ScreenController)
local WorldController = require(script.Parent.WorldController)

local FADE_SECONDS = 0.35
local SHOW_SECONDS = 0.25 -- between two updates
local URGENT_SECONDS = 15 -- before the end

local view: RoundView.RoundView
local fader: Fader.Fader

local RoundViewController = {
	Priority = 53,
	_time = 0,
}

local function refresh()
	local visible = WorldController.Playing and RoundController.Round ~= nil
	fader:Set(visible, FADE_SECONDS)
	NewsController:SetTop(if visible then RoundView.BOTTOM + 6 else nil)
	RoundViewController._time = 0
end

local function show()
	local left = RoundController:SecondsLeft() or 0
	local toClose = RoundController:SecondsToClose()
	local ranking, me = RankingController.Ranking, WorldController.Me
	local waits = toClose ~= nil and toClose > 0
	view.Show({
		Time = Ui.duration(math.ceil(if waits then toClose :: number else left)),
		Caption = say(if waits then "ClosesIn" elseif toClose then "Closing" else "TimeLeft"),
		IsUrgent = left <= URGENT_SECONDS or (toClose ~= nil and not waits),
		Alive = ranking.Total,
		Teams = ranking.Teams,
		Team = if me then me.Team else 0,
	})
end

function RoundViewController.Init(_self: any)
	view = RoundView.new(ScreenController.Canvas)
	fader = Fader.new(view.Frame)
	WorldController.StateChanged:Connect(refresh)
	RoundController.Changed:Connect(refresh)
	refresh()
end

function RoundViewController.Update(self: any, dt: number)
	self._time -= dt
	if fader.Visible and self._time <= 0 then
		self._time = SHOW_SECONDS
		show()
	end
end

return RoundViewController
