--!strict
--[[
	ContestController
	Shows the ranking and the minimap while the player is in the arena.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Fader = require(script.Parent.Parent.View.Fader)
local MinimapView = require(script.Parent.Parent.View.MinimapView)
local RankingView = require(script.Parent.Parent.View.RankingView)
local Wear = require(script.Parent.Parent.View.Wear)
local CameraController = require(script.Parent.CameraController)
local InputController = require(script.Parent.InputController)
local NewsController = require(script.Parent.NewsController)
local RankingController = require(script.Parent.RankingController)
local ScreenController = require(script.Parent.ScreenController)
local WorldController = require(script.Parent.WorldController)

local THEME = Config.Theme
local FADE_SECONDS = 0.35
local MAP_SECONDS = 0.05 -- between two updates of the map
local MAP_SIZE = 156
local TOUCH_MAP_SIZE, TOUCH_MAP_LEFT = 112, 14
local SHORT_SCREEN = 560 -- below this height the ranking has fewer places
local SHORT_PLACES = 5

local ranking: RankingView.RankingView
local minimap: MinimapView.MinimapView
local rankingFader: Fader.Fader
local minimapFader: Fader.Fader

local ContestController = {
	Priority = 52,
	_mapTime = 0,
	_kingX = 0, -- the server only tells it once per second
	_kingZ = 0,
	_king = 0,
}

local function entryOf(place: number, owner: number, mass: number?): RankingView.Entry
	local contender = WorldController.Contenders[owner]
	return {
		Place = place,
		Name = if contender then contender.Name else "?",
		Mass = mass,
		Color = if contender then Wear.tint(contender) else THEME.Ui.MutedText,
		IsKing = owner == RankingController.Ranking.King,
		IsMe = WorldController.Me ~= nil and owner == WorldController.Me.Owner,
		IsWild = contender ~= nil and contender.UserId == 0,
		IsCompanion = contender ~= nil and WorldController:IsCompanion(contender),
	}
end

local function showRanking()
	local state = RankingController.Ranking
	local places = if ScreenController.Size.Y < SHORT_SCREEN then SHORT_PLACES else Config.Contest.Ranking.Places
	local entries: { RankingView.Entry } = {}
	for place = 1, math.min(places, #state.Top) do
		table.insert(entries, entryOf(place, state.Top[place].Owner, state.Top[place].Mass))
	end
	local me = WorldController.Me
	if me and state.Place > places then
		local own = state.Top[state.Place]
		table.insert(entries, entryOf(state.Place, me.Owner, if own then own.Mass else nil))
	end
	ranking.Show(entries)
end

-- Those who are in the group of the player, each one with their colour.
local function companions(): { MinimapView.Companion }
	local list: { MinimapView.Companion } = {}
	for _, companion in RankingController.Ranking.Companions do
		local contender = WorldController.Contenders[companion.Owner]
		if contender then
			table.insert(list, { X = companion.X, Z = companion.Z, Color = Wear.tint(contender) })
		end
	end
	return list
end

local function arrange()
	if InputController.Scheme == "Touch" then
		-- The thumbs cover the lower corners.
		minimap:Place(Vector2.zero, UDim2.fromOffset(TOUCH_MAP_LEFT, 66), TOUCH_MAP_SIZE)
		NewsController:SetSides(TOUCH_MAP_LEFT + TOUCH_MAP_SIZE, RankingView.SIDE)
	else
		minimap:Place(Vector2.one, UDim2.new(1, -18, 1, -18), MAP_SIZE)
		NewsController:SetSides(0, RankingView.SIDE)
	end
	showRanking()
end

local function refresh()
	local visible = WorldController.Playing
	rankingFader:Set(visible, FADE_SECONDS)
	minimapFader:Set(visible, FADE_SECONDS)
end

function ContestController.Init(_self: any)
	ranking = RankingView.new(ScreenController.Canvas)
	minimap = MinimapView.new(ScreenController.Canvas)
	rankingFader = Fader.new(ranking.Frame)
	minimapFader = Fader.new(minimap.Frame)
	RankingController.Changed:Connect(showRanking)
	WorldController.ContenderChanged:Connect(showRanking)
	WorldController.StateChanged:Connect(refresh)
	InputController.SchemeChanged:Connect(arrange)
	ScreenController.Resized:Connect(arrange)
	arrange()
	refresh()
end

function ContestController.Update(self: any, dt: number)
	self._mapTime -= dt
	if not WorldController.Playing or self._mapTime > 0 then
		return
	end
	self._mapTime = MAP_SECONDS
	local state = RankingController.Ranking
	if state.King ~= self._king then
		self._king = state.King
		self._kingX, self._kingZ = state.KingX, state.KingZ
	end
	self._kingX += (state.KingX - self._kingX) * 0.15
	self._kingZ += (state.KingZ - self._kingZ) * 0.15
	local me = WorldController.Me
	minimap:Show({
		Ground = WorldController.Ground,
		Tick = WorldController.DrawTick,
		CameraX = CameraController.X,
		CameraZ = CameraController.Z,
		HalfWidth = CameraController.HalfWidth,
		HalfHeight = CameraController.HalfHeight,
		King = if state.King ~= 0 then { X = self._kingX, Z = self._kingZ } else nil,
		Own = WorldController.OwnCells :: any,
		OwnColor = if me and me.Team == 0 then Wear.tint(me) else THEME.Ui.Text,
		Allies = state.Allies,
		AllyColor = if me and me.Team > 0 then THEME.Teams[me.Team] else THEME.Ui.Text,
		Companions = companions(),
	})
end

return ContestController
