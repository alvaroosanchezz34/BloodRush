--!strict
--[[
	QualityController
	Chooses how much detail is drawn (Config.Quality): the level that the player has set or
	the best one that their device can keep up with.
]]

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local ProfileController = require(script.Parent.ProfileController)

local LEVELS = Config.Quality.Levels
local AUTOMATIC = Config.Quality.Automatic
local SMOOTHING = 1.5 -- 1 / seconds
local WARM_UP_SECONDS = 6 -- while the game loads, the frame rate says nothing
local LONGEST_FRAME = 0.25 -- a longer one is a pause, not a slow device

local QualityController = {
	Priority = 8,
	Level = AUTOMATIC.Start,
	Current = LEVELS[AUTOMATIC.Start],
	_automatic = AUTOMATIC.Start, -- the level chosen by the automatic setting
	_fps = 60, -- smoothed
	_slowTime = 0,
	_fastTime = 0,
	_fastSeconds = AUTOMATIC.FastSeconds, -- needed to go one level up
	_age = 0,
}

function QualityController._set(self: any, level: number)
	self.Level = level
	self.Current = LEVELS[level]
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		(bloom :: BloomEffect).Enabled = self.Current.Bloom
	end
end

function QualityController._measure(self: any, dt: number)
	self._age += dt
	if dt > LONGEST_FRAME or self._age < WARM_UP_SECONDS then
		return
	end
	self._fps += (1 / math.max(dt, 1e-3) - self._fps) * (1 - math.exp(-SMOOTHING * dt))
	self._slowTime = if self._fps < AUTOMATIC.SlowFps then self._slowTime + dt else 0
	self._fastTime = if self._fps > AUTOMATIC.FastFps then self._fastTime + dt else 0
	if self._slowTime > AUTOMATIC.SlowSeconds and self._automatic > 1 then
		self._automatic -= 1
		self._slowTime, self._fastTime = 0, 0
		self._fastSeconds *= 2
	elseif self._fastTime > self._fastSeconds and self._automatic < #LEVELS then
		self._automatic += 1
		self._slowTime, self._fastTime = 0, 0
	end
end

function QualityController.Update(self: any, dt: number)
	local chosen = ProfileController:Setting("Quality")
	if chosen == 0 then
		self:_measure(dt)
		chosen = self._automatic
	end
	if chosen ~= self.Level then
		self:_set(chosen)
	end
end

return QualityController
