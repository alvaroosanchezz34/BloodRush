--!strict
--[[
	onWorldEvent
	Listens to one kind of message of WorldEvent, the reliable remote with which the server
	tells what cannot be missed. They always arrive in the order in which they were sent.

		onWorldEvent("Ranking", function(packet) ... end)
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

type Handler = (payload: any) -> ()

local handlers: { [string]: { Handler } } = {}

local function dispatch(kind: string, payload: any)
	local listening = handlers[kind]
	if listening then
		for _, handler in listening do
			task.spawn(handler, payload)
		end
	end
end

return function(kind: string, handler: Handler)
	if next(handlers) == nil then
		ReplicatedStorage.Shared.Remotes.WorldEvent.OnClientEvent:Connect(dispatch)
	end
	handlers[kind] = handlers[kind] or {}
	table.insert(handlers[kind], handler)
end
