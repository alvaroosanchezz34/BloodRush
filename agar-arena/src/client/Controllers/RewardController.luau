--!strict
--[[
	RewardController
	What the server answers to what the player asks for in the menu: what they have received,
	one thing after another and never while they are playing, or why it was not possible.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Goods = require(Shared.Config.Goods)
local Items = require(Shared.Progress.Items)
local Signal = require(Shared.Util.Signal)

local RewardView = require(script.Parent.Parent.View.RewardView)
local Toast = require(script.Parent.Parent.View.Toast)
local Ui = require(script.Parent.Parent.View.Ui)
local say = require(script.Parent.Parent.View.say)
local ProfileController = require(script.Parent.ProfileController)
local ScreenController = require(script.Parent.ScreenController)
local WorldController = require(script.Parent.WorldController)

type Reward = ProfileController.Reward

local view: RewardView.RewardView
local toast: Toast.Toast
local queue: { Reward } = {}
local current: Reward? = nil

local RewardController = {
	Priority = 53,
	Showing = false, -- something is over the menu
	Seconds = 0, -- that it has been there
	_isHeld = true, -- until there is a screen to put this over
	Opened = Signal.new(), -- a chest or a capsule
	Revealed = Signal.new(), -- (rarity) a prize has appeared
}

-- Items one by one, and everything else together: 40 sparks and 80 sparks are 120.
local function prizesOf(won: { ProfileController.Won }): { RewardView.Prize }
	local prizes: { RewardView.Prize } = {}
	local together: { [string]: Goods.Good } = {}
	for _, each in won do
		if each.Item then
			table.insert(prizes, { Good = Goods.item(each.Item), Refund = each.Refund or 0 })
		elseif together[each.Kind] then
			together[each.Kind].Count += each.Count
		else
			local good: Goods.Good = { Kind = each.Kind, Count = each.Count }
			together[each.Kind] = good
			table.insert(prizes, { Good = good, Refund = 0 })
		end
	end
	return prizes
end

-- The item that could be worn right now, when it is the only prize.
local function wearable(reward: Reward): Items.Item?
	local first = reward.Won[1]
	local id = if first and #reward.Won == 1 and first.Refund == nil then first.Item else nil
	return if id then Items.find(id) else nil
end

local function opens(reward: Reward): string?
	if reward.Source == "OpenChest" then
		return ProfileController.Asked[1]
	end
	return if reward.Source == "Pull" then "Gacha" else nil
end

local function showNext()
	if current or RewardController._isHeld or WorldController.Playing or not WorldController.Joined then
		return
	end
	local reward = table.remove(queue, 1)
	if reward == nil then
		RewardController.Showing = false
		view.Hide()
		return
	end
	current = reward
	RewardController.Showing, RewardController.Seconds = true, 0
	local me = WorldController.Me
	local closed = opens(reward)
	view.Show({
		Title = say("Reward" .. reward.Source, { place = reward.Place }),
		Text = if #reward.Won == 0 then say("PassOpened") else "",
		Opens = closed,
		Closed = if closed then string.upper(say(closed)) else nil,
		Prizes = prizesOf(reward.Won),
		Paint = if me then me.Outfit.Paint else 1,
		CanWear = wearable(reward) ~= nil,
	})
end

local function close()
	current = nil
	showNext()
end

-- Shows everything at once or, when there is nothing else to see, goes on to the next one.
function RewardController.Continue(_self: any)
	if current and not view.Finish() then
		close()
	end
end

-- Begins to show what is received, which until now has been waiting.
function RewardController.Release(self: any)
	if self._isHeld then
		self._isHeld = false
		showNext()
	end
end

-- What the player can use while something is over the menu.
function RewardController.Root(self: any): GuiObject?
	return if self.Showing then view.Frame else nil
end

-- Says something over the menu: that something cannot be done or, with another colour,
-- something else.
function RewardController.Say(_self: any, message: string, color: Color3?)
	toast.Say(message, color)
end

function RewardController.Init(self: any)
	view = RewardView.new(ScreenController.Canvas, {
		Opened = function()
			RewardController.Opened:Fire()
		end,
		Revealed = function(rarity: number)
			RewardController.Revealed:Fire(rarity)
		end,
	})
	toast = Toast.new(ScreenController.Canvas)
	Ui.onPress(view.Continue, close)
	Ui.onPress(view.Frame, function()
		self:Continue()
	end)
	Ui.onPress(view.Wear, function()
		local item = if current then wearable(current) else nil
		if item then
			ProfileController:Choose(item.Kind, item.Id)
			ProfileController:LookAt({ item.Id })
		end
		close()
	end)
	ProfileController.Rewarded:Connect(function(reward: Reward)
		table.insert(queue, reward)
		showNext()
	end)
	ProfileController.Refused:Connect(function(source: string, reason: string)
		-- A code that is not valid is not the same as something that is not for sale.
		local isAboutCode = source == "Redeem" and (reason == "Unknown" or reason == "Owned")
		RewardController:Say(say((if isAboutCode then "Code" else "Refused") .. reason))
	end)
	WorldController.StateChanged:Connect(function()
		if WorldController.Playing and current then
			-- The round has started. It has already been given: there is nothing else to see.
			current = nil
			RewardController.Showing = false
			view.Hide()
		end
		showNext()
	end)
	ScreenController.Resized:Connect(function()
		view.Fit(ScreenController.Size)
	end)
	view.Fit(ScreenController.Size)
end

function RewardController.Update(self: any, dt: number)
	self.Seconds += dt
	view.Update(dt)
	toast.Update(dt)
end

return RewardController
