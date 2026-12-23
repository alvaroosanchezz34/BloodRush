--!strict
--[[
	ConfigValidator
	Finds invalid or contradictory configuration values. The server runs it at boot and
	refuses to start on errors, so a typo in a tuning value is reported by name instead of
	showing up as strange behaviour in a match.
]]

local InputCodec = require(script.Parent.Net.InputCodec)
local SnapshotCodec = require(script.Parent.Net.SnapshotCodec)

local checkCosmetics = require(script.checkCosmetics)
local checkCup = require(script.checkCup)
local checkEconomy = require(script.checkEconomy)
local checkModes = require(script.checkModes)
local checkNumber = require(script.checkNumber)

local MAX_PART_SIZE = 2048 -- Roblox limit per axis, in studs

type Rule = { Path: string, Min: number, Max: number, Integer: boolean? }
type Check = checkNumber.Check

local RULES: { Rule } = {
	{ Path = "Game.MaxPlayers", Min = 1, Max = 200, Integer = true },

	{ Path = "Arena.Radius", Min = 100, Max = 1000 },
	{ Path = "Arena.FloorY", Min = -500, Max = 5000 },
	{ Path = "Arena.Grid.Spacing", Min = 5, Max = 200 },
	{ Path = "Arena.Grid.MajorEvery", Min = 1, Max = 100, Integer = true },
	{ Path = "Arena.Grid.LineWidth", Min = 0.05, Max = 5 },
	{ Path = "Arena.Grid.MajorLineWidth", Min = 0.05, Max = 5 },
	{ Path = "Arena.Border.Width", Min = 1, Max = 50 },
	{ Path = "Arena.Border.Segments", Min = 24, Max = 360, Integer = true },
	{ Path = "Arena.Bands", Min = 0, Max = 20, Integer = true },

	{ Path = "Cell.StartMass", Min = 1, Max = 1e6 },
	{ Path = "Cell.MaxMass", Min = 1, Max = 1e6 },
	{ Path = "Cell.RadiusScale", Min = 0.01, Max = 10 },
	{ Path = "Cell.BaseSpeed", Min = 1, Max = 500 },
	{ Path = "Cell.SpeedExponent", Min = 0, Max = 1 },
	{ Path = "Cell.MinSpeed", Min = 0.1, Max = 500 },
	{ Path = "Cell.Response", Min = 0.5, Max = 100 },
	{ Path = "Cell.Deadzone", Min = 0, Max = 10 },
	{ Path = "Cell.FullSpeed", Min = 0.01, Max = 20 },
	{ Path = "Cell.DecayRate", Min = 0, Max = 0.1 },
	{ Path = "Cell.Spawn.ClearDistance", Min = 0, Max = 1000 },
	{ Path = "Cell.Spawn.BorderMargin", Min = 0, Max = 1000 },
	{ Path = "Cell.Spawn.Attempts", Min = 1, Max = 200, Integer = true },
	{ Path = "Cell.Spawn.ShieldSeconds", Min = 0, Max = 30 },
	{ Path = "Cell.Absorb.MassRatio", Min = 1.01, Max = 10 },
	{ Path = "Cell.Absorb.Cover", Min = 0, Max = 0.9 },
	{ Path = "Cell.Split.MinMass", Min = 2, Max = 1e6 },
	{ Path = "Cell.Split.LaunchDistance", Min = 0, Max = 500 },
	{ Path = "Cell.Split.LaunchPerRadius", Min = 0, Max = 20 },
	{ Path = "Cell.Split.LaunchDrag", Min = 0.5, Max = 30 },
	{ Path = "Cell.Merge.Seconds", Min = 0, Max = 300 },
	{ Path = "Cell.Merge.SecondsPerRadius", Min = 0, Max = 10 },
	{ Path = "Cell.Merge.Push", Min = 0, Max = 1 },
	{ Path = "Cell.Merge.PushSpeed", Min = 1, Max = 1000 },
	{ Path = "Cell.Merge.Attraction", Min = 0, Max = 200 },
	{ Path = "Cell.Throw.MinMass", Min = 1, Max = 1e6 },
	{ Path = "Cell.Throw.Cost", Min = 0, Max = 1e6 },
	{ Path = "Cell.Throw.Distance", Min = 1, Max = 500 },
	{ Path = "Cell.Throw.FlightTicks", Min = 1, Max = 120, Integer = true },
	{ Path = "Cell.Throw.CooldownTicks", Min = 1, Max = 250, Integer = true },

	{ Path = "Food.Count", Min = 0, Max = 5000, Integer = true },
	{ Path = "Food.Thrown.Max", Min = 10, Max = 2000, Integer = true },
	{ Path = "Food.Thrown.Mass", Min = 0.1, Max = 1000 },
	{ Path = "Food.Thrown.Radius", Min = 0.1, Max = 20 },
	{ Path = "Food.MinGap", Min = 0, Max = 20 },
	{ Path = "Food.BorderMargin", Min = 0, Max = 100 },
	{ Path = "Food.Attempts", Min = 1, Max = 100, Integer = true },

	{ Path = "Hazards.Crystals.Count", Min = 0, Max = 100, Integer = true },
	{ Path = "Hazards.Crystals.Radius", Min = 1, Max = 100 },
	{ Path = "Hazards.Crystals.RegrowSeconds", Min = 0, Max = 600 },
	{ Path = "Hazards.Crystals.Shards", Min = 0, Max = 20, Integer = true },
	{ Path = "Hazards.Crystals.ShardShare", Min = 0, Max = 0.9 },
	{ Path = "Hazards.Crystals.ShardDistance", Min = 0, Max = 500 },
	{ Path = "Hazards.Crystals.SpillShare", Min = 0, Max = 0.9 },
	{ Path = "Hazards.Crystals.MaxSpill", Min = 1, Max = 100, Integer = true },
	{ Path = "Hazards.Crystals.PushDistance", Min = 0, Max = 500 },
	{ Path = "Hazards.Crystals.PushTicks", Min = 1, Max = 300, Integer = true },
	{ Path = "Hazards.Crystals.Gap", Min = 0, Max = 1000 },
	{ Path = "Hazards.Crystals.BorderMargin", Min = 0, Max = 90 },
	{ Path = "Hazards.Whirlpools.Radius", Min = 1, Max = 500 },
	{ Path = "Hazards.Whirlpools.Pull", Min = 0, Max = 500 },
	{ Path = "Hazards.Whirlpools.Swirl", Min = 0, Max = 500 },
	{ Path = "Hazards.Whirlpools.Drain", Min = 0, Max = 1 },
	{ Path = "Hazards.Whirlpools.SpoutGap", Min = 0, Max = 500 },
	{ Path = "Hazards.Whirlpools.SpoutsPerSecond", Min = 0.1, Max = 30 },

	{ Path = "Contest.Ranking.Seconds", Min = 0.1, Max = 10 },
	{ Path = "Contest.Ranking.Places", Min = 1, Max = 30, Integer = true },
	{ Path = "Contest.King.MinMass", Min = 1, Max = 1e6 },
	{ Path = "Contest.King.Margin", Min = 1, Max = 10 },
	{ Path = "Contest.Levels.First", Min = 1, Max = 1e6 },
	{ Path = "Contest.Levels.Step", Min = 0, Max = 1e6 },
	{ Path = "Contest.Levels.Max", Min = 1, Max = 1000, Integer = true },
	{ Path = "Contest.SamePlayer.Times", Min = 1, Max = 1000, Integer = true },
	{ Path = "Contest.SamePlayer.Seconds", Min = 1, Max = 86400 },

	{ Path = "Bots.Wears.Skin", Min = 0, Max = 1 },
	{ Path = "Bots.Wears.Hat", Min = 0, Max = 1 },
	{ Path = "Bots.Wears.Trail", Min = 0, Max = 1 },
	{ Path = "Bots.BestRarity", Min = 1, Max = 10, Integer = true },
	{ Path = "Bots.ThinkTicks", Min = 1, Max = 60, Integer = true },
	{ Path = "Bots.Sight", Min = 0.1, Max = 2 },
	{ Path = "Bots.CarelessSeconds", Min = 1, Max = 1e5 },

	{ Path = "Net.TickRate", Min = 10, Max = 60, Integer = true },
	{ Path = "Net.MaxTicksPerFrame", Min = 1, Max = 60, Integer = true },
	{ Path = "Net.SnapshotInterval", Min = 1, Max = 10, Integer = true },
	{ Path = "Net.MaxPacketBytes", Min = 100, Max = 1000, Integer = true },
	{ Path = "Net.SightMargin", Min = 0, Max = 1000 },
	{ Path = "Net.InputRedundancy", Min = 1, Max = InputCodec.MAX_INPUTS, Integer = true },
	{ Path = "Net.MaxInputLead", Min = 5, Max = 120, Integer = true },
	{ Path = "Net.TargetInputLead", Min = 1, Max = 10 },
	{ Path = "Net.LeadTolerance", Min = 0, Max = 5 },
	{ Path = "Net.LeadGain", Min = 0.001, Max = 0.2 },
	{ Path = "Net.MaxClockAdjust", Min = 0.01, Max = 0.5 },
	{ Path = "Net.ResyncTicks", Min = 2, Max = 60 },
	{ Path = "Net.CorrectionTolerance", Min = 0.001, Max = 5 },
	{ Path = "Net.CorrectionRate", Min = 1, Max = 100 },
	{ Path = "Net.SnapDistance", Min = 1, Max = 1000 },
	{ Path = "Net.InterpolationDelay", Min = 1, Max = 30 },
	{ Path = "Net.MaxExtrapolation", Min = 0, Max = 30 },

	{ Path = "Camera.FieldOfView", Min = 10, Max = 120 },
	{ Path = "Camera.BaseViewHeight", Min = 20, Max = 1000 },
	{ Path = "Camera.ZoomExponent", Min = 0, Max = 1 },
	{ Path = "Camera.MaxViewHeight", Min = 20, Max = 2000 },
	{ Path = "Camera.ReferenceAspect", Min = 1, Max = 4 },
	{ Path = "Camera.FollowRate", Min = 1, Max = 100 },
	{ Path = "Camera.ZoomRate", Min = 0.1, Max = 100 },
	{ Path = "Camera.SpawnZoomOut", Min = 1, Max = 10 },
	{ Path = "Camera.Menu.ViewHeight", Min = 20, Max = 2000 },
	{ Path = "Camera.Menu.Distance", Min = 1, Max = 5 },
	{ Path = "Camera.Menu.FollowRate", Min = 0.1, Max = 100 },
	{ Path = "Camera.Menu.OrbitRadius", Min = 0, Max = 1000 },
	{ Path = "Camera.Menu.OrbitSeconds", Min = 1, Max = 3600 },

	{ Path = "Input.Joystick.ScreenFraction", Min = 0.02, Max = 0.5 },
	{ Path = "Input.Joystick.MinRadius", Min = 10, Max = 500 },
	{ Path = "Input.Joystick.MaxRadius", Min = 10, Max = 500 },
	{ Path = "Input.Joystick.Deadzone", Min = 0, Max = 0.9 },
	{ Path = "Input.Stick.Deadzone", Min = 0, Max = 0.9 },
	{ Path = "Input.Stick.Full", Min = 0.1, Max = 1 },
	{ Path = "Input.Stick.Choose", Min = 0.05, Max = 1 },
	{ Path = "Input.Repeat.FirstSeconds", Min = 0.1, Max = 2 },
	{ Path = "Input.Repeat.Seconds", Min = 0.03, Max = 1 },
	{ Path = "Input.ScrollSpeed", Min = 50, Max = 5000 },

	{ Path = "Guide.ProfileSeconds", Min = 0, Max = 10 },
	{ Path = "Guide.NewLives", Min = 0, Max = 100, Integer = true },
	{ Path = "Guide.Mercy", Min = 1, Max = 50 }, -- below 1 it would be worse to be new
	{ Path = "Guide.HintLives", Min = 0, Max = 1e6, Integer = true },
	{ Path = "Guide.HintSeconds", Min = 1, Max = 60 },
	{ Path = "Guide.TaskSeconds", Min = 1, Max = 120 },
	{ Path = "Guide.TipSeconds", Min = 1, Max = 60 },
	{ Path = "Guide.DoneSeconds", Min = 0.1, Max = 10 },
	{ Path = "Guide.RestSeconds", Min = 0, Max = 60 },
	{ Path = "Guide.Grow", Min = 1, Max = 1000 },
	{ Path = "Guide.SplitMass", Min = 1, Max = 1e4 },
	{ Path = "Guide.ThrowMass", Min = 1, Max = 1e4 },
	{ Path = "Guide.Near", Min = 1, Max = 1000 },

	{ Path = "Quality.NamePixels", Min = 0, Max = 1000 },
	{ Path = "Quality.Automatic.Start", Min = 1, Max = 3, Integer = true },
	{ Path = "Quality.Automatic.SlowFps", Min = 5, Max = 240 },
	{ Path = "Quality.Automatic.SlowSeconds", Min = 0.1, Max = 60 },
	{ Path = "Quality.Automatic.FastFps", Min = 5, Max = 240 },
	{ Path = "Quality.Automatic.FastSeconds", Min = 0.1, Max = 600 },

	{ Path = "Party.MaxMembers", Min = 2, Max = 6, Integer = true }, -- six fit in its window
	{ Path = "Party.InviteSeconds", Min = 5, Max = 300 },
	{ Path = "Party.QuietSeconds", Min = 0, Max = 3600 },

	{ Path = "Cup.Lives", Min = 1, Max = 50, Integer = true },
	{ Path = "Cup.Full", Min = 1, Max = 1e6 },
	{ Path = "Cup.Places", Min = 1, Max = 100, Integer = true }, -- what Roblox gives at once
	{ Path = "Cup.MinPoints", Min = 1, Max = 1e6, Integer = true },
	{ Path = "Cup.Lists", Min = 3, Max = 20, Integer = true },
	{ Path = "Cup.RefreshSeconds", Min = 30, Max = 3600 },
	{ Path = "Cup.SubmitSeconds", Min = 10, Max = 300 },
	{ Path = "Cup.SettleSeconds", Min = 120, Max = 86400 },

	{ Path = "Progress.AutosaveSeconds", Min = 30, Max = 3600 },
	{ Path = "Progress.SoonSeconds", Min = 6, Max = 120 },
	{ Path = "Progress.Attempts", Min = 1, Max = 10, Integer = true },
	{ Path = "Progress.RetrySeconds", Min = 0.1, Max = 30 },
	{ Path = "Progress.Records.Places", Min = 1, Max = 100, Integer = true },
	{ Path = "Progress.Records.RefreshSeconds", Min = 30, Max = 3600 },
	{ Path = "Progress.Records.MinMass", Min = 1, Max = 1e6 },
}

