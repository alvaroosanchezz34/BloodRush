--!strict
--[[
	Cleanup
	Collects resources (connections, instances, threads, callbacks, objects with
	Destroy/Disconnect) and releases them together, in reverse order of registration.
	Every controller/service that creates per-character or per-encounter state owns one.

	local cleanup = Cleanup.new()
	cleanup:Add(RunService.Heartbeat:Connect(step))
	cleanup:Add(part)
	cleanup:Clean() -- disconnects and destroys everything
]]

local Cleanup = {}
Cleanup.__index = Cleanup

export type Cleanup = typeof(setmetatable({} :: { _items: { any } }, Cleanup))

local function release(item: any)
	local kind = typeof(item)
	if kind == "function" then
		item()
	elseif kind == "RBXScriptConnection" then
		item:Disconnect()
	elseif kind == "Instance" then
		item:Destroy()
	elseif kind == "thread" then
		-- task.cancel errors on the currently running thread; never cancel ourselves.
		if item ~= coroutine.running() and coroutine.status(item) ~= "dead" then
			task.cancel(item)
		end
	elseif kind == "table" then
		if type(item.Destroy) == "function" then
			item:Destroy()
		elseif type(item.Disconnect) == "function" then
			item:Disconnect()
		end
	end
end

local function isReleasable(item: any): boolean
	local kind = typeof(item)
	if kind == "function" or kind == "RBXScriptConnection" or kind == "Instance" or kind == "thread" then
		return true
	end
	return kind == "table" and (type(item.Destroy) == "function" or type(item.Disconnect) == "function")
end

function Cleanup.new(): Cleanup
	return setmetatable({ _items = {} }, Cleanup)
end

function Cleanup.Add<T>(self: Cleanup, item: T): T
	assert(isReleasable(item), `Cleanup cannot release a value of type {typeof(item)}`)
	table.insert(self._items, item)
	return item
end

function Cleanup.Clean(self: Cleanup)
	local items = self._items
	self._items = {}
	for index = #items, 1, -1 do
		local ok, err = pcall(release, items[index])
		if not ok then
			warn("[BLOOD//RUSH][Cleanup] failed to release item:", err)
		end
	end
end

function Cleanup.Destroy(self: Cleanup)
	self:Clean()
end

return Cleanup
