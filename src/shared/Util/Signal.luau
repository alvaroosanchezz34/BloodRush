--!strict
--[[
	Signal
	Minimal Lua-side event used for communication between modules on the same machine
	(e.g. MovementController -> CameraController). Network events use Remotes instead.

	Handlers run in their own thread via task.spawn, so a yielding or erroring handler
	never blocks other handlers or the code that fired the signal.
]]

type Handler = (...any) -> ()

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
	_handler: Handler,
	_signal: Signal,
}

export type Signal = {
	_connections: { Connection },
	Connect: (self: Signal, handler: Handler) -> Connection,
	Once: (self: Signal, handler: Handler) -> Connection,
	Wait: (self: Signal) -> ...any,
	Fire: (self: Signal, ...any) -> (),
	DisconnectAll: (self: Signal) -> (),
	Destroy: (self: Signal) -> (),
}

local ConnectionMethods = {}
ConnectionMethods.__index = ConnectionMethods

function ConnectionMethods.Disconnect(self: Connection)
	if not self.Connected then
		return
	end
	self.Connected = false
	local connections = self._signal._connections
	local index = table.find(connections, self)
	if index then
		table.remove(connections, index)
	end
end

local SignalMethods = {}
SignalMethods.__index = SignalMethods

function SignalMethods.Connect(self: Signal, handler: Handler): Connection
	local connection = setmetatable({
		Connected = true,
		_handler = handler,
		_signal = self,
	}, ConnectionMethods) :: any
	table.insert(self._connections, connection)
	return connection
end

function SignalMethods.Once(self: Signal, handler: Handler): Connection
	local connection: Connection
	connection = self:Connect(function(...)
		if connection.Connected then
			connection:Disconnect()
			handler(...)
		end
	end)
	return connection
end

function SignalMethods.Wait(self: Signal): ...any
	local thread = coroutine.running()
	self:Once(function(...)
		task.spawn(thread, ...)
	end)
	return coroutine.yield()
end

function SignalMethods.Fire(self: Signal, ...: any)
	-- Iterate over a snapshot so handlers may connect/disconnect while firing.
	for _, connection in table.clone(self._connections) do
		if connection.Connected then
			task.spawn(connection._handler, ...)
		end
	end
end

function SignalMethods.DisconnectAll(self: Signal)
	for _, connection in table.clone(self._connections) do
		connection:Disconnect()
	end
end

function SignalMethods.Destroy(self: Signal)
	self:DisconnectAll()
end

local Signal = {}

function Signal.new(): Signal
	return setmetatable({ _connections = {} }, SignalMethods) :: any
end

return Signal