local ConfigValidator = {}

local function lookup(config: any, path: string): any
	local value = config
	for _, key in string.split(path, ".") do
		value = if type(value) == "table" then value[key] else nil
	end
	return value
end

local function checkCell(config: any, check: Check)
	local arena, cell, net = config.Arena, config.Cell, config.Net
	local startRadius = cell.RadiusScale * math.sqrt(cell.StartMass)
	local maxRadius = cell.RadiusScale * math.sqrt(cell.MaxMass)

	check(cell.StartMass <= cell.MaxMass, "Cell.StartMass must not exceed Cell.MaxMass")
	check(cell.MinSpeed <= cell.BaseSpeed, "Cell.MinSpeed must not exceed Cell.BaseSpeed")
	check(cell.Deadzone < cell.FullSpeed, "Cell.Deadzone must be below Cell.FullSpeed")
	check(maxRadius <= arena.Radius / 2, "Cell.MaxMass gives a cell wider than half the arena")
	check(maxRadius <= SnapshotCodec.MAX_RADIUS, "Cell.MaxMass gives a radius that does not fit in a snapshot")
	check(
		startRadius + cell.Spawn.BorderMargin < arena.Radius,
		"Cell.Spawn.BorderMargin leaves no room for spawning in the arena"
	)
	check(
		cell.Spawn.ShieldSeconds * net.TickRate <= 255,
		"Cell.Spawn.ShieldSeconds does not fit in a snapshot (255 ticks)"
	)
	check(cell.Split.MinMass >= 2 * cell.StartMass, "Cell.Split.MinMass gives halves smaller than Cell.StartMass")
	check(cell.Throw.MinMass - cell.Throw.Cost >= cell.StartMass, "Cell.Throw leaves cells smaller than Cell.StartMass")
	check(cell.Throw.Cost >= config.Food.Thrown.Mass, "Cell.Throw.Cost must not be less than Food.Thrown.Mass")
