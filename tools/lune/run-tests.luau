--[[
	Offline spec runner (Lune)

	Runs the TestEZ specs that only need pure Luau + Roblox datatypes, without Roblox
	Studio. It emulates the Rojo file -> instance mapping for `script` and `require`,
	provides Roblox datatypes from @lune/roblox, and implements the subset of TestEZ
	used by this project (describe / it / expect with to/be/never, equal, ok, throw, near).

	Specs that need the live DataModel (instances, physics, events) are listed in
	STUDIO_ONLY and must be run in the Studio test place (docs/TESTING.md).

	Usage (from the repository root):
	  lune run tools/lune/run-tests.luau
	Exit code 1 when any test fails.
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local process = require("@lune/process")
local roblox = require("@lune/roblox")
local task = require("@lune/task")

local STUDIO_ONLY = {
	["Cleanup.spec.luau"] = "needs Instance lifecycle, BindableEvent and workspace",
}

-- Virtual instance tree ------------------------------------------------------

type Node = {
	Name: string,
	Path: string?, -- file or directory on disk (nil for virtual nodes)
	IsModule: boolean,
	Parent: Node?,
	Children: { [string]: Node }?, -- virtual children (services)
}

local proxies: { [Node]: any } = {}
local nodesByProxy: { [any]: Node } = {}
local moduleCache: { [string]: any } = {}

local makeProxy: (node: Node) -> any
local requireModule: (target: any) -> any

-- Lune's filesystem calls yield, which is not allowed inside metamethods, so the
-- source tree is scanned once up front.
local directories: { [string]: boolean } = {}
local sources: { [string]: string } = {}

local function scan(path: string)
	directories[path] = true
	for _, entry in fs.readDir(path) do
		local full = `{path}/{entry}`
		if fs.isDir(full) then
			scan(full)
		elseif string.match(entry, "%.luau$") then
			sources[full] = fs.readFile(full)
		end
	end
end
scan("src/shared")
scan("tests/specs")

local function childOf(node: Node, name: string): Node?
	if node.Children and node.Children[name] then
		return node.Children[name]
	end
	local path = node.Path
	if path == nil or node.IsModule then
		return nil
	end
	local dir = `{path}/{name}`
	if directories[dir] then
		return { Name = name, Path = dir, IsModule = false, Parent = node }
	end
	local file = `{path}/{name}.luau`
	if sources[file] then
		return { Name = name, Path = file, IsModule = true, Parent = node }
	end
	return nil
end

makeProxy = function(node: Node): any
	local existing = proxies[node]
	if existing then
		return existing
	end
	local proxy = setmetatable({}, {
		__index = function(_, key: string)
			if key == "Name" then
				return node.Name
			elseif key == "Parent" then
				return if node.Parent then makeProxy(node.Parent) else nil
			elseif key == "FindFirstChild" or key == "WaitForChild" then
				return function(_self, name: string)
					local child = childOf(node, name)
					return if child then makeProxy(child) else nil
				end
			elseif key == "GetFullName" then
				return function()
					return node.Path or node.Name
				end
			end
			local child = childOf(node, key)
			if child == nil then
				error(`{key} is not a valid member of {node.Path or node.Name}`, 2)
			end
			return makeProxy(child)
		end,
		__tostring = function()
			return node.Name
		end,
	})
	proxies[node] = proxy
	nodesByProxy[proxy] = node
	return proxy
end

-- Canonicalise nodes by path so the same file always maps to the same proxy.
local nodeByPath: { [string]: Node } = {}
local originalChildOf = childOf
childOf = function(node: Node, name: string): Node?
	local child = originalChildOf(node, name)
	if child and child.Path then
		local known = nodeByPath[child.Path]
		if known then
			return known
		end
		nodeByPath[child.Path] = child
	end
	return child
end

-- Roblox-like globals ----------------------------------------------------------

local root: Node = { Name = "game", IsModule = false, Children = {} }
local replicatedStorage: Node = { Name = "ReplicatedStorage", IsModule = false, Parent = root, Children = {} }
local sharedNode: Node = { Name = "Shared", Path = "src/shared", IsModule = false, Parent = replicatedStorage }
nodeByPath["src/shared"] = sharedNode;
(replicatedStorage.Children :: any).Shared = sharedNode

local services: { [string]: any } = {
	ReplicatedStorage = makeProxy(replicatedStorage),
	RunService = {
		IsServer = function()
			return true
		end,
		IsClient = function()
			return false
		end,
		IsStudio = function()
			return false
		end,
	},
}

local game = {
	GetService = function(_self, name: string)
		local service = services[name]
		if service == nil then
			error(`service {name} is not available in the offline runner`, 2)
		end
		return service
	end,
}

-- TestEZ subset ----------------------------------------------------------------

local results = { passed = 0, failed = 0, failures = {} :: { string } }
local scope: { string } = {}

local function describe(name: string, body: () -> ())
	table.insert(scope, name)
	body()
	table.remove(scope)
end

local function it(name: string, body: () -> ())
	local fullName = table.concat(scope, " > ") .. " > " .. name
	local ok, err = xpcall(body, debug.traceback)
	if ok then
		results.passed += 1
	else
		results.failed += 1
		table.insert(results.failures, `{fullName}\n    {tostring(err)}`)
	end
end

local function expect(value: any)
	local function build(negated: boolean): any
		local expectation = {}
		local function check(condition: boolean, message: string)
			if negated then
				condition = not condition
				message = "NOT " .. message
			end
			if not condition then
				error("expectation failed: " .. message, 3)
			end
		end
		function expectation.equal(expected: any)
			check(value == expected, `expected {tostring(expected)}, got {tostring(value)}`)
		end
		function expectation.ok()
			check(value ~= nil and value ~= false, `expected a truthy value, got {tostring(value)}`)
		end
		function expectation.throw()
			local ok = pcall(value)
			check(not ok, "expected the function to throw")
		end
		function expectation.near(expected: number, limit: number?)
			local tolerance = limit or 1e-7
			check(math.abs(value - expected) <= tolerance, `expected {value} to be within {tolerance} of {expected}`)
		end
		return setmetatable(expectation, {
			__index = function(self, key)
				if key == "never" then
					return build(not negated)
				elseif key == "to" or key == "be" or key == "been" or key == "have" or key == "was" or key == "at" then
					return self
				end
				return nil
			end,
		})
	end
	return build(false)
end

-- Module loading -----------------------------------------------------------------

local function makeEnvironment(scriptProxy: any): { [string]: any }
	return {
		-- Luau standard library
		assert = assert,
		error = error,
		getmetatable = getmetatable,
		ipairs = ipairs,
		next = next,
		pairs = pairs,
		pcall = pcall,
		print = print,
		rawequal = rawequal,
		rawget = rawget,
		rawlen = rawlen,
		rawset = rawset,
		select = select,
		setmetatable = setmetatable,
		tonumber = tonumber,
		tostring = tostring,
		type = type,
		typeof = typeof,
		warn = warn,
		xpcall = xpcall,
		bit32 = bit32,
		buffer = buffer,
		coroutine = coroutine,
		debug = debug,
		math = math,
		os = os,
		string = string,
		table = table,
		utf8 = utf8,
		-- Roblox
		task = task,
		game = game,
		script = scriptProxy,
		require = requireModule,
		Vector3 = roblox.Vector3,
		Vector2 = roblox.Vector2,
		CFrame = roblox.CFrame,
		Color3 = roblox.Color3,
		UDim2 = roblox.UDim2,
		Enum = roblox.Enum,
		-- TestEZ
		describe = describe,
		it = it,
		expect = expect,
	}
end

requireModule = function(target: any): any
	local node = nodesByProxy[target]
	if node == nil or not node.IsModule or node.Path == nil then
		error(`require expects a module script proxy, got {tostring(target)}`, 2)
	end
	local path = node.Path :: string
	if moduleCache[path] ~= nil then
		return moduleCache[path]
	end
	local source = sources[path]
	local chunk = luau.load(source, {
		debugName = path,
		environment = makeEnvironment(target),
		injectGlobals = false,
	})
	local result = chunk()
	moduleCache[path] = result
	return result
end

-- Run ------------------------------------------------------------------------------

local specsNode: Node = { Name = "specs", Path = "tests/specs", IsModule = false }
nodeByPath["tests/specs"] = specsNode

local files = {}
for path in sources do
	local file = string.match(path, "^tests/specs/([^/]+)$")
	if file then
		table.insert(files, file)
	end
end
table.sort(files)
local skipped = 0
for _, file in files do
	if string.match(file, "%.spec%.luau$") then
		if STUDIO_ONLY[file] then
			skipped += 1
			print(`SKIP  {file} (Studio only: {STUDIO_ONLY[file]})`)
		else
			local name = string.gsub(file, "%.luau$", "")
			local spec = requireModule(makeProxy(childOf(specsNode, name) :: Node))
			describe(name, spec)
		end
	end
end

for _, failure in results.failures do
	print("FAIL  " .. failure)
end
print(`\n{results.passed} passed, {results.failed} failed, {skipped} spec file(s) skipped (Studio only)`)
process.exit(if results.failed > 0 then 1 else 0)
