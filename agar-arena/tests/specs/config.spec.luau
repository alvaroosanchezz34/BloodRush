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
		local keys = string.split(path, ".")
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
			Config.Theme.Cells[1] = nil
		end)
	end)

	test("a wrong value is reported by name", function()
		local cases = {
			{ "Arena.Radius", -5 },
			{ "Arena.Radius", "600" },
			{ "Arena.Border.Segments", 60.5 },
			{ "Cell.BaseSpeed", 0 / 0 },
			{ "Net.TickRate", 0 },
			{ "Camera.FieldOfView", 180 },
			{ "Input.Joystick.Deadzone", 1 },
		}
		for _, case in cases do
			local path, value = case[1], case[2]
			local problems = problemsWith(path :: string, value)
			check.that(string.find(problems, path :: string, 1, true), `{path} = {value} was not reported`)
		end
	end)

	test("contradictory values are reported", function()
		local cases = {
			{ "Arena.Border.Segments", 121 }, -- odd
			{ "Cell.StartMass", 20000 }, -- above MaxMass
			{ "Cell.MaxMass", 1000000 }, -- does not fit in the arena
			{ "Cell.Spawn.BorderMargin", 599 }, -- nowhere to appear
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
