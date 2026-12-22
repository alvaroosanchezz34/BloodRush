local Engine = require("../harness/Engine")
local check = require("../harness/check")

return function(test)
	local sandbox = Engine.new():Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local ConfigValidator = sandbox:Require("Shared/ConfigValidator")

	local function clone(value: any): any
		if type(value) ~= "table" then
			return value
		end
		local copy = {}
		for key, child in value do
			copy[key] = clone(child)
		end
		return copy
	end

	-- Validates the shipped configuration with one value replaced.
	local function problemsWith(path: string, value: any): string
		local config = clone(Config)
		local keys = {} :: { any }
		for index, key in string.split(path, ".") do
			keys[index] = tonumber(key) or key
		end
		local parent = config
		for index = 1, #keys - 1 do
			parent = parent[keys[index]]
		end
		assert(parent[keys[#keys]] ~= nil, `{path} does not exist`)
		parent[keys[#keys]] = value
		return table.concat(ConfigValidator.validate(config), "\n")
	end

	test("the shipped configuration is valid", function()
		check.equal(table.concat(ConfigValidator.validate(Config), "\n"), "")
	end)

	test("no value can be changed at runtime", function()
		check.throws(function()
			Config.Cell.StartMass = 1
		end)
		check.throws(function()
			Config.Arena.Grid.Spacing = 1
		end)
		check.throws(function()
			Config.Food.Kinds[1].Mass = 1000
		end)
		check.throws(function()
			Config.Theme.Cells[1] = nil
		end)
		check.throws(function()
			Config.Skins[1].Unlock.Value = 0
		end)
		check.throws(function()
			table.insert(Config.Hazards.Whirlpools.Orbits, {})
		end)
	end)

	test("a wrong value is reported by name", function()
		local cases = {
			{ "Arena.Radius", -5 },
			{ "Arena.Radius", "600" },
			{ "Arena.Border.Segments", 60.5 },
			{ "Cell.BaseSpeed", 0 / 0 },
			{ "Cell.DecayRate", 0.5 },
			{ "Food.Count", 1800.5 },
			{ "Food.Attempts", 0 },
			{ "Food.Kinds[1].Mass", 0, "Food.Kinds.1.Mass" },
			{ "Food.Kinds[2].Radius", 0, "Food.Kinds.2.Radius" },
			{ "Theme.Food[3]", {}, "Theme.Food.3" },
			{ "Net.TickRate", 0 },
			{ "Camera.FieldOfView", 180 },
			{ "Input.Joystick.Deadzone", 1 },
			{ "Cell.Absorb.MassRatio", 1 },
			{ "Cell.Split.MaxPieces", 13 },
			{ "Cell.Merge.PushSpeed", 0 },
			{ "Cell.Throw.FlightTicks", 1.5 },
			{ "Food.Thrown.Max", 5 },
			{ "Hazards.Crystals.ShardShare", 1 },
			{ "Hazards.Whirlpools.SpoutsPerSecond", 0 },
			{ "Contest.King.Margin", 0.9 },
			{ "Contest.Levels.Max", 0 },
			{ "Contest.Experience.PerMass", -1 },
			{ "Bots.ThinkTicks", 0 },
			{ "Quality.Automatic.Start", 4 },
			{ "Progress.AutosaveSeconds", 1 }, -- more requests than what Roblox allows
			{ "Progress.Attempts", 0 },
		}
		for _, case in cases do
			local name, value = case[1] :: string, case[2]
			local problems = problemsWith((case[3] or name) :: string, value)
			check.that(string.find(problems, name, 1, true), `{name} = {value} was not reported`)
		end
	end)

	test("contradictory values are reported", function()
		local cases = {
			{ "Arena.Border.Segments", 121 }, -- odd
			{ "Cell.StartMass", 20000 }, -- above MaxMass
			{ "Cell.MaxMass", 1000000 }, -- does not fit in the arena
			{ "Cell.Spawn.BorderMargin", 599 }, -- nowhere to appear
			{ "Food.MinGap", 3 }, -- the biggest pellets would overlap
			{ "Food.Kinds.1.Share", 0.5 }, -- the shares do not add up to 1
			{ "Net.InterpolationDelay", 1 }, -- shorter than the time between snapshots
			{ "Net.TargetInputLead", 7 }, -- would restart the clock all the time
			{ "Camera.BaseViewHeight", 900 }, -- above MaxViewHeight
			{ "Camera.MaxViewHeight", 1900 }, -- would show the end of the backdrop
			{ "Camera.SpawnZoomOut", 3 }, -- would show cells that are not sent
			{ "Cell.Deadzone", 5 }, -- above FullSpeed
			{ "Cell.Spawn.ShieldSeconds", 9 }, -- does not fit in a snapshot
			{ "Cell.Split.MinMass", 30 }, -- halves smaller than a new cell
			{ "Cell.Throw.MinMass", 31 }, -- the same after throwing mass
			{ "Cell.Throw.Cost", 5 }, -- would create mass out of nothing
			{ "Hazards.Whirlpools.Orbits.1.Distance", 560 }, -- out of the arena
			{ "Hazards.Whirlpools.Orbits.2.Seconds", 0 },
			{ "Bots.Total", 31 }, -- above MaxPlayers
			{ "Bots.StartMass.Min", 10 }, -- smaller than a new cell
			{ "Bots.Courage.Min", 0.95 }, -- above Max
			{ "Bots.Caution.Min", 1.5 },
			{ "Bots.Ambition.Min", 0 },
			{ "Quality.Automatic.SlowFps", 60 }, -- above FastFps
			{ "Quality.Levels.1.Discs", 4 },
			{ "Net.RateLimits.PlayerInput.Rate", 20 }, -- fewer than ticks
			{ "Net.RateLimits.SaveChoice.Burst", 0 },
			{ "Net.MaxPacketBytes", 150 }, -- the cells of one player do not fit
			{ "Settings.1.Default", 101 }, -- above Max
			{ "Settings.1.Step", 7 }, -- never gets to Max
			{ "Skins.2.Id", "Classic" }, -- repeated
			{ "Skins.1.Unlock.Value", 5 }, -- nothing to wear at the beginning
			{ "Skins.3.Unlock.Kind", "Luck" }, -- nobody counts it
			{ "Skins.2.Shapes.1.Width", 2.5 }, -- bigger than the cell
			{ "Skins.2.Shapes.1.Layer", 3 },
			{ "Sounds.Effects.Eat.Volume", 2 },
			{ "Sounds.Effects.Eat.Speed", 0 },
		}
		for _, case in cases do
			local path, value = case[1], case[2]
			check.that(problemsWith(path :: string, value) ~= "", `{path} = {value} was not reported`)
		end
	end)

	test("a missing translation is reported", function()
		for _, key in { "Play", "SkinGalaxy", "SettingMusic", "UnlockKingSeconds" } do
			local config = clone(Config)
			config.Text.es[key] = nil
			check.equal(table.concat(ConfigValidator.validate(config)), `Text.es.{key} is missing`)
		end
	end)

	test("both languages have exactly the same texts, with the same gaps to fill", function()
		local function gaps(text: string): string
			local names = {}
			for name in string.gmatch(text, "{(%w+)}") do
				table.insert(names, name)
			end
			table.sort(names)
			return table.concat(names, ",")
		end
		for key, text in Config.Text.en do
			check.that(Config.Text.es[key], `{key} is missing in Spanish`)
			check.equal(gaps(Config.Text.es[key]), gaps(text), `gaps of {key}`)
		end
		for key in Config.Text.es do
			check.that(Config.Text.en[key], `{key} is missing in English`)
		end
	end)
end
