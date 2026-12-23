--!strict
--[[
	SoundController
	Everything that is heard (Config.Sounds). Each effect has a few Sound instances that
	take turns, so two of them can overlap, and none is repeated faster than its Gap. What
	happens far from the centre of the screen sounds softer.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Whirlpools = require(Shared.Simulation.Whirlpools)

local Ui = require(script.Parent.Parent.View.Ui)
local CameraController = require(script.Parent.CameraController)
local EventController = require(script.Parent.EventController)
local FoodController = require(script.Parent.FoodController)
local MenuController = require(script.Parent.MenuController)
local PartyController = require(script.Parent.PartyController)
local ProfileController = require(script.Parent.ProfileController)
local RankingController = require(script.Parent.RankingController)
local RewardController = require(script.Parent.RewardController)
local RoundController = require(script.Parent.RoundController)
local WorldController = require(script.Parent.WorldController)

local WHIRLPOOL_RADIUS = Config.Hazards.Whirlpools.Radius
local VOICES = 3 -- of the same effect at the same time
local FADE_RATE = 2.5 -- 1 / seconds
local FULL_COMBO = 12 -- pellets in a row until their pitch stops rising
local COMBO_SECONDS = 0.7
local PRIZE_PITCHES = { 1, 1.12, 1.26, 1.5, 1.78 } -- by its rarity
local CLOSING_PITCH = 0.75
local INVITATION_LOUDNESS = 0.7

type SoundInfo = {
	Original: number,
	Id: string,
	Volume: number,
	Speed: number,
	Spread: number, -- only the effects have these two
	Gap: number,
}
type Effect = { Voices: { Sound }, Next: number, PlayedAt: number }

local EFFECTS: { [string]: SoundInfo } = Config.Sounds.Effects :: any
local LOOPS: { [string]: SoundInfo } = Config.Sounds.Loops :: any

local groups: { [string]: SoundGroup } = {} -- by the setting that controls their volume
local effects: { [string]: Effect } = {}
local loops: { [string]: Sound } = {}
local combo, comboAt = 0, 0
local heardLife = 0 -- the last life whose beginning has sounded

local SoundController = {
	Priority = 55,
}

-- The original sounds are already as they have to be; Speed corrects the ones of Roblox.
local function speedOf(info: SoundInfo): number
	return if info.Original ~= 0 then 1 else info.Speed
end

local function newSound(name: string, info: SoundInfo, group: SoundGroup): Sound
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = if info.Original ~= 0 then `rbxassetid://{info.Original}` else info.Id
	sound.Volume = info.Volume
	sound.PlaybackSpeed = speedOf(info)
	sound.SoundGroup = group
	sound.Parent = group
	return sound
end

local function newGroup(name: string): SoundGroup
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Parent = SoundService
	return group
end

-- Plays an effect. `loudness` goes from 0 to 1 and `pitch` multiplies its speed.
function SoundController.Play(_self: any, name: string, loudness: number?, pitch: number?)
	local info, effect = EFFECTS[name], effects[name]
	local now = os.clock()
	if now - effect.PlayedAt < info.Gap or (loudness or 1) < 0.05 then
		return
	end
	effect.PlayedAt = now
	local sound = effect.Voices[effect.Next]
	effect.Next = effect.Next % VOICES + 1
	sound.Volume = info.Volume * (loudness or 1)
	sound.PlaybackSpeed = speedOf(info) * (pitch or 1) * (1 + info.Spread * (2 * math.random() - 1))
	sound:Play()
end

-- How loud something at (x, z) is, from 0 to 1.
local function loudnessAt(x: number, z: number): number
	local dx, dz = x - CameraController.X, z - CameraController.Z
	local distance = math.sqrt(dx * dx + dz * dz)
	return math.clamp(1.25 - distance / math.max(CameraController.HalfWidth, 1), 0, 1)
end

local function onOwnBite()
	local now = os.clock()
	combo = if now - comboAt < COMBO_SECONDS then math.min(combo + 1, FULL_COMBO) else 0
	comboAt = now
	SoundController:Play("Eat", 1, 1 + 0.03 * combo)
end

local function onAbsorb(event: any)
	local prey, eater = event.Cell, event.Eater
	if prey == nil then
		return
	elseif prey.IsOwn and eater and eater.IsOwn then
		SoundController:Play("Join")
	elseif prey.IsOwn then
		SoundController:Play("Lost")
	elseif eater and eater.Owner ~= prey.Owner then
		local loudness = if eater.IsOwn then 1 else 0.45 * loudnessAt(prey.X, prey.Z)
		-- The bigger the prey, the deeper it sounds.
		SoundController:Play("Absorb", loudness, math.clamp(1.35 - prey.Radius / 60, 0.7, 1.3))
	end
end

function SoundController.Init(_self: any)
	groups.Effects, groups.Music = newGroup("Effects"), newGroup("Music")
	for name, info in EFFECTS do
		local voices = table.create(VOICES) :: { Sound }
		for index = 1, VOICES do
			voices[index] = newSound(name, info, groups.Effects)
		end
		effects[name] = { Voices = voices, Next = 1, PlayedAt = -math.huge }
	end
	for name, info in LOOPS do
		local sound = newSound(name, info, if name == "Music" then groups.Music else groups.Effects)
		sound.Looped = true
		sound.Volume = 0
		loops[name] = sound
		if sound.SoundId ~= "" then
			sound:Play()
		end
	end

	FoodController.PelletEaten:Connect(function(_pellet: number, _x: number, _z: number, cell: any)
		if cell and cell.IsOwn then
			onOwnBite()
		end
	end)
	FoodController.FlightStarted:Connect(function(flight: FoodController.Flight)
		local isMine = WorldController:IsMine(flight.CellId)
		SoundController:Play("Throw", if isMine then 1 else 0.3 * loudnessAt(flight.FromX, flight.FromZ))
	end)
	EventController.Absorb:Connect(onAbsorb)
	EventController.Break:Connect(function(event: any)
		SoundController:Play("Crystal", loudnessAt(EventController.Crystals:At(event.Crystal, event.Tick)))
	end)
	WorldController.CellAdded:Connect(function(cell: WorldController.Cell)
		if cell.IsOwn then
			SoundController:Play(if WorldController.Life ~= heardLife then "Spawn" else "Split")
			heardLife = WorldController.Life
		end
	end)
	RankingController.KingChanged:Connect(function(king: number)
		local me = WorldController.Me
		if me and king == me.Owner then
			SoundController:Play("Crown")
		end
	end)
	ProfileController.LevelUp:Connect(function()
		SoundController:Play("Level")
	end)
	RoundController.Started:Connect(function()
		if WorldController.Playing or WorldController.Waiting then
			SoundController:Play("Round")
		end
	end)
	RoundController.Closing:Connect(function()
		if WorldController.Playing then
			SoundController:Play("Round", 1, CLOSING_PITCH)
		end
	end)
	MenuController.Won:Connect(function()
		SoundController:Play("Victory")
	end)
	RewardController.Opened:Connect(function()
		SoundController:Play("Open")
	end)
	RewardController.Revealed:Connect(function(rarity: number)
		SoundController:Play("Prize", 1, PRIZE_PITCHES[rarity])
	end)
	PartyController.Invited:Connect(function()
		SoundController:Play("Prize", INVITATION_LOUDNESS)
	end)
	Ui.Clicked:Connect(function()
		SoundController:Play("Click")
	end)
end

function SoundController.Update(_self: any, dt: number)
	for name, group in groups do
		group.Volume = ProfileController:Setting(name) / 100
	end

	local closest = 0
	local ground = WorldController.Ground
	for index = 1, Whirlpools.count(ground) do
		local x, z = Whirlpools.place(ground, index, WorldController.DrawTick)
		local dx, dz = x - CameraController.X, z - CameraController.Z
		local distance = math.sqrt(dx * dx + dz * dz)
		closest = math.max(closest, 1 - distance / (WHIRLPOOL_RADIUS * 2))
	end
	local blend = 1 - math.exp(-FADE_RATE * dt)
	local whirlpool, music = loops.Whirlpool, loops.Music
	local wanted = if WorldController.Playing then LOOPS.Whirlpool.Volume * math.max(closest, 0) else 0
	whirlpool.Volume += (wanted - whirlpool.Volume) * blend
	music.Volume += (LOOPS.Music.Volume - music.Volume) * blend
end

return SoundController
