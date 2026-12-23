--!strict
--[[
	MetricsService
	Tells the analytics of Roblox what its charts cannot know on their own: how far new
	players get, where sparks come from and where they go, and how each mode is played. The
	owner of the game sees it in the Creator Hub (docs/LAUNCH.md says where).

	Roblox only takes the events of a published game: in Studio nothing is sent. The names
	of here are the ones of the charts, and to change one is to start another chart.
]]

local AnalyticsService = game:GetService("AnalyticsService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Levels = require(Shared.Progress.Levels)
local Log = require(Shared.Util.Log)

local PartyService = require(script.Parent.PartyService)
local PlayerService = require(script.Parent.PlayerService)
local ProgressService = require(script.Parent.ProgressService)
local SpawnService = require(script.Parent.SpawnService)

type Session = PlayerService.Session

local KEYS = Enum.AnalyticsCustomFieldKeys
local FIELDS: { string } = { KEYS.CustomField01.Name, KEYS.CustomField02.Name, KEYS.CustomField03.Name }
local TYPES = Enum.AnalyticsEconomyTransactionType
local CURRENCY = "Sparks"

-- The first steps of a player, in order. Roblox takes for granted that whoever gets to one
-- has done the ones before it, and each one only counts once.
local ARRIVED, PLAYED, PLAYED_AGAIN = 1, 2, 4
local STEPS = { "Arrived", "Played", "First life over", "Played again", "Third life over", "Tenth life over" }
local STEP_AFTER_LIVES: { [number]: number } = { [1] = 3, [3] = 5, [10] = 6 }

-- What moves sparks: which kind of thing it is for the charts of Roblox, and its name.
local FLOWS: { [string]: { Type: string, Name: string } } = {
	Life = { Type = TYPES.Gameplay.Name, Name = "Life" },
	Cup = { Type = TYPES.Gameplay.Name, Name = "Cup" },
	ClaimPass = { Type = TYPES.Gameplay.Name, Name = "Pass" },
	ClaimGift = { Type = TYPES.TimedReward.Name, Name = "Gift" },
	Season = { Type = TYPES.TimedReward.Name, Name = "Season" }, -- what was unclaimed when it ended
	Redeem = { Type = "Code", Name = "Code" },
	OpenChest = { Type = TYPES.Shop.Name, Name = "Chest" }, -- each one is told apart
	Pull = { Type = TYPES.Shop.Name, Name = "Gachapon" },
	BuyOffer = { Type = TYPES.Shop.Name, Name = "Offer" },
	BuyItem = { Type = TYPES.Shop.Name, Name = "Cosmetic" },
	BuyPass = { Type = TYPES.Shop.Name, Name = "Pass" },
}

local log = Log.new("MetricsService")
local hasFailed = false
local purses: { [Session]: number } = {} -- the sparks that they had the last time

local MetricsService = {
	Priority = 95,
}

local function send(event: () -> ())
	if RunService:IsStudio() then
		return
	end
	local ok, problem = pcall(event :: any)
	if not ok and not hasFailed then
		hasFailed = true -- once is enough to know about it
		log:warn("an event was not sent:", problem)
	end
end

local function reach(session: Session, step: number)
	send(function()
		AnalyticsService:LogOnboardingFunnelStepEvent(session.Player, step, STEPS[step])
	end)
end

local function count(session: Session, name: string, value: number, fields: { string })
	local named: { [string]: string } = {}
	for index, text in fields do
		named[FIELDS[index]] = text
	end
	send(function()
		AnalyticsService:LogCustomEvent(session.Player, name, value, named)
	end)
end

-- Tells what has happened to the sparks of a player since the last time.
local function follow(session: Session, source: string, item: string?)
	local profile, before = ProgressService:Of(session), purses[session]
	if profile == nil then
		return
	end
	local sparks = profile:View().Sparks
	purses[session] = sparks
	local flow = FLOWS[source]
	if before == nil or before == sparks or flow == nil then
		return
	end
	send(function()
		AnalyticsService:LogEconomyEvent(
			session.Player,
			if sparks > before then Enum.AnalyticsEconomyFlowType.Source else Enum.AnalyticsEconomyFlowType.Sink,
			CURRENCY,
			math.abs(sparks - before),
			sparks,
			flow.Type,
			item or flow.Name
		)
	end)
end

local function livesOf(session: Session): number
	local profile = ProgressService:Of(session)
	return if profile then profile:View().Lives else math.huge
end

local function onLife(session: Session, life: Levels.Life)
	follow(session, "Life")
	if life.Seconds <= 0 then
		return -- a round that ended while they were out of it
	end
	local absorbed = life.Players + life.Wild
	local fields = {
		`Mode - {Config.Modes[life.Mode].Id}`,
		if session.Contender.Party > 0 then "In a group" else "Alone",
		if absorbed == 0 then "Absorbed nobody" elseif absorbed <= 3 then "Absorbed 1 to 3" else "Absorbed 4 or more",
	}
	count(session, "LifeSeconds", math.round(life.Seconds), fields)
	count(session, "LifeMass", math.round(life.BestMass), fields)
	local step = STEP_AFTER_LIVES[livesOf(session)]
	if step then
		reach(session, step)
	end
end

function MetricsService.Init(_self: any)
	ProgressService.Settled:Connect(function(session: Session)
		local isFirst = purses[session] == nil
		follow(session, "Season")
		if isFirst and livesOf(session) == 0 then
			reach(session, ARRIVED)
		end
	end)
	ProgressService.LifeAdded:Connect(onLife)
	ProgressService.Traded:Connect(function(session: Session, source: string, item: unknown)
		follow(session, source, if source == "OpenChest" then tostring(item) else nil)
		if source == "Cup" and type(item) == "number" then
			count(session, "CupPlace", item, {})
		end
	end)
	SpawnService.Spawned:Connect(function(session: Session)
		local lives = livesOf(session)
		if lives <= 1 then
			reach(session, if lives == 0 then PLAYED else PLAYED_AGAIN)
		end
	end)
	PartyService.Joined:Connect(function(session: Session, members: number)
		count(session, "GroupJoined", members, {})
	end)
	PlayerService.SessionClosing:Connect(function(session: Session)
		-- After the life that is ending, which counts too.
		task.defer(function()
			purses[session] = nil
		end)
	end)
end

return MetricsService
