--!strict
--[[
	Loader
	Two-phase lifecycle for services (server) and controllers (client).

	Each module in a container is a table that may define:
	  Priority: number?  -- lower runs first (default 100); ties sort by name
	  Init(self)         -- synchronous setup: create state, connect internal signals.
	                     -- Must not yield and must not assume other modules started.
	  Start(self)        -- runs in its own thread after EVERY Init succeeded or failed;
	                     -- may yield and may call other modules.

	Modules require each other directly with `require`; the Loader only guarantees order.
	A module whose Init errors is reported and does not Start; the rest continue so a
	single broken system does not take the whole build down during development.
]]

local Log = require(script.Parent.Log)

export type Module = {
	Priority: number?,
	Init: ((self: any) -> ())?,
	Start: ((self: any) -> ())?,
	[any]: any,
}

export type Entry = {
	Name: string,
	Module: Module,
}

local DEFAULT_PRIORITY = 100

local Loader = {}

local function priorityOf(entry: Entry): number
	local priority = entry.Module.Priority
	return if type(priority) == "number" then priority else DEFAULT_PRIORITY
end

-- Requires every ModuleScript directly inside `container` and returns them in
-- execution order. Modules that fail to load are logged and skipped.
function Loader.load(container: Instance, log: Log.Logger): { Entry }
	local entries: { Entry } = {}
	for _, child in container:GetChildren() do
		if child:IsA("ModuleScript") then
			local ok, result = pcall(require, child)
			if not ok then
				log:error(`failed to load {child:GetFullName()}:`, result)
			elseif type(result) ~= "table" then
				log:error(`{child:GetFullName()} must return a table, got {typeof(result)}`)
			else
				table.insert(entries, { Name = child.Name, Module = result :: Module })
			end
		end
	end
	table.sort(entries, function(a, b)
		local pa, pb = priorityOf(a), priorityOf(b)
		if pa ~= pb then
			return pa < pb
		end
		return a.Name < b.Name
	end)
	return entries
end

-- Runs Init on every entry in order, then Start on each successfully initialised entry.
-- Returns true when every Init succeeded.
function Loader.run(entries: { Entry }, log: Log.Logger): boolean
	local initialised: { Entry } = {}
	local allOk = true

	for _, entry in entries do
		local init = entry.Module.Init
		if init then
			local ok, err = xpcall(init, debug.traceback, entry.Module)
			if ok then
				table.insert(initialised, entry)
			else
				allOk = false
				log:error(`{entry.Name}.Init failed:`, err)
			end
		else
			table.insert(initialised, entry)
		end
	end

	for _, entry in initialised do
		local start = entry.Module.Start
		if start then
			task.spawn(function()
				local ok, err = xpcall(start, debug.traceback, entry.Module)
				if not ok then
					log:error(`{entry.Name}.Start failed:`, err)
				end
			end)
		end
	end

	log:info(`started {#initialised}/{#entries} module(s)`)
	return allOk
end

return Loader
