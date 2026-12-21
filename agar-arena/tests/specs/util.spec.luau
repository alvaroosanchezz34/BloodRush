local roblox = require("@lune/roblox")

local Engine = require("../harness/Engine")
local check = require("../harness/check")

return function(test)
	local engine = Engine.new()
	local sandbox = engine:Sandbox()
	local Loader = sandbox:Require("Shared/Util/Loader")
	local Signal = sandbox:Require("Shared/Util/Signal")
	local Freeze = sandbox:Require("Shared/Util/Freeze")

	local function folder(sources: { [string]: string }): any
		local container = roblox.Instance.new("Folder")
		for name, source in sources do
			local module = roblox.Instance.new("ModuleScript")
			module.Name = name
			module.Source = source
			module.Parent = container
		end
		return container
	end

	-- A log that keeps what is written.
	local function memoryLog(): (any, { string })
		local lines = {}
		local function write(kind: string)
			return function(_: any, ...: any)
				table.insert(lines, kind .. " " .. table.concat({ ... }, " "))
			end
		end
		return { info = write("info"), error = write("error") }, lines
	end

	test("modules start in order of priority, then by name", function()
		local log, lines = memoryLog()
		local step = [[
			local order = _G_order
			return {
				Priority = PRIORITY,
				Init = function(self) table.insert(self.Order(), "NAME init") end,
				Start = function(self) table.insert(self.Order(), "NAME start") end,
				Update = function(self, dt) table.insert(self.Order(), "NAME " .. dt) end,
				Order = function() return require(script.Parent.Order).List end,
			}
		]]
		local function source(name: string, priority: string): string
			return (
				string.gsub(
					string.gsub(string.gsub(step, "local order = _G_order\n", ""), "PRIORITY", priority),
					"NAME",
					name
				)
			)
		end
		local container = folder({
			Order = "return { List = {} }",
			Beta = source("Beta", "nil"),
			Alpha = source("Alpha", "nil"),
			Last = source("Last", "200"),
			First = source("First", "1"),
		})
		local update = Loader.run(container, log)
		update(5)
		check.equal(
			table.concat(sandbox:_requireInstance(container.Order).List, ", "),
			"First init, Alpha init, Beta init, Last init, First start, Alpha start, Beta start, Last start, "
				.. "First 5, Alpha 5, Beta 5, Last 5"
		)
		check.equal(lines[1], "info 5/5 modules running")
	end)

	test("a module that fails is reported and does not stop the others", function()
		local log, lines = memoryLog()
		local container = folder({
			A_Broken = "error('cannot load')",
			B_BadInit = "return { Init = function() error('cannot init') end, Update = function() error('no') end }",
			C_BadUpdate = "return { Update = function() error('cannot update') end }",
			D_Good = "return { Frames = 0, Update = function(self) self.Frames += 1 end }",
		})
		local update = Loader.run(container, log)
		for _ = 1, 3 do
			update(0.1)
		end
		check.equal(sandbox:_requireInstance(container.D_Good).Frames, 3)
		check.equal(#lines, 4, "lines written")
		check.that(string.find(lines[1], "cannot load", 1, true), lines[1])
		check.that(string.find(lines[2], "cannot init", 1, true), lines[2])
		check.equal(lines[3], "info 2/3 modules running")
		check.that(string.find(lines[4], "cannot update", 1, true), lines[4])
	end)

	test("signals call every handler until it disconnects", function()
		local signal = Signal.new()
		local calls = {}
		local first = signal:Connect(function(value: number)
			table.insert(calls, `first {value}`)
		end)
		signal:Connect(function(value: number)
			table.insert(calls, `second {value}`)
			first:Disconnect()
		end)
		signal:Fire(1)
		signal:Fire(2)
		first:Disconnect()
		check.equal(table.concat(calls, ", "), "first 1, second 1, second 2")
	end)

	test("freezing reaches every level and accepts shared tables", function()
		local shared = { Value = 1 }
		local tree = Freeze.deep({ A = { B = shared }, C = shared })
		check.equal(table.isfrozen(tree.A.B), true)
		check.equal(table.isfrozen(tree.A), true)
	end)
end
