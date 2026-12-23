--!strict
--[[
	NewsController
	Short messages at the top of the screen: who the player has absorbed, who wears the
	crown, a new level. The newest is below the others and each one goes away by itself.
	They go between the panels that are on both sides (see SetSides).
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Items = require(ReplicatedStorage.Shared.Progress.Items)

local onWorldEvent = require(script.Parent.Parent.Netcode.onWorldEvent)
local Fader = require(script.Parent.Parent.View.Fader)
local Ui = require(script.Parent.Parent.View.Ui)
local say = require(script.Parent.Parent.View.say)
local EventController = require(script.Parent.EventController)
local ProfileController = require(script.Parent.ProfileController)
local RankingController = require(script.Parent.RankingController)
local RoundController = require(script.Parent.RoundController)
local ScreenController = require(script.Parent.ScreenController)
local WorldController = require(script.Parent.WorldController)

local COLORS = Config.Theme.Ui
local LINES = 3
local LINE_HEIGHT = 30
local TOP = 62 -- under the buttons of Roblox, unless something else is there
local WIDTH = 520 -- with this one, the longest messages take a single line
local SIDE_GAP = 8
-- Size of the letters for each width that there can be, from the biggest one.
local SIZES = { { Width = WIDTH, Letters = 18 }, { Width = 420, Letters = 15 }, { Width = 0, Letters = 13 } }
local FADE_SECONDS = 0.25
local SECONDS = 4 -- that a message stays

type Line = {
	Label: TextLabel,
	Fader: Fader.Fader,
	Rest: number, -- seconds until it goes away
}

local lines: { Line } = {} -- from top to bottom

local NewsController = {
	Priority = 51,
	_top = TOP,
	_reserved = 0, -- pixels over the first line that something else is using
	_center = 0,
	_width = 0,
	_wasPlaying = false,
}

local function place()
	local top = NewsController._top + NewsController._reserved
	for index, line in lines do
		line.Label.Position = UDim2.fromOffset(NewsController._center, top + (index - 1) * LINE_HEIGHT)
	end
end

-- Leaves some room for something else over the lines (see Area). 0 gives it back.
function NewsController.Reserve(self: any, height: number)
	if height ~= self._reserved then
		self._reserved = height
		place()
	end
end

-- The free part at the top of the screen while playing: its centre, where it begins and how
-- wide it is.
function NewsController.Area(self: any): (number, number, number)
	return self._center, self._top, self._width
end

-- Where the first line goes. nil is the usual place.
function NewsController.SetTop(self: any, top: number?)
	self._top = top or TOP
	place()
end

-- How much of the screen is taken at each side. The lines stay in the middle of the screen as
-- long as they fit.
function NewsController.SetSides(self: any, left: number, right: number)
	local screen = ScreenController.Size.X
	local width = math.min(screen - left - right - 2 * SIDE_GAP, WIDTH)
	local first = left + SIDE_GAP + width / 2
	self._center = math.clamp(screen / 2, first, math.max(screen - right - SIDE_GAP - width / 2, first))
	self._width = width
	local letters = SIZES[#SIZES].Letters
	for index = #SIZES, 1, -1 do
		if width >= SIZES[index].Width then
			letters = SIZES[index].Letters
		end
	end
	for _, line in lines do
		line.Label.Size = UDim2.fromOffset(width, LINE_HEIGHT)
		line.Label.TextSize = letters
	end
	place()
end

-- Only while playing: the menu and the summary have their own place for what matters.
function NewsController.Say(_self: any, message: string, color: Color3?)
	if not WorldController.Playing then
		return
	end
	-- The first free line, or the oldest one, goes to the end.
	local chosen = 1
	for index, line in lines do
		if line.Rest <= 0 then
			chosen = index
			break
		end
	end
	local line = table.remove(lines, chosen) :: Line
	line.Label.Text = message
	line.Label.TextColor3 = color or COLORS.Text
	line.Rest = SECONDS
	line.Fader:Set(true, FADE_SECONDS)
	-- It goes after the ones that are still visible, which stay together at the top.
	local count = 0
	for index, other in lines do
		if other.Rest > 0 then
			count += 1
			table.insert(lines, count, table.remove(lines, index) :: Line)
		end
	end
	table.insert(lines, count + 1, line)
	place()
end

local function nameOf(owner: number): string
	local contender = WorldController.Contenders[owner]
	return if contender then contender.Name else "?"
end

local function isMe(owner: number): boolean
	return WorldController.Me ~= nil and WorldController.Me.Owner == owner
end

local function onAbsorb(event: any)
	local prey, eater = event.Cell, event.Eater
	if prey and eater and eater.IsOwn and not prey.IsOwn then
		-- Only when nothing is left of the other one, as far as this screen shows.
		for _, cell in WorldController.Cells do
			if cell.Owner == prey.Owner then
				return
			end
		end
		NewsController:Say(say("YouAbsorbed", { name = prey.Contender.Name }), COLORS.Positive)
	end
end

function NewsController.Init(_self: any)
	for index = 1, LINES do
		local label = Ui.text({
			Name = "News",
			AnchorPoint = Vector2.new(0.5, 0),
			Font = Config.Theme.Fonts.Strong,
			TextWrapped = true,
			Parent = ScreenController.Canvas,
		}, { Ui.textShadow() })
		lines[index] = { Label = label, Fader = Fader.new(label), Rest = 0 }
	end
	NewsController:SetSides(0, 0)

	WorldController.StateChanged:Connect(function()
		local playing, me = WorldController.Playing, WorldController.Me
		if not playing then
			for _, line in lines do
				line.Rest = 0
				line.Fader:Set(false, FADE_SECONDS)
			end
		elseif not NewsController._wasPlaying and me and me.Team > 0 then
			NewsController:Say(say("YouAreTeam", { team = say("Team" .. me.Team) }), Config.Theme.Teams[me.Team])
		end
		NewsController._wasPlaying = playing
	end)
	EventController.Absorb:Connect(onAbsorb)
	RankingController.KingChanged:Connect(function(king: number)
		if isMe(king) then
			NewsController:Say(say("YouAreKing"), COLORS.Gold)
		elseif king ~= 0 then
			NewsController:Say(say("NewKing", { name = nameOf(king) }), COLORS.Gold)
		end
	end)
	onWorldEvent("KingFell", function(news: { By: number, King: number })
		if isMe(news.By) then
			NewsController:Say(say("YouTookCrown"), COLORS.Gold)
		else
			NewsController:Say(say("KingFell", { name = nameOf(news.By) }))
		end
	end)
	RoundController.Closing:Connect(function()
		if WorldController.Playing then
			NewsController:Say(say("ArenaCloses"), COLORS.Danger)
		end
	end)
	ProfileController.LevelUp:Connect(function(level: number)
		NewsController:Say(say("LevelUp", { level = level }), COLORS.AccentStart)
	end)
	ProfileController.Unlocked:Connect(function(item: Items.Item)
		NewsController:Say(say("NewItem", { name = say("Item" .. item.Id) }), COLORS.AccentStart)
	end)
end

function NewsController.Update(_self: any, dt: number)
	for _, line in lines do
		if line.Rest > 0 then
			line.Rest -= dt
			if line.Rest <= 0 then
				line.Fader:Set(false, FADE_SECONDS)
			end
		end
	end
end

return NewsController
