--!strict
--[[
	Signal
	Event between modules on the same machine. Network events use Remotes instead.
	Handlers run in their own thread, so one that yields or fails never affects the
	others or the code that fired the signal.
]]

type Handler = (...any) -> ()

export type Connection = {
	Connected: boolean,
	Disconnect: (self: Connection) -> (),
}

export type Signal = {
	Connect: (self: Signal, handler: Handler) -> Connection,
	Fire: (self: Signal, ...any) -> (),
}

local Signal = {}

function Signal.new(): Signal
	local handlers: { [Connection]: Handler } = {}
	local order: { Connection } = {}
	local signal = {}

	function signal.Connect(_self: Signal, handler: Handler): Connection
		local connection: Connection
		connection = {
			Connected = true,
			Disconnect = function()
				if connection.Connected then
					connection.Connected = false
					handlers[connection] = nil
					table.remove(order, table.find(order, connection))
				end
			end,
		}
		handlers[connection] = handler
		table.insert(order, connection)
		return connection
	end

	function signal.Fire(_self: Signal, ...: any)
		-- Iterate over a copy: handlers may connect or disconnect while running.
		for _, connection in table.clone(order) do
			local handler = handlers[connection]
			if handler then
				task.spawn(handler, ...)
			end
		end
	end

	return signal
end

return Signal