end

local function checkArena(config: any, check: Check)
	local arena, hazards = config.Arena, config.Hazards
	check(2 * (arena.Radius + arena.Border.Width) <= MAX_PART_SIZE, "Arena.Radius is too large for a single floor part")
	check(arena.Border.Segments % 2 == 0, "Arena.Border.Segments must be even")
	check(#hazards.Whirlpools.Orbits <= 8, "Hazards.Whirlpools.Orbits has too many whirlpools (8 at most)")
	for index, orbit in hazards.Whirlpools.Orbits do
		check(
			orbit.Distance + math.abs(orbit.Sway) <= arena.Radius,
			`Hazards.Whirlpools.Orbits[{index}] takes a whirlpool out of the arena`
		)
		check(orbit.Seconds ~= 0 and orbit.SwaySeconds ~= 0, `Hazards.Whirlpools.Orbits[{index}] cannot last 0 seconds`)
	end
end

local function checkFood(config: any, check: Check)
	local food, looks = config.Food, config.Theme.Food
	local total = 0
	for kind, data in food.Kinds do
		check(data.Mass > 0, `Food.Kinds[{kind}].Mass must be above 0`)
		check(data.Radius >= 0.1, `Food.Kinds[{kind}].Radius must be at least 0.1`)
		check(2 * data.Radius <= food.MinGap, `Food.MinGap lets two pellets of kind {kind} overlap`)
		check(looks[kind] ~= nil and #looks[kind] > 0, `Theme.Food[{kind}] needs at least one colour`)
		total += data.Share
	end
	check(math.abs(total - 1) < 1e-6, `the shares of Food.Kinds add up to {total} instead of 1`)
end

local function checkNet(config: any, check: Check)
	local net = config.Net
	check(net.InterpolationDelay >= net.SnapshotInterval, "Net.InterpolationDelay must cover Net.SnapshotInterval")
	check(net.TargetInputLead < net.MaxInputLead, "Net.TargetInputLead must be below Net.MaxInputLead")
	check(net.TargetInputLead < net.ResyncTicks, "Net.TargetInputLead must be below Net.ResyncTicks")
	for name, limit in net.RateLimits do
		check(limit.Rate > 0 and limit.Burst >= 1, `Net.RateLimits.{name} must allow at least one request`)
	end
	check(net.RateLimits.PlayerInput.Rate > net.TickRate, "Net.RateLimits.PlayerInput.Rate must exceed Net.TickRate")
end

local function checkView(config: any, check: Check)
	local arena, camera, joystick = config.Arena, config.Camera, config.Input.Joystick
	check(camera.BaseViewHeight <= camera.MaxViewHeight, "Camera.BaseViewHeight must not exceed Camera.MaxViewHeight")
	local widestView =
		math.max(camera.MaxViewHeight, camera.Menu.ViewHeight, camera.BaseViewHeight * camera.SpawnZoomOut)
	check(
		arena.Radius + widestView * camera.ReferenceAspect / 2 <= 0.95 * MAX_PART_SIZE,
		"The widest camera view would show the end of the backdrop (see ArenaBlueprint)"
	)
	check(
		camera.BaseViewHeight * (camera.SpawnZoomOut - 1) * camera.ReferenceAspect / 2 <= config.Net.SightMargin,
		"Camera.SpawnZoomOut shows more than what the server sends (Net.SightMargin)"
	)
	check(joystick.MinRadius <= joystick.MaxRadius, "Input.Joystick.MinRadius must not exceed MaxRadius")
	check(config.Input.Stick.Deadzone < config.Input.Stick.Full, "Input.Stick.Deadzone must be below Full")
	-- Every key has a single use, except the one that says no, which also goes back.
	local uses: { [EnumItem]: string } = {}
	for _, name in { "Split", "Throw", "Accept", "Decline", "PreviousTab", "NextTab" } do
		for _, key in config.Input[name] do
			check(uses[key] == nil, `Input.{name} has {key.Name}, which is already in Input.{uses[key]}`)
			uses[key] = name
		end
	end
	local guide = config.Guide
	check(guide.SplitMass >= config.Cell.Split.MinMass, "Guide.SplitMass explains how to divide too soon")
	check(guide.ThrowMass >= config.Cell.Throw.MinMass, "Guide.ThrowMass explains how to throw mass too soon")

	local quality = config.Quality
	check(#quality.Levels == 3, "Quality.Levels must have 3 levels")
	for index, level in quality.Levels do
		check(level.Discs >= 1 and level.Discs <= 3, `Quality.Levels[{index}].Discs must be from 1 to 3`)
	end
	check(quality.Automatic.SlowFps < quality.Automatic.FastFps, "Quality.Automatic.SlowFps must be below FastFps")
end

local function checkContest(config: any, check: Check)
	local bots = config.Bots
	for name, worth in config.Contest.Experience do
		check(worth >= 0, `Contest.Experience.{name} must not be negative`)
	end
	check(#bots.Names > 0, "Bots.Names must not be empty")
	for _, name in { "RespawnSeconds", "Courage", "Caution", "Ambition" } do
		check(bots[name].Min >= 0 and bots[name].Min <= bots[name].Max, `Bots.{name}.Min must be from 0 to Max`)
	end
	check(bots.Ambition.Min > 0, "Bots.Ambition.Min must be greater than 0")
end

local function checkSettings(config: any, check: Check)
	for _, setting in config.Settings do
		check(
			setting.Min <= setting.Default and setting.Default <= setting.Max,
			`Settings.{setting.Name}.Default must be from Min to Max`
		)
		check(
			setting.Step >= 1 and (setting.Max - setting.Min) % setting.Step == 0,
			`Settings.{setting.Name}.Step must go exactly from Min to Max`
		)
	end
	for _, group in { config.Sounds.Effects, config.Sounds.Loops } do
		for name, sound in group do
			check(sound.Volume >= 0 and sound.Volume <= 1, `the volume of the sound {name} must be from 0 to 1`)
			check(sound.Speed > 0 and sound.Speed <= 4, `the speed of the sound {name} must be from 0 to 4`)
		end
	end
end

-- The texts whose name depends on something else of the configuration.
local function neededTexts(config: any): { [string]: boolean }
	local needed: { [string]: boolean } = {}
	for key in config.Text.en do
		needed[key] = true
	end
	for _, mode in config.Modes do
		needed["Mode" .. mode.Id] = true
		needed["Mode" .. mode.Id .. "Text"] = true
		for team = 1, mode.Teams do
			needed["Team" .. team] = true
		end
	end
	for _, setting in config.Settings do
		needed["Setting" .. setting.Name] = true
	end
	for _, rarity in config.Rarities do
		needed["Rarity" .. rarity.Id] = true
	end
	for _, list in { config.Skins, config.Paints, config.Hats, config.Trails, config.Bursts } do
		for _, item in list do
			needed["Item" .. item.Id] = true
			needed["Unlock" .. item.Unlock.Kind] = true
		end
	end
	for _, list in { config.Shop.Chests, config.Shop.Packs } do
		for _, product in list do
			needed[product.Id] = true
		end
	end
	for _, collection in config.Shop.Gacha.Collections do
		needed["Collection" .. collection] = true
	end
	for _, season in config.Pass.Seasons do
		needed["Season" .. season.Id] = true
	end
	for _, group in config.Missions do
		for _, kind in group.Kinds do
			needed["Mission" .. kind.Stat] = true
		end
	end
	return needed
end

local function checkText(config: any, check: Check)
	local needed = neededTexts(config)
	for language, strings in config.Text do
		for key in needed do
			check(type(strings[key]) == "string", `Text.{language}.{key} is missing`)
		end
	end
end

-- Returns one readable message per problem; an empty list means the configuration is valid.
function ConfigValidator.validate(config: any): { string }
	local errors: { string } = {}
	local function check(condition: boolean, message: string)
		if not condition then
			table.insert(errors, message)
		end
	end

	for _, rule in RULES do
		checkNumber(check, rule.Path, lookup(config, rule.Path), rule.Min, rule.Max, rule.Integer)
	end
	if #errors == 0 then
		-- Relations between values that already passed their own range check.
		checkCell(config, check)
		checkArena(config, check)
		checkFood(config, check)
		checkNet(config, check)
		checkView(config, check)
		checkContest(config, check)
		checkModes(config, check)
		checkCosmetics(config, check)
		checkEconomy(config, check)
		checkCup(config, check)
	end
	checkSettings(config, check)
	checkText(config, check)
	return errors
end

return ConfigValidator
