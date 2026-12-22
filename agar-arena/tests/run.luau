--[[
	Test runner (Lune)

	  lune run tests/run.luau                 every spec
	  lune run tests/run.luau netcode util    only spec files with one of these names
	  lune run tests/run.luau part=2/4        one test out of four, starting with the second:
	                                          to share the work between processes

	Run it from the project folder (the one with default.project.json). It builds the place
	with Rojo and runs the specs in tests/specs against the real scripts, using the stand-in
	for Roblox in tests/harness/Engine.luau. Exits with code 1 when something fails.
]]

local fs = require("@lune/fs")
local process = require("@lune/process")

local Engine = require("./harness/Engine")

local started = os.clock()

local wanted: { string } = {}
local part, parts = 1, 1
for _, argument in process.args do
	local first, second = string.match(argument, "^part=(%d+)/(%d+)$")
	if first and second then
		part, parts = tonumber(first) :: number, tonumber(second) :: number
	else
		table.insert(wanted, `{argument}.spec.luau`)
	end
end

-- A name of its own, so that several runs can happen at the same time.
Engine.PlaceFile = `build/test-{math.random(1e9)}.rbxl`
fs.writeDir("build")
local build = process.exec("rojo", { "build", "default.project.json", "--output", Engine.PlaceFile })
if not build.ok then
	print(build.stdout, build.stderr)
	process.exit(1)
end
Engine.new() -- reads the place
fs.removeFile(Engine.PlaceFile)

local found, passed, failed = 0, 0, 0

local function test(name: string, run: () -> ())
	found += 1
	if found % parts ~= part % parts then
		return -- another process has it
	end
	local ok, err = xpcall(run, function(message: any)
		return `{message}\n{debug.traceback("", 2)}`
	end)
	if ok then
		passed += 1
		print(`  ok    {name}`)
	else
		failed += 1
		print(`  FAIL  {name}\n{err}`)
	end
end

local files = fs.readDir("tests/specs")
table.sort(files)
for _, file in files do
	if string.match(file, "%.spec%.luau$") and (#wanted == 0 or table.find(wanted, file)) then
		print(file)
		require(`./specs/{string.gsub(file, "%.luau$", "")}`)(test)
	end
end

print(string.format("%d passed, %d failed (%.1f s)", passed, failed, os.clock() - started))
process.exit(if failed > 0 or found == 0 then 1 else 0)
