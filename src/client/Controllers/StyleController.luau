--!strict
--[[
	StyleController
	Displays the server's Style Rank: rank letter + name in the rank colour, a bar showing
	progress toward the next rank, a feed of recent style actions and the score.
	Pure presentation: values arrive through StyleUpdate / StyleEvent.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local StyleConfig = require(Shared:WaitForChild("Config"):WaitForChild("StyleConfig") :: ModuleScript)
local Remotes = require(Shared:WaitForChild("Remotes"):WaitForChild("Remotes") :: ModuleScript)

local FEED_SIZE = 6
local FEED_LIFETIME = 3
local FONT = Font.fromEnum(Enum.Font.GothamBlack)
local TEXT_COLOR = Color3.fromRGB(232, 226, 214)

local StyleController = {
	Priority = 70,
}

type FeedEntry = { Label: TextLabel, Age: number }

local panel: Frame? = nil
local letter: TextLabel? = nil
local rankName: TextLabel? = nil
local barFill: Frame? = nil
local scoreText: TextLabel? = nil
local feedFrame: Frame? = nil
local feed: { FeedEntry } = {}
local shownMeter = 0
local targetMeter = 0
local rankIndex = 1
local letterPunch = 0

local function text(parent: Instance, size: UDim2, position: UDim2, textSize: number): TextLabel
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.Size = size
	label.Position = position
	label.FontFace = FONT
	label.TextSize = textSize
	label.TextColor3 = TEXT_COLOR
	label.TextStrokeTransparency = 0.4
	label.TextXAlignment = Enum.TextXAlignment.Right
	label.Parent = parent
	return label
end

local function build()
	local screen = Instance.new("ScreenGui")
	screen.Name = "BloodRushStyle"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 11

	local frame = Instance.new("Frame")
	frame.Name = "Style"
	frame.AnchorPoint = Vector2.new(1, 0)
	frame.Position = UDim2.new(1, -24, 0, 24)
	frame.Size = UDim2.fromOffset(320, 300)
	frame.BackgroundTransparency = 1
	frame.Parent = screen
	panel = frame

	letter = text(frame, UDim2.fromOffset(320, 70), UDim2.fromOffset(0, 0), 64)
	rankName = text(frame, UDim2.fromOffset(320, 22), UDim2.fromOffset(0, 70), 18)

	local back = Instance.new("Frame")
	back.Name = "Bar"
	back.AnchorPoint = Vector2.new(1, 0)
	back.Position = UDim2.new(1, 0, 0, 96)
	back.Size = UDim2.fromOffset(220, 6)
	back.BackgroundColor3 = Color3.fromRGB(20, 18, 18)
	back.BackgroundTransparency = 0.2
	back.BorderSizePixel = 0
	back.Parent = frame
	local fill = Instance.new("Frame")
	fill.Size = UDim2.fromScale(0, 1)
	fill.BorderSizePixel = 0
	fill.Parent = back
	barFill = fill

	scoreText = text(frame, UDim2.fromOffset(320, 20), UDim2.fromOffset(0, 106), 16)

	local list = Instance.new("Frame")
	list.Name = "Feed"
	list.Position = UDim2.fromOffset(0, 132)
	list.Size = UDim2.fromOffset(320, 160)
	list.BackgroundTransparency = 1
	list.Parent = frame
	local layout = Instance.new("UIListLayout")
	layout.SortOrder = Enum.SortOrder.LayoutOrder
	layout.HorizontalAlignment = Enum.HorizontalAlignment.Right
	layout.Parent = list
	feedFrame = list

	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

local feedOrder = 0

local function addFeed(label: string, points: number)
	local list = feedFrame
	if list == nil then
		return
	end
	feedOrder -= 1 -- newest on top
	local entry = text(list, UDim2.fromOffset(320, 22), UDim2.new(), 18)
	entry.LayoutOrder = feedOrder
	entry.Text = `+ {label}  {points}`
	entry.TextColor3 = StyleConfig.Ranks[rankIndex].Color
	table.insert(feed, 1, { Label = entry, Age = 0 })
	while #feed > FEED_SIZE do
		local old = table.remove(feed) :: FeedEntry
		old.Label:Destroy()
	end
	letterPunch = 1
end

local function render(dt: number)
	local frame, big, name, fill = panel, letter, rankName, barFill
	if frame == nil or big == nil or name == nil or fill == nil then
		return
	end
	shownMeter += (targetMeter - shownMeter) * (1 - math.exp(-12 * dt))
	local ranks = StyleConfig.Ranks
	local rank = ranks[rankIndex]
	local nextRank = ranks[rankIndex + 1]
	local floor = rank.Threshold
	local ceiling = if nextRank then nextRank.Threshold else StyleConfig.MaxMeter
	local progress = math.clamp((shownMeter - floor) / math.max(ceiling - floor, 1), 0, 1)

	-- Rank D with an empty meter stays hidden: the HUD only speaks when you earn it.
	frame.Visible = not (rankIndex == 1 and shownMeter < 1 and #feed == 0)
	big.Text = rank.Id
	big.TextColor3 = rank.Color
	letterPunch *= math.exp(-10 * dt)
	big.TextSize = 64 + 18 * letterPunch
	name.Text = rank.Name
	name.TextColor3 = rank.Color
	fill.Size = UDim2.fromScale(progress, 1)
	fill.BackgroundColor3 = rank.Color

	for index = #feed, 1, -1 do
		local entry = feed[index]
		entry.Age += dt
		if entry.Age > FEED_LIFETIME then
			entry.Label:Destroy()
			table.remove(feed, index)
		else
			entry.Label.TextTransparency = math.clamp((entry.Age - (FEED_LIFETIME - 0.5)) / 0.5, 0, 1)
		end
	end
end

function StyleController.Init(_self)
	Remotes.unreliableEvent("StyleUpdate").OnClientEvent:Connect(function(meter: any, index: any, score: any)
		if type(meter) == "number" and type(index) == "number" and StyleConfig.Ranks[index] then
			targetMeter = meter
			if index > rankIndex then
				letterPunch = 1.5
			end
			rankIndex = index
			local label = scoreText
			if label and type(score) == "number" then
				label.Text = `SCORE {score}`
			end
		end
	end)
	Remotes.event("StyleEvent").OnClientEvent:Connect(function(label: any, points: any)
		if type(label) == "string" and type(points) == "number" then
			addFeed(label, points)
		end
	end)
end

function StyleController.Start(_self)
	build()
	RunService.RenderStepped:Connect(render)
end

return StyleController
