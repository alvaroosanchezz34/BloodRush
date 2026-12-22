--!strict
--[[
	NewsController
	Short messages at the top of the screen: who the player has absorbed, who wears the
	crown, a new level. The newest is below the others and each one goes away by itself.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local onWorldEvent = require(script.Parent.Parent.Netcode.onWorldEvent)
local Fader = require(script.Parent.Parent.View.Fader)
local Ui = require(script.Parent.Parent.View.Ui)
local say = require(script.Parent.Parent.View.say)
local EventController = require(script.Parent.EventController)
local ProfileController = require(script.Parent.ProfileController)
local RankingController = require(script.Parent.RankingController)
local ScreenController = require(script.Parent.ScreenController)
local WorldController = require(script.Parent.WorldController)

local COLORS = Config.Theme.Ui
local LINES = 3
local LINE_HEIGHT = 30
local TOP = 62 -- under the buttons of Roblox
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
}

local function place()
	for index, line in lines do
		line.Label.Position = UDim2.new(0.5, 0, 0, TOP + (index - 1) * LINE_HEIGHT)
	end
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
			Size = UDim2.fromOffset(640, LINE_HEIGHT),
			Font = Config.Theme.Fonts.Strong,
			TextSize = 18,
			Parent = ScreenController.Canvas,
		}, { Ui.textShadow() })
		lines[index] = { Label = label, Fader = Fader.new(label), Rest = 0 }
	end
	place()

	WorldController.StateChanged:Connect(function()
		if not WorldController.Playing then
			for _, line in lines do
				line.Rest = 0
				line.Fader:Set(false, FADE_SECONDS)
			end
		end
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
	ProfileController.LevelUp:Connect(function(level: number)
		NewsController:Say(say("LevelUp", { level = level }), COLORS.AccentStart)
	end)
	ProfileController.SkinUnlocked:Connect(function(index: number)
		NewsController:Say(say("NewSkin", { name = say("Skin" .. Config.Skins[index].Id) }), COLORS.AccentStart)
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
