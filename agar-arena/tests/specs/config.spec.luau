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
			{ "Game.MaxPlayers", 150 }, -- does not fit in a packet
			{ "Net.InterpolationDelay", 1 }, -- shorter than the time between snapshots
			{ "Net.TargetInputLead", 7 }, -- would restart the clock all the time
			{ "Camera.BaseViewHeight", 900 }, -- above MaxViewHeight
			{ "Camera.MaxViewHeight", 1900 }, -- would show the end of the backdrop
			{ "Input.Pointer.Deadzone", 5 }, -- above FullSpeed
		}
		for _, case in cases do
			local path, value = case[1], case[2]
			check.that(problemsWith(path :: string, value) ~= "", `{path} = {value} was not reported`)
		end
	end)

	test("a missing translation is reported", function()
		local config = clone(Config)
		config.Text.es.Play = nil
		check.equal(table.concat(ConfigValidator.validate(config)), "Text.es.Play is missing")
	end)
end
