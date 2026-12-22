--!strict
--[[
	ConfigValidator
	Finds invalid or contradictory configuration values. The server runs it at boot and
	refuses to start on errors, so a typo in a tuning value is reported by name instead of
	showing up as strange behaviour in a match.
]]

local InputCodec = require(script.Parent.Net.InputCodec)
local SnapshotCodec = require(script.Parent.Net.SnapshotCodec)

local MAX_PART_SIZE = 2048 -- Roblox limit per axis, in studs

type Rule = { Path: string, Min: number, Max: number, Integer: boolean? }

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
	{ Path = "Cell.DecayRate", Min = 0, Max = 0.1 },
	{ Path = "Cell.Spawn.ClearDistance", Min = 0, Max = 1000 },
	{ Path = "Cell.Spawn.BorderMargin", Min = 0, Max = 1000 },
	{ Path = "Cell.Spawn.Attempts", Min = 1, Max = 200, Integer = true },

	{ Path = "Food.Count", Min = 0, Max = 5000, Integer = true },
	{ Path = "Food.MinGap", Min = 0, Max = 20 },
	{ Path = "Food.BorderMargin", Min = 0, Max = 100 },
	{ Path = "Food.Attempts", Min = 1, Max = 100, Integer = true },

	{ Path = "Net.TickRate", Min = 10, Max = 60, Integer = true },
	{ Path = "Net.MaxTicksPerFrame", Min = 1, Max = 60, Integer = true },
	{ Path = "Net.SnapshotInterval", Min = 1, Max = 10, Integer = true },
	{ Path = "Net.MaxPacketBytes", Min = 100, Max = 1000, Integer = true },
	{ Path = "Net.InputRedundancy", Min = 1, Max = InputCodec.MAX_INPUTS, Integer = true },
	{ Path = "Net.MaxInputLead", Min = 5, Max = 120, Integer = true },
	{ Path = "Net.InputHoldTicks", Min = 1, Max = 600, Integer = true },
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
	{ Path = "Camera.Menu.OrbitRadius", Min = 0, Max = 1000 },
	{ Path = "Camera.Menu.OrbitSeconds", Min = 1, Max = 3600 },

	{ Path = "Input.Pointer.Deadzone", Min = 0, Max = 10 },
	{ Path = "Input.Pointer.FullSpeed", Min = 0.01, Max = 20 },
	{ Path = "Input.Joystick.ScreenFraction", Min = 0.02, Max = 0.5 },
	{ Path = "Input.Joystick.MinRadius", Min = 10, Max = 500 },
	{ Path = "Input.Joystick.MaxRadius", Min = 10, Max = 500 },
	{ Path = "Input.Joystick.Deadzone", Min = 0, Max = 0.9 },
}

local ConfigValidator = {}

local function lookup(config: any, path: string): any
	local value = config
	for _, key in string.split(path, ".") do
		value = if type(value) == "table" then value[key] else nil
	end
	return value
end

-- Relations between values that already passed their own range check.
local function checkRelations(config: any, check: (condition: boolean, message: string) -> ())
	local arena, cell, net = config.Arena, config.Cell, config.Net
	local startRadius = cell.RadiusScale * math.sqrt(cell.StartMass)
	local maxRadius = cell.RadiusScale * math.sqrt(cell.MaxMass)

	check(2 * (arena.Radius + arena.Border.Width) <= MAX_PART_SIZE, "Arena.Radius is too large for a single floor part")
	check(arena.Border.Segments % 2 == 0, "Arena.Border.Segments must be even")

	check(cell.StartMass <= cell.MaxMass, "Cell.StartMass must not exceed Cell.MaxMass")
	check(cell.MinSpeed <= cell.BaseSpeed, "Cell.MinSpeed must not exceed Cell.BaseSpeed")
	check(maxRadius <= arena.Radius / 2, "Cell.MaxMass gives a cell wider than half the arena")
	check(maxRadius <= SnapshotCodec.MAX_RADIUS, "Cell.MaxMass gives a radius that does not fit in a snapshot")
	check(
		startRadius + cell.Spawn.BorderMargin < arena.Radius,
		"Cell.Spawn.BorderMargin leaves no room for spawning in the arena"
	)

	check(
		SnapshotCodec.size(config.Game.MaxPlayers - 1) <= net.MaxPacketBytes,
		"Game.MaxPlayers does not fit in one snapshot packet (Net.MaxPacketBytes)"
	)
	check(net.InterpolationDelay >= net.SnapshotInterval, "Net.InterpolationDelay must cover Net.SnapshotInterval")
	check(net.TargetInputLead < net.MaxInputLead, "Net.TargetInputLead must be below Net.MaxInputLead")
	check(net.TargetInputLead < net.ResyncTicks, "Net.TargetInputLead must be below Net.ResyncTicks")
	for name, limit in net.RateLimits do
		check(limit.Rate > 0 and limit.Burst >= 1, `Net.RateLimits.{name} must allow at least one request`)
	end
	check(net.RateLimits.PlayerInput.Rate > net.TickRate, "Net.RateLimits.PlayerInput.Rate must exceed Net.TickRate")

	local camera, input = config.Camera, config.Input
	check(camera.BaseViewHeight <= camera.MaxViewHeight, "Camera.BaseViewHeight must not exceed Camera.MaxViewHeight")
	local widestView =
		math.max(camera.MaxViewHeight, camera.Menu.ViewHeight, camera.BaseViewHeight * camera.SpawnZoomOut)
	check(
		arena.Radius + widestView * camera.ReferenceAspect / 2 <= 0.95 * MAX_PART_SIZE,
		"The widest camera view would show the end of the backdrop (see ArenaBlueprint)"
	)
	check(input.Pointer.Deadzone < input.Pointer.FullSpeed, "Input.Pointer.Deadzone must be below FullSpeed")
	check(input.Joystick.MinRadius <= input.Joystick.MaxRadius, "Input.Joystick.MinRadius must not exceed MaxRadius")
end

local function checkFood(config: any, check: (condition: boolean, message: string) -> ())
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

-- Returns one readable message per problem; an empty list means the configuration is valid.
function ConfigValidator.validate(config: any): { string }
	local errors: { string } = {}
	local function check(condition: boolean, message: string)
		if not condition then
			table.insert(errors, message)
		end
	end

	for _, rule in RULES do
		local value = lookup(config, rule.Path)
		local valid = type(value) == "number" and value >= rule.Min and value <= rule.Max
		check(valid, `{rule.Path} must be a number from {rule.Min} to {rule.Max} (got {tostring(value)})`)
		if valid and rule.Integer then
			check(value % 1 == 0, `{rule.Path} must be a whole number (got {value})`)
		end
	end
	if #errors == 0 then
		checkRelations(config, check)
		checkFood(config, check)
	end

	local colors = config.Theme.Cells
	check(#colors >= 2 and #colors <= 255, "Theme.Cells must hold between 2 and 255 colours")
	for language, strings in config.Text do
		for key in config.Text.en do
			check(type(strings[key]) == "string", `Text.{language}.{key} is missing`)
		end
	end
	return errors
end

return ConfigValidator
