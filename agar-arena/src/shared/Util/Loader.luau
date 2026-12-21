--!strict
--[[
	Loader
	Runs every ModuleScript of a folder as a service (server) or controller (client).

	A module returns a table that may define:
	  Priority: number?   lower runs first (default 100); ties sort by name
	  Init(self)          set up state and connections; must not yield
	  Start(self)         runs in its own thread once every Init has finished
	  Update(self, dt)    runs on every frame, in the same order; must not yield

	A module that fails is reported and the others keep working.
]]

local Log = require(script.Parent.Log)

export type Module = {
	Priority: number?,
	Init: ((self: any) -> ())?,
	Start: ((self: any) -> ())?,
	Update: ((self: any, dt: number) -> ())?,
	[any]: any,
}

type Entry = { Name: string, Module: Module, UpdateError: string? }

local DEFAULT_PRIORITY = 100

local Loader = {}

local function withStack(message: any): string
	return debug.traceback(tostring(message), 2)
end

-- Calls a method of `module`. Returns nil, or the error with its stack when it fails.
local function failure(method: any, module: Module, dt: number?): string?
	local ok, err = xpcall(method, withStack, module, dt)
	return if ok then nil else tostring(err)
end

local function load(container: Instance, log: Log.Logger): { Entry }
	local entries: { Entry } = {}
	for _, child in container:GetChildren() do
		if child:IsA("ModuleScript") then
			local ok, result = pcall(require, child)
			if ok and type(result) == "table" then
				table.insert(entries, { Name = child.Name, Module = result :: Module, UpdateError = nil })
			else
				log:error(`could not load {child:GetFullName()}:`, result)
			end
		end
	end
	table.sort(entries, function(a: Entry, b: Entry): boolean
		local first = a.Module.Priority or DEFAULT_PRIORITY
		local second = b.Module.Priority or DEFAULT_PRIORITY
		if first ~= second then
			return first < second
		end
		return a.Name < b.Name
	end)
	return entries
end

-- Loads and starts the modules in `container`. Returns the function that runs their
-- Update methods; call it once per frame.
function Loader.run(container: Instance, log: Log.Logger): (dt: number) -> ()
	local entries = load(container, log)
	local ready: { Entry } = {}
	for _, entry in entries do
		local init = entry.Module.Init
		local err = if init then failure(init, entry.Module) else nil
		if err then
			log:error(`{entry.Name}.Init failed:`, err)
		else
			table.insert(ready, entry)
		end
	end

	local updated: { Entry } = {}
	for _, entry in ready do
		local start = entry.Module.Start
		if start then
			task.spawn(function()
				local err = failure(start, entry.Module)
				if err then
					log:error(`{entry.Name}.Start failed:`, err)
				end
			end)
		end
		if entry.Module.Update then
			table.insert(updated, entry)
		end
	end
	log:info(`{#ready}/{#entries} modules running`)

	return function(dt: number)
		for _, entry in updated do
			local err = failure(entry.Module.Update, entry.Module, dt)
			-- An error that repeats on every frame is only written once.
			if err and err ~= entry.UpdateError then
				entry.UpdateError = err
				log:error(`{entry.Name}.Update failed:`, err)
			end
		end
	end
end

return Loader
