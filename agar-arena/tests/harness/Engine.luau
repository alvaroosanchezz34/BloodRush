--[[
	Engine
	A small stand-in for the parts of Roblox that the game uses, so that the real scripts
	can run on the command line: one server and any number of clients, each with its own
	copy of the place file, joined by a simulated network with latency, jitter and loss.

	Time is virtual. engine:Run(10) simulates ten seconds as fast as possible, and the same
	seed always gives the same result.

	Instances come from Lune, which rejects properties that do not exist and values of the
	wrong type. What this can NOT tell is how the game looks or feels, how fast it runs, or
	whether Roblox behaves differently from this file: that has to be tried in Studio.
]]

local fs = require("@lune/fs")
local luau = require("@lune/luau")
local roblox = require("@lune/roblox")

local layout = require("./layout")

local SERVER_FRAME = 1 / 60
local UNRELIABLE_LIMIT = 900 -- bytes, as documented for UnreliableRemoteEvent
local TOP_BAR = 58 -- pixels; interface positions are measured from under it
local STORE_SECONDS = 0.15 -- that a request to a data store takes
local CLOSE_SECONDS = 30 -- that a server has to finish when it closes
local WEB_SECONDS = 0.2 -- that a question to the web services of Roblox takes
local RECEIPT_SECONDS = 5 -- until Roblox tells again about a purchase that was not granted

local Engine = {
	PlaceFile = "build/test.rbxl", -- built with Rojo by tests/run.luau
	DATE = 1799841600, -- a Wednesday, the 13th of January of 2027, at noon
}
Engine.__index = Engine

local placeContents: string? = nil
local current: any -- the running engine; the hooks installed in Lune are global

-- Events and threads ---------------------------------------------------------

-- Numbers from 0 to 1 that look random and are always the same ones for the same seed.
local function newLuck(seed: number): () -> number
	return function()
		seed = seed * 16807 % 2147483647
		return seed / 2147483647
	end
end

-- Another series of them, that does not follow the one from which it comes.
local function branch(luck: () -> number): () -> number
	return newLuck(math.floor(luck() * 46340) * 46340 + math.floor(luck() * 46340) + 1)
end

local function resume(thread: thread, ...: any)
	local ok, err = coroutine.resume(thread, ...)
	if not ok then
		table.insert(current.Errors, `{err}\n{debug.traceback(thread)}`)
	end
end

local function spawn(callback: any, ...: any): thread
	local thread = if type(callback) == "thread" then callback else coroutine.create(callback)
	resume(thread, ...)
	return thread
end

local function newSignal()
	local connections = {}
	local signal = {}

	function signal.Connect(_: any, handler: any)
		local connection = { Connected = true, Handler = handler }
		function connection.Disconnect()
			connection.Connected = false
		end
		table.insert(connections, connection)
		return connection
	end

	function signal.Once(_: any, handler: any)
		local connection: any
		connection = signal:Connect(function(...: any)
			connection.Disconnect()
			handler(...)
		end)
		return connection
	end

	function signal.Fire(_: any, ...: any)
		for _, connection in table.clone(connections) do
			if connection.Connected then
				spawn(connection.Handler, ...)
			end
		end
	end

	return signal
end

local function signalOf(instance: any, name: string)
	local signals = current._signals[instance]
	if signals == nil then
		signals = {}
		current._signals[instance] = signals
	end
	if signals[name] == nil then
		signals[name] = newSignal()
	end
	return signals[name]
end

local function taskLibrary()
	return {
		spawn = spawn,
		defer = function(callback: any, ...: any)
			local arguments = table.pack(...)
			current:Schedule(0, function()
				spawn(callback, table.unpack(arguments, 1, arguments.n))
			end)
		end,
		delay = function(seconds: number, callback: any, ...: any)
			local arguments = table.pack(...)
			current:Schedule(seconds, function()
				spawn(callback, table.unpack(arguments, 1, arguments.n))
			end)
		end,
		wait = function(seconds: number?): number
			local thread, start = coroutine.running(), current.Now
			current:Schedule(math.max(seconds or 0, 1 / 60), function()
				resume(thread, current.Now - start)
			end)
			return coroutine.yield()
		end,
	}
end

-- Hooks into Lune's instances ------------------------------------------------

local EVENTS = {
	Instance = { "Destroying" }, -- never fired: nothing is destroyed that has to know it
	GuiService = { "MenuOpened", "MenuClosed" },
	InputAction = { "Pressed", "Released", "StateChanged" },
	RunService = { "Heartbeat" },
	Players = { "PlayerAdded", "PlayerRemoving" },
	UserInputService = { "InputBegan", "InputEnded", "TouchStarted", "TouchMoved", "TouchEnded" },
	GuiObject = { "MouseEnter", "MouseLeave", "InputBegan", "InputEnded" },
	GuiButton = { "Activated", "MouseButton1Down", "MouseButton1Up" },
	TextBox = { "FocusLost" },
	RemoteEvent = { "OnServerEvent", "OnClientEvent" },
	UnreliableRemoteEvent = { "OnServerEvent", "OnClientEvent" },
}

local function machineOf(instance: any): any
	-- The first one is for the DataModel itself.
	return current._machines[instance] or current._machines[instance:FindFirstAncestorOfClass("DataModel")]
end

-- Copies a value as a remote would, refusing what a remote cannot carry.
local function transfer(value: any): any
	local kind = typeof(value)
	if kind == "table" then
		assert(getmetatable(value) == nil, "a table with a metatable cannot be sent")
		local copy, keyType = {}, nil
		for key, child in value do
			keyType = keyType or type(key)
			assert(type(key) == keyType, "a table with mixed keys cannot be sent")
			assert(keyType == "number" or keyType == "string", `a table with {keyType} keys cannot be sent`)
			copy[key] = transfer(child)
		end
		return copy
	elseif kind == "buffer" then
		return buffer.fromstring(buffer.tostring(value))
	end
	assert(kind ~= "function" and kind ~= "thread", `a {kind} cannot be sent`)
	return value
end

local function hookRemote(className: string, reliable: boolean)
	roblox.implementMethod(className, "FireServer", function(remote: any, ...: any)
		local client = machineOf(remote)
		assert(client.Kind == "client", "FireServer was called on the server")
		current:_send(client, current.Server, reliable, remote.Name, "OnServerEvent", client.ServerPlayer, ...)
	end)
	roblox.implementMethod(className, "FireClient", function(remote: any, player: any, ...: any)
		assert(machineOf(remote).Kind == "server", "FireClient was called on a client")
		local client = assert(current._clients[player], "FireClient needs a connected player")
		current:_send(client, client, reliable, remote.Name, "OnClientEvent", nil, ...)
	end)
end

-- Data stores ----------------------------------------------------------------

-- What is saved. It outlives an engine: give it to another one to see what a later visit,
-- or another server, finds.
function Engine.newData(): any
	return {
		Published = true, -- false: like a place that has never been published
		Failures = 0, -- how many of the next requests fail
		Broken = {} :: { [string]: boolean }, -- the stores whose requests always fail, by name
		Requests = 0,
		Stores = {},
		Events = {}, -- what the analytics have been told; they fail with Broken.Analytics
	}
end

-- Copies a value as a data store would, refusing what it cannot keep.
local function persist(value: any): any
	local kind = type(value)
	if kind == "table" then
		assert(getmetatable(value) == nil, "a table with a metatable cannot be saved")
		local copy, keyType = {}, nil
		for key, child in value do
			keyType = keyType or type(key)
			assert(type(key) == keyType, "a table with mixed keys cannot be saved")
			assert(keyType == "string" or keyType == "number", `a table with {keyType} keys cannot be saved`)
			copy[key] = persist(child)
		end
		return copy
	end
	assert(kind == "string" or kind == "boolean" or kind == "number", `a {kind} cannot be saved`)
	assert(value == value and value ~= math.huge and value ~= -math.huge, "this number cannot be saved")
	return value
end

-- What it has is in data.Stores, by its name; or by "name/scope", if it has one of its own.
local function newStore(data: any, name: string, scope: string?, isOrdered: boolean): any
	assert(data.Published, "You must publish this place to the web to access DataStore.")
	assert(#name >= 1 and #name <= 50, "the name of a data store is too long")
	assert(scope == nil or #scope >= 1 and #scope <= 50, "the scope of a data store is too long")
	local key = if scope == nil or scope == "global" then name else `{name}/{scope}`
	data.Stores[key] = data.Stores[key] or {}
	local values = data.Stores[key]

	local function request()
		data.Requests += 1
		local engine, thread = current, coroutine.running()
		engine:Schedule(STORE_SECONDS, function()
			resume(thread)
		end)
		coroutine.yield()
		if data.Failures > 0 or data.Broken[name] then
			data.Failures = math.max(data.Failures - 1, 0)
			error("502: API Services rejected request with error. HTTP 500 (Internal Server Error)")
		end
	end

	local store = {}
	function store.GetAsync(_: any, key: string, options: any?): any
		assert(#key >= 1 and #key <= 50, "the key is too long")
		assert(options == nil or options.ClassName == "DataStoreGetOptions")
		request()
		return if values[key] == nil then nil else persist(values[key])
	end
	function store.UpdateAsync(_: any, key: string, transform: (old: any, info: any) -> ...any): any
		assert(#key >= 1 and #key <= 50, "the key is too long")
		request()
		local value, userIds = transform(if values[key] == nil then nil else persist(values[key]), nil)
		if value == nil then
			return nil
		end
		assert(userIds == nil or type(userIds[1]) == "number", "wrong list of users")
		if isOrdered then
			assert(type(value) == "number" and value % 1 == 0, "only whole numbers can be ordered")
		end
		values[key] = persist(value)
		return persist(value)
	end
	if isOrdered then
		function store.GetSortedAsync(_: any, ascending: boolean, pageSize: number, least: number?, most: number?): any
			assert(pageSize >= 1 and pageSize <= 100, "wrong page size")
			assert((least or 0) % 1 == 0 and (most or 0) % 1 == 0, "only whole numbers can be compared")
			request()
			local entries = {}
			for key, value in values do
				if value >= (least or -math.huge) and value <= (most or math.huge) then
					table.insert(entries, { key = key, value = value })
				end
			end
			table.sort(entries, function(a: any, b: any)
				if a.value ~= b.value then
					return (a.value < b.value) == ascending
				end
				return a.key < b.key
			end)
			return {
				GetCurrentPage = function()
					return table.move(entries, 1, math.min(pageSize, #entries), 1, {})
				end,
			}
		end
	end
	return store
end

-- Waits as a function that yields does.
local function wait(seconds: number)
	local thread = coroutine.running()
	current:Schedule(seconds, function()
		resume(thread)
	end)
	coroutine.yield()
end

local function installHooks()
	for className, names in EVENTS do
		for _, name in names do
			roblox.implementProperty(className, name, function(instance: any)
				return signalOf(instance, name)
			end)
		end
	end
	hookRemote("RemoteEvent", true)
	hookRemote("UnreliableRemoteEvent", false)

	roblox.implementMethod("DataModel", "IsLoaded", function()
		return true
	end)
	roblox.implementMethod("DataModel", "BindToClose", function(game: any, callback: () -> ())
		assert(machineOf(game).Kind == "server", "BindToClose was called on a client")
		table.insert(machineOf(game)._closing, callback)
	end)
	roblox.implementMethod("DataStoreService", "GetDataStore", function(_: any, name: string, scope: string?)
		return newStore(current.Data, name, scope, false)
	end)
	roblox.implementMethod("DataStoreService", "GetOrderedDataStore", function(_: any, name: string, scope: string?)
		return newStore(current.Data, name, scope, true)
	end)
	roblox.implementMethod("UserService", "GetUserInfosByUserIdsAsync", function(_: any, userIds: { number })
		local infos = {}
		for _, userId in userIds do
			assert(userId > 0, "HTTP 400 (Bad Request)")
			table.insert(infos, { Id = userId, Username = `user{userId}`, DisplayName = `Name{userId}` })
		end
		return infos
	end)
	roblox.implementMethod("Sound", "Play", function(sound: any)
		assert(sound.SoundId ~= "", `{sound:GetFullName()} has nothing to play`)
		local played = machineOf(sound).Played
		played[sound.Name] = (played[sound.Name] or 0) + 1
	end)
	roblox.implementMethod("Instance", "GetPropertyChangedSignal", function(instance: any, property: string)
		return signalOf(instance, `{property} changed`)
	end)
	roblox.implementMethod("Instance", "WaitForChild", function(instance: any, name: string)
		return assert(instance:FindFirstChild(name), `{instance:GetFullName()} has no child called {name}`)
	end)

	roblox.implementMethod("RunService", "IsServer", function(service: any)
		return machineOf(service).Kind == "server"
	end)
	roblox.implementMethod("RunService", "IsClient", function(service: any)
		return machineOf(service).Kind == "client"
	end)
	roblox.implementMethod("RunService", "IsStudio", function()
		return current.Studio
	end)
	roblox.implementMethod(
		"RunService",
		"BindToRenderStep",
		function(service: any, name: string, priority: number, callback: any)
			table.insert(machineOf(service)._renderSteps, { Name = name, Priority = priority, Callback = callback })
		end
	)

	roblox.implementMethod("Players", "GetPlayers", function(players: any)
		local list = {}
		for _, child in players:GetChildren() do
			if child:IsA("Player") then
				table.insert(list, child)
			end
		end
		return list
	end)
	roblox.implementMethod("Players", "GetPlayerByUserId", function(players: any, userId: number)
		for _, child in players:GetChildren() do
			if child:IsA("Player") and child.UserId == userId then
				return child
			end
		end
		return nil
	end)
	roblox.implementMethod("Player", "GetNetworkPing", function(player: any)
		return machineOf(player).Ping
	end)
	roblox.implementMethod("Player", "IsFriendsWithAsync", function(player: any, userId: number)
		wait(WEB_SECONDS)
		assert(player.UserId > 0 and userId > 0, "HTTP 400 (Bad Request)")
		local one, other = math.min(player.UserId, userId), math.max(player.UserId, userId)
		return current.Friends[`{one} {other}`] == true
	end)

	roblox.implementMethod("Player", "GetJoinData", function(player: any)
		assert(machineOf(player).Kind == "server", "GetJoinData was called on a client")
		return { ReferredByPlayerId = current._clients[player].Referrer }
	end)
	-- What has been told to the analytics of Roblox, in data.Events. Like the real one, it
	-- only takes it from the server of a published game.
	for method, names in
		{
			LogCustomEvent = { "Name", "Value", "Fields" },
			LogEconomyEvent = { "Flow", "Currency", "Amount", "Balance", "Type", "Item" },
			LogOnboardingFunnelStepEvent = { "Step", "Name" },
		}
	do
		roblox.implementMethod("AnalyticsService", method, function(service: any, player: any, ...: any)
			local machine = machineOf(service)
			assert(machine.Kind == "server" and not current.Studio, `{method} is only for a published game`)
			assert(typeof(player) == "Instance" and player.ClassName == "Player", `{method} needs a player`)
			assert(not current.Data.Broken.Analytics, "the analytics do not answer")
			local event: any = { Method = method, UserId = player.UserId }
			for index, name in names do
				event[name] = (select(index, ...))
			end
			table.insert(current.Data.Events, event)
		end)
	end

	roblox.implementMethod("SocialService", "CanSendGameInviteAsync", function(service: any, player: any)
		wait(WEB_SECONDS)
		assert(machineOf(service).Player == player, "a client can only ask about its own player")
		return machineOf(service).CanInvite
	end)
	roblox.implementMethod("SocialService", "PromptGameInvite", function(service: any, player: any)
		local client = machineOf(service)
		assert(client.Player == player, "a client can only ask its own player")
		client.Calls += 1
	end)

	roblox.implementProperty("MarketplaceService", "ProcessReceipt", function(service: any)
		return machineOf(service)._processReceipt
	end, function(service: any, callback: any)
		assert(machineOf(service).Kind == "server", "ProcessReceipt was set on a client")
		machineOf(service)._processReceipt = callback
	end)
	roblox.implementMethod(
		"MarketplaceService",
		"PromptProductPurchase",
		function(service: any, player: any, id: number)
			local client = machineOf(service)
			assert(client.Kind == "client" and client.Player == player, "a client can only ask its own player")
			assert(id > 0, "there is no product 0")
			table.insert(client.Prompts, id)
		end
	)
	roblox.implementMethod("MarketplaceService", "GetProductInfoAsync", function(_: any, id: number, kind: any)
		wait(WEB_SECONDS)
		assert(kind == roblox.Enum.InfoType.Product, "only the products are known")
		assert(id > 0, "there is no product 0")
		return { Name = `Product {id}`, PriceInRobux = id % 1000 }
	end)
	roblox.implementMethod("Workspace", "GetServerTimeNow", function()
		return current:Time()
	end)

	roblox.implementMethod("UserInputService", "GetMouseLocation", function(service: any)
		return machineOf(service).Mouse
	end)
	roblox.implementMethod("UserInputService", "GetImageForKeyCode", function(service: any, key: any)
		return if machineOf(service).HasKeyImages then `rbxasset://textures/ui/Controls/{key.Name}.png` else ""
	end)
	-- With a German keyboard: these two letters are in each other's place.
	roblox.implementMethod("UserInputService", "GetStringForKeyCode", function(_: any, key: any)
		return if key.Name == "Y" then "Z" elseif key.Name == "Z" then "Y" else key.Name
	end)
	roblox.implementMethod("UserInputService", "GetFocusedTextBox", function(service: any)
		return machineOf(service).Writing
	end)
	roblox.implementMethod("TextBox", "CaptureFocus", function(box: any)
		machineOf(box).Writing = box
	end)
	roblox.implementMethod("TextBox", "ReleaseFocus", function(box: any, submitted: boolean?)
		if machineOf(box).Writing == box then
			machineOf(box).Writing = nil
			signalOf(box, "FocusLost"):Fire(submitted == true)
		end
	end)

	-- The buttons of a gamepad, which only arrive as actions.
	roblox.implementMethod("InputAction", "GetState", function(action: any)
		local isStick = action.Type.Name == "Direction2D"
		return machineOf(action)._states[action] or (if isStick then roblox.Vector2.zero else false)
	end)
	roblox.implementMethod("StarterGui", "SetCoreGuiEnabled", function(service: any, kind: any, enabled: boolean)
		machineOf(service).CoreGui[kind.Name] = enabled
	end)
	roblox.implementMethod("StarterGui", "SetCore", function(service: any, name: string)
		-- The first attempts fail in Roblox too, until its own scripts have loaded.
		local client = machineOf(service)
		client.CoreCalls += 1
		assert(client.CoreCalls > 2, `SetCore: {name} has not been registered by the CoreScripts`)
	end)
	roblox.implementMethod("StarterGui", "GetCore", function(service: any, name: string)
		assert(name == "GetBlockedUserIds", `GetCore: {name} has not been registered by the CoreScripts`)
		return machineOf(service).Blocked
	end)
	roblox.implementMethod(
		"TweenService",
		"Create",
		function(_: any, instance: any, info: any, goals: { [string]: any })
			return {
				Play = function()
					local engine = current
					local tweens = engine._tweens[instance] or {}
					engine._tweens[instance] = tweens
					for property in goals do
						tweens[property] = goals -- any other one that was changing it stops
					end
					engine:Schedule(info.Time, function()
						for property, value in goals do
							if tweens[property] == goals then
								local ok, reason = pcall(function()
									instance[property] = value
								end)
								-- In Roblox, what has been destroyed can still be changed.
								assert(ok or string.find(tostring(reason), "destroyed", 1, true), reason)
							end
						end
					end)
				end,
			}
		end
	)

	roblox.implementMethod("Workspace", "BulkMoveTo", function(_: any, parts: { any }, places: { any }, mode: any)
		assert(#parts == #places, "BulkMoveTo needs as many CFrames as parts")
		assert(mode == roblox.Enum.BulkMoveMode.FireCFrameChanged)
		local seen = {}
		for index, part in parts do
			assert(not seen[part], "BulkMoveTo received the same part twice")
			seen[part] = true
			part.CFrame = places[index]
		end
	end)
	roblox.implementMethod("Camera", "ViewportPointToRay", function(camera: any, x: number, y: number)
		local screen = camera.ViewportSize
		local tangent = math.tan(math.rad(camera.FieldOfView) / 2)
		local right = (2 * x / screen.X - 1) * tangent * screen.X / screen.Y
		local up = (1 - 2 * y / screen.Y) * tangent
		local direction = camera.CFrame:VectorToWorldSpace(roblox.Vector3.new(right, up, -1))
		return roblox.Ray.new(camera.CFrame.Position, direction.Unit)
	end)
end
installHooks()

-- Scripts --------------------------------------------------------------------

local DATATYPES = {
	"CFrame",
	"Color3",
	"ColorSequence",
	"ColorSequenceKeypoint",
	"Enum",
	"Font",
	"Instance",
	"NumberRange",
	"NumberSequence",
	"NumberSequenceKeypoint",
	"Ray",
	"Rect",
	"UDim",
	"UDim2",
	"Vector2",
	"Vector3",
}

local function environmentFor(machine: any): { [string]: any }
	local function writer(kind: string)
		return function(...: any)
			local words = {}
			for index = 1, select("#", ...) do
				words[index] = tostring((select(index, ...)))
			end
			table.insert(machine.Output, { Kind = kind, Text = table.concat(words, " ") })
		end
	end

	local environment: { [string]: any } = {
		assert = assert,
		error = error,
		getmetatable = getmetatable,
		ipairs = ipairs,
		next = next,
		pairs = pairs,
		pcall = pcall,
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
		unpack = unpack,
		xpcall = xpcall,

		bit32 = bit32,
		buffer = buffer,
		coroutine = coroutine,
		debug = debug,
		math = math,
		string = string,
		table = table,
		utf8 = utf8,

		game = machine.Game,
		workspace = machine.Game:GetService("Workspace"),
		task = taskLibrary(),
		os = {
			clock = function()
				return current.Now
			end,
			time = function()
				return math.floor(current:Time())
			end,
		},
		print = writer("print"),
		warn = writer("warn"),
		Random = {
			new = function()
				local luck = branch(current._luck)
				return {
					NextNumber = function()
						return luck()
					end,
				}
			end,
		},
		TweenInfo = {
			new = function(seconds: number)
				return { Time = seconds }
			end,
		},
	}
	for _, name in DATATYPES do
		environment[name] = (roblox :: any)[name]
	end
	environment.require = function(target: any)
		return machine:_requireInstance(target)
	end
	return environment
end

-- Machines: one server or one client -----------------------------------------

local Machine = {}
Machine.__index = Machine

-- Changes the source of a configuration module in a copy of the place. A pattern has to be
-- found only once, except in the modes: there it can change all of them.
local function adjust(place: any, name: string, pattern: string, replacement: string)
	local module = place:GetService("ReplicatedStorage").Shared.Config[name]
	local source, changes = string.gsub(module.Source, pattern, replacement)
	local wanted = changes == 1 or (name == "Modes" and changes > 1)
	assert(wanted, `{pattern} was found {changes} times in Config.{name}`)
	module.Source = source
end

local function newMachine(kind: string, place: string)
	local machine = setmetatable({
		Kind = kind,
		Game = roblox.deserializePlace(place),
		Connected = true,
		Output = {}, -- { Kind = "print" | "warn", Text = string }
		Stall = 0, -- seconds that the next frame will be late
		Played = {}, -- by the name of each sound: how many times

		_modules = {},
		_closing = {}, -- what the server does when it closes
		_renderSteps = {},
		_observers = {},
		_inbox = {}, -- network events waiting for the next frame

		HasKeyImages = true, -- Roblox knows the gamepad that is connected
		Writing = nil, -- the text box where the player is
		_states = {}, -- of the actions of the gamepad that are not at rest
		_isMenuOpen = false, -- the one of Roblox
	}, Machine)
	current._machines[machine.Game] = machine
	for _, change in current._changes do
		adjust(machine.Game, table.unpack(change))
	end
	machine._environment = environmentFor(machine)
	return machine
end

function Machine._load(self: any, source: any): any
	local environment = table.clone(self._environment)
	environment.script = source
	return luau.load(source.Source, {
		debugName = source:GetFullName(),
		environment = environment,
		injectGlobals = false,
	})
end

-- The modules that ask something that only Roblox knows, and what they get here.
local DOUBLES: { [string]: any } = {
	["View.areaOf"] = function(gui: any): (any, any)
		local box = layout.box(gui)
		return roblox.Vector2.new(box.Left, box.Top), roblox.Vector2.new(box.Right - box.Left, box.Bottom - box.Top)
	end,
}

function Machine._requireInstance(self: any, target: any): any
	assert(typeof(target) == "Instance" and target.ClassName == "ModuleScript", "require needs a ModuleScript")
	local double = DOUBLES[`{target.Parent.Name}.{target.Name}`]
	if double then
		return double
	end
	local module = self._modules[target]
	if module == nil then
		module = { Loading = true }
		self._modules[target] = module
		local results = table.pack(self:_load(target)())
		assert(results.n == 1, `{target:GetFullName()} did not return exactly one value`)
		module.Value = results[1]
		module.Loading = false
	end
	assert(not module.Loading, `{target:GetFullName()} requires itself, directly or not`)
	return module.Value
end

-- Finds an instance of the project: "Shared/...", "Server/..." or "Client/...".
function Machine.Find(self: any, path: string): any
	local parts = string.split(path, "/")
	local instance: any
	if parts[1] == "Shared" then
		instance = self.Game:GetService("ReplicatedStorage")
	elseif parts[1] == "Server" then
		instance = self.Game:GetService("ServerScriptService")
	elseif self.Player then
		instance = self.Player:WaitForChild("PlayerScripts")
	else
		instance = self.Game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts")
	end
	for _, part in parts do
		instance = instance:WaitForChild(part)
	end
	return instance
end

-- Returns the module at `path`, shared with the scripts that run on this machine.
function Machine.Require(self: any, path: string): any
	return self:_requireInstance(self:Find(path))
end

function Machine._runScripts(self: any, container: any, className: string)
	for _, descendant in container:GetDescendants() do
		if descendant.ClassName == className then
			spawn(self:_load(descendant))
		end
	end
end

function Machine._frame(self: any, dt: number)
	local inbox = self._inbox
	self._inbox = {}
	for _, deliver in inbox do
		deliver()
	end
	if self.Kind == "server" then
		signalOf(self.Game:GetService("RunService"), "Heartbeat"):Fire(dt)
	else
		for _, gui in self.Player.PlayerGui:GetChildren() do
			local covers = gui.ScreenInsets == roblox.Enum.ScreenInsets.None
			gui.AbsolutePosition = roblox.Vector2.new(0, if covers then -TOP_BAR else 0)
			gui.AbsoluteSize = self.Camera.ViewportSize - (if covers then roblox.Vector2.zero else self.Notch)
		end
		self:_letGo()
		table.sort(self._renderSteps, function(a: any, b: any)
			return a.Priority < b.Priority
		end)
		for _, step in self._renderSteps do
			spawn(step.Callback, dt)
		end
	end
	for _, observer in self._observers do
		observer(dt)
	end
end

-- Runs `observer(dt)` at the end of every frame of this machine, to take measurements.
function Machine.OnFrame(self: any, observer: (dt: number) -> ())
	table.insert(self._observers, observer)
end

function Machine._startFrames(self: any, seconds: number)
	local last = current.Now
	local function frame()
		if self.Connected then
			local now = current.Now
			self:_frame(now - last)
			last = now
			current:Schedule(seconds + self.Stall, frame)
			self.Stall = 0
		end
	end
	current:Schedule(seconds * current:Random(), frame)
end

-- Input (clients only).

-- Presses a key or a mouse button. Returns the function that releases it.
function Machine.Hold(self: any, key: any, processed: boolean?): () -> ()
	local service = self.Game:GetService("UserInputService")
	local input = roblox.Instance.new("InputObject")
	if key.EnumType == roblox.Enum.KeyCode then
		input.KeyCode = key
		input.UserInputType = roblox.Enum.UserInputType.Keyboard
	else
		input.UserInputType = key
	end
	signalOf(service, "InputBegan"):Fire(input, processed == true)
	return function()
		signalOf(service, "InputEnded"):Fire(input, processed == true)
	end
end

function Machine.Press(self: any, key: any)
	self:Hold(key)()
end

-- Presses a button of the interface, if it is there and nothing covers it.
function Machine.Click(_self: any, button: any)
	assert(button:IsA("GuiButton"), `{button:GetFullName()} is not a button`)
	local instance = button
	while instance:IsA("GuiObject") do
		assert(instance.Visible, `{instance:GetFullName()} is hidden, so it cannot be pressed`)
		instance = instance.Parent
	end
	local reached = layout.reached(instance, button)
	if reached ~= button then
		error(`{button:GetFullName()} cannot be pressed: {reached and reached:GetFullName()} is over it`)
	end
	signalOf(button, "Activated"):Fire()
end

-- Tells an action what its button or its stick is doing.
function Machine._setAction(self: any, action: any, state: any)
	local before = self._states[action]
	if before == state then
		return
	end
	self._states[action] = state
	if action.Type.Name == "Bool" then
		signalOf(action, if state then "Pressed" else "Released"):Fire()
	end
	signalOf(action, "StateChanged"):Fire(action:GetState())
end

-- A context that has been turned off lets everything go.
function Machine._letGo(self: any)
	for action in table.clone(self._states) do
		if not action.Parent.Enabled then
			self:_setAction(action, nil)
		end
	end
end

-- A button or a stick of the gamepad. Each context of the game gets it in order of priority,
-- until one of them keeps it; the menu of Roblox goes before all of them.
function Machine._tellPad(self: any, key: any, state: any)
	if self._isMenuOpen then
		return
	end
	local contexts = {}
	for _, instance in self.Game:GetService("ReplicatedStorage"):GetChildren() do
		if instance.ClassName == "InputContext" and instance.Enabled then
			table.insert(contexts, instance)
		end
	end
	table.sort(contexts, function(a: any, b: any)
		return a.Priority > b.Priority
	end)
	for _, context in contexts do
		local isKept = false
		for _, action in context:GetChildren() do
			local binding = action:FindFirstChildOfClass("InputBinding")
			if binding.KeyCode == key then
				self:_setAction(action, state)
				isKept = context.Sink
			end
		end
		if isKept then
			return
		end
	end
end

-- Presses a button of the gamepad: "ButtonA". Returns the function that releases it.
function Machine.HoldPad(self: any, name: string): () -> ()
	local key = roblox.Enum.KeyCode[name]
	self:_tellPad(key, true)
	return function()
		self:_tellPad(key, nil)
	end
end

function Machine.PressPad(self: any, name: string)
	self:HoldPad(name)()
end

-- Moves the left stick (1) or the right one (2). As in Roblox, up is positive.
function Machine.MoveStick(self: any, stick: number, x: number, y: number)
	local isAtRest = x == 0 and y == 0
	self:_tellPad(roblox.Enum.KeyCode[`Thumbstick{stick}`], if isAtRest then nil else roblox.Vector2.new(x, y))
end

-- Opens or closes the menu of Roblox.
function Machine.SetRobloxMenu(self: any, isOpen: boolean)
	self._isMenuOpen = isOpen
	signalOf(self.Game:GetService("GuiService"), if isOpen then "MenuOpened" else "MenuClosed"):Fire()
end

-- Scrolls a frame down to `y`, or as far as it goes. Returns where it has stopped. In the
-- pixels of the interface.
function Machine.Scroll(self: any, frame: any, y: number): number
	assert(frame:IsA("ScrollingFrame"), `{frame:GetFullName()} cannot be scrolled`)
	local box = layout.find(layout.of(self.Player.PlayerGui.Hud), frame)
	local last = frame.CanvasSize.Y.Offset - (box.Bottom - box.Top) / box.Scale
	local place = math.max(math.min(y, last), 0)
	frame.CanvasPosition = roblox.Vector2.new(0, if layout.CanvasInScreenPixels then place * box.Scale else place)
	signalOf(frame, "CanvasPosition changed"):Fire()
	return place
end

-- Writes something in a text box, and accepts it.
function Machine.Type(self: any, box: any, text: string)
	assert(box:IsA("TextBox"), `{box:GetFullName()} is not a text box`)
	box.Text = text
	self.Writing = nil
	signalOf(box, "FocusLost"):Fire(true)
end

-- Puts a finger on a button. Returns the function that lifts it.
function Machine.HoldButton(self: any, button: any): () -> ()
	local input = roblox.Instance.new("InputObject")
	input.UserInputType = roblox.Enum.UserInputType.Touch
	signalOf(button, "InputBegan"):Fire(input)
	return function()
		signalOf(self.Game:GetService("UserInputService"), "InputEnded"):Fire(input, true)
	end
end

-- Returns a finger with Move and Lift.
function Machine.Touch(self: any, x: number, y: number, processed: boolean?)
	local service = self.Game:GetService("UserInputService")
	local input = roblox.Instance.new("InputObject")
	input.UserInputType = roblox.Enum.UserInputType.Touch
	input.Position = roblox.Vector3.new(x, y, 0)
	signalOf(service, "TouchStarted"):Fire(input, processed == true)
	return {
		Move = function(_: any, newX: number, newY: number)
			input.Position = roblox.Vector3.new(newX, newY, 0)
			signalOf(service, "TouchMoved"):Fire(input, processed == true)
		end,
		Lift = function()
			signalOf(service, "TouchEnded"):Fire(input, processed == true)
		end,
	}
end

-- What the player uses: "KeyboardAndMouse", "Touch" or "Gamepad".
function Machine.SetDevice(self: any, name: string)
	local service = self.Game:GetService("UserInputService")
	service.PreferredInput = roblox.Enum.PreferredInput[name]
	signalOf(service, "PreferredInput changed"):Fire()
end

function Machine.SetTouch(self: any, touch: boolean)
	self:SetDevice(if touch then "Touch" else "KeyboardAndMouse")
end

-- The engine -----------------------------------------------------------------

export type Options = {
	Seed: number?,
	Date: number?, -- when it starts, in seconds since 1970
	Friends: { string }?, -- pairs of users, such as "1 2": the lowest number goes first
	Studio: boolean?,
	Private: boolean?, -- true: a server that somebody pays for
	Pellets: number?, -- instead of the ones in the configuration
	Hazards: boolean?, -- false: without crystals nor whirlpools
	Wild: boolean?, -- false: without wild cells
	Data: any?, -- what is saved; see newData
	Changes: { { string } }?, -- of the configuration: module, pattern and replacement
}

function Engine.new(options: Options?): any
	local settings = options or {} :: Options
	placeContents = placeContents or fs.readFile(Engine.PlaceFile)
	local changes = table.clone(settings.Changes or {})
	if settings.Pellets then
		table.insert(changes, { "Food", "Count = %d+", `Count = {settings.Pellets}` })
	end
	if settings.Hazards == false then
		table.insert(changes, { "Modes", "Crystals = %d+", "Crystals = 0" })
		table.insert(changes, { "Modes", "Whirlpools = %d+", "Whirlpools = 0" })
	end
	if settings.Wild == false then
		table.insert(changes, { "Bots", "Enabled = true", "Enabled = false" })
	end
	local self = setmetatable({
		Now = 0,
		Date = settings.Date or Engine.DATE,
		Friends = {},
		Studio = settings.Studio ~= false,
		Private = settings.Private == true,
		Errors = {}, -- uncaught errors of any script
		Server = nil :: any,
		Clients = {},
		Data = settings.Data or Engine.newData(),
		_place = placeContents,
		_changes = changes,
		_luck = newLuck(settings.Seed or 1),
		_queue = {}, -- pending callbacks, the next one last
		_signals = {},
		_machines = {},
		_clients = {},
		_tweens = {}, -- by instance and property: the goals of the last one
	}, Engine)
	for _, pair in settings.Friends or {} do
		self.Friends[pair] = true
	end
	current = self
	return self
end

-- What day and time it is, in seconds since 1970.
function Engine.Time(self: any): number
	return self.Date + self.Now
end

function Engine.Random(self: any): number
	return self._luck()
end

function Engine.Schedule(self: any, delay: number, callback: () -> ())
	local due = self.Now + delay
	local queue = self._queue
	local index = #queue + 1
	while index > 1 and queue[index - 1].Due <= due do
		index -= 1
	end
	table.insert(queue, index, { Due = due, Callback = callback })
end

-- Simulates the given time.
function Engine.Run(self: any, seconds: number)
	local finish = self.Now + seconds
	local queue = self._queue
	while #queue > 0 and queue[#queue].Due <= finish do
		local event = table.remove(queue)
		self.Now = event.Due
		event.Callback()
	end
	self.Now = finish
end

-- Sends a remote call over the connection of `client`.
function Engine._send(
	self: any,
	client: any,
	target: any,
	reliable: boolean,
	remoteName: string,
	event: string,
	sender: any,
	...: any
)
	local arguments = table.pack(...)
	local bytes = 0
	for index = 1, arguments.n do
		arguments[index] = transfer(arguments[index])
		if typeof(arguments[index]) == "buffer" then
			bytes += buffer.len(arguments[index])
		end
	end
	assert(reliable or bytes <= UNRELIABLE_LIMIT, `{remoteName}: an unreliable packet of {bytes} bytes is too large`)

	local traffic = client.Traffic[event]
	traffic.Packets += 1
	traffic.Bytes += bytes

	local arrival = self.Now + client.Ping / 2 + client.Jitter * client._luck()
	local lost = client._luck() < client.Loss
	if reliable then
		-- Lost packets are sent again, and nothing overtakes them.
		if lost then
			arrival += client.Ping
		end
		arrival = math.max(arrival, traffic.LastArrival)
		traffic.LastArrival = arrival
	elseif lost then
		return
	end

	self:Schedule(arrival - self.Now, function()
		table.insert(target._inbox, function()
			local remotes = target.Game:GetService("ReplicatedStorage").Shared.Remotes
			local remote = remotes:FindFirstChild(remoteName)
			if remote == nil or not client.Connected then
				return
			end
			if sender then
				signalOf(remote, event):Fire(sender, table.unpack(arguments, 1, arguments.n))
			else
				signalOf(remote, event):Fire(table.unpack(arguments, 1, arguments.n))
			end
		end)
	end)
end

function Engine.StartServer(self: any): any
	local server = newMachine("server", self._place)
	self.Server = server
	-- It is not replicated: a client that asks for it gets an error.
	server.Game.PrivateServerId = if self.Private then "0123-abcd" else ""
	server:_runScripts(server.Game:GetService("ServerScriptService"), "Script")
	server:_startFrames(SERVER_FRAME)
	return server
end

-- A machine with every module of the project but nothing running, for unit tests.
function Engine.Sandbox(self: any): any
	return newMachine("server", self._place)
end

export type ClientOptions = {
	Name: string?,
	Ping: number?, -- round trip, in seconds
	Jitter: number?, -- largest extra delay per packet, in seconds
	Loss: number?, -- fraction of packets lost
	Fps: number?,
	Screen: any?, -- Vector2
	Notch: any?, -- Vector2: pixels of the screen where interface cannot be placed
	Touch: boolean?,
	Gamepad: boolean?,
	Television: boolean?,
	Locale: string?, -- for the games
	MenuLocale: string?, -- for the menus of Roblox; the same if nothing is said
	UserId: number?, -- to come back as somebody who was here before
	Party: string?, -- of Roblox
	Follows: number?, -- the user whom they have joined
	Referrer: number?, -- the user who invited them
	Blocked: { number }?, -- users
	CanInvite: boolean?, -- false: Roblox does not let them send invitations
}

function Engine._newPlayer(_self: any, machine: any, name: string, userId: number): any
	local player = roblox.Instance.new("Player")
	player.Name = name
	player.DisplayName = name
	player.UserId = userId
	player.Parent = machine.Game:GetService("Players")
	return player
end

-- What happens to a player of the server arrives at another client a little later.
function Engine._replicate(self: any, client: any, change: () -> ())
	self:Schedule(client.Ping / 2, function()
		if client.Connected then
			change()
		end
	end)
end

function Engine._showPlayer(self: any, client: any, name: string, userId: number)
	self:_replicate(client, function()
		local other = self:_newPlayer(client, name, userId)
		signalOf(other.Parent, "PlayerAdded"):Fire(other)
	end)
end

-- Puts the player of a client in a party of Roblox; "" is none.
function Engine.SetParty(self: any, client: any, party: string)
	client.ServerPlayer.PartyId = party
	signalOf(client.ServerPlayer, "PartyId changed"):Fire()
end

function Engine.Join(self: any, options: ClientOptions?): any
	local settings = options or {} :: ClientOptions
	local userId = settings.UserId or #self.Clients + 1
	local name = settings.Name or `Player{userId}`
	local screen = settings.Screen or roblox.Vector2.new(1920, 1080)

	local client = newMachine("client", self._place)
	client.Ping = settings.Ping or 0.06
	client.Jitter = settings.Jitter or 0
	client.Loss = settings.Loss or 0
	client.Mouse = screen / 2
	client.Notch = settings.Notch or roblox.Vector2.zero
	client.CoreCalls = 0
	client.CoreGui = {} -- what the game has said about each part of the interface of Roblox
	client.Prompts = {} -- products that the player has been asked to pay
	client.Calls = 0 -- how many times the window to invite friends has been opened
	client.Referrer = settings.Referrer
	client.CanInvite = settings.CanInvite ~= false
	client.Blocked = settings.Blocked or {}
	-- Of its own, because the server does not always go through its players in the same order.
	client._luck = branch(self._luck)
	client.Traffic = {
		OnServerEvent = { Packets = 0, Bytes = 0, LastArrival = 0 },
		OnClientEvent = { Packets = 0, Bytes = 0, LastArrival = 0 },
	}
	table.insert(self.Clients, client)

	local game = client.Game
	game:GetService("ServerScriptService"):ClearAllChildren() -- never sent to clients
	local player = self:_newPlayer(client, name, userId)
	game:GetService("Players").LocalPlayer = player
	client.Player = player
	roblox.Instance.new("PlayerGui").Parent = player
	local scripts = roblox.Instance.new("PlayerScripts")
	scripts.Parent = player
	for _, child in game:GetService("StarterPlayer"):WaitForChild("StarterPlayerScripts"):GetChildren() do
		child:Clone().Parent = scripts
	end
	local camera = roblox.Instance.new("Camera")
	camera.ViewportSize = screen
	camera.Parent = game:GetService("Workspace")
	game:GetService("Workspace").CurrentCamera = camera
	client.Camera = camera
	player.LocaleId = settings.Locale or "en-us"
	game:GetService("LocalizationService").RobloxLocaleId = settings.MenuLocale or player.LocaleId
	client:SetDevice(if settings.Gamepad then "Gamepad" elseif settings.Touch then "Touch" else "KeyboardAndMouse")
	local kind = if settings.Television then "Large" elseif settings.Touch then "Small" else "Medium"
	game:GetService("GuiService").ViewportDisplaySize = roblox.Enum.DisplaySize[kind]

	for _, other in self._clients do
		self:_showPlayer(client, other.Player.Name, other.Player.UserId)
		self:_showPlayer(other, name, userId)
	end
	client.ServerPlayer = self:_newPlayer(self.Server, name, userId)
	self._clients[client.ServerPlayer] = client
	-- These two are not replicated: a client that asks for them gets an error.
	client.ServerPlayer.PartyId = settings.Party or ""
	client.ServerPlayer.FollowUserId = settings.Follows or 0
	signalOf(self.Server.Game:GetService("Players"), "PlayerAdded"):Fire(client.ServerPlayer)

	client:_runScripts(scripts, "LocalScript")
	client:_startFrames(1 / (settings.Fps or 60))
	return client
end

-- Pays for a product, as when the player accepts the prompt. Roblox tells the server until
-- it answers that it has been granted, also after the player has left and come back.
-- Returns what is known about the purchase: `Granted` and how many times it was told.
function Engine.Pay(self: any, client: any, product: number, purchase: string?): any
	self._purchases = (self._purchases or 0) + 1
	local receipt = {
		PurchaseId = purchase or `purchase-{self._purchases}`,
		PlayerId = client.Player.UserId,
		ProductId = product,
		CurrencySpent = product % 1000,
		CurrencyType = roblox.Enum.CurrencyType.Robux,
		PlaceIdWherePurchased = 1,
	}
	local state = { Granted = false, Told = 0 }
	local function tell()
		local process = self.Server._processReceipt
		if process and self.Server.Connected then
			state.Told += 1
			state.Granted = process(receipt) == roblox.Enum.ProductPurchaseDecision.PurchaseGranted
		end
		if not state.Granted then
			self:Schedule(RECEIPT_SECONDS, function()
				spawn(tell)
			end)
		end
	end
	spawn(tell)
	return state
end

-- Closes the server as Roblox does: it can finish what it has to do and then stops, with
-- everybody out. Nobody says whether they leave before or after that: with `theyStay`, it is
-- after. Returns whether it finished in time.
function Engine.Close(self: any, theyStay: boolean?): boolean
	local server, pending = self.Server, 0
	for _, callback in server._closing do
		pending += 1
		spawn(function()
			callback()
			pending -= 1
		end)
	end
	for _, client in self.Clients do
		if client.Connected and not theyStay then
			self:Leave(client)
		end
	end
	local deadline = self.Now + CLOSE_SECONDS
	while pending > 0 and self.Now < deadline do
		self:Run(0.1)
	end
	server.Connected = false
	return pending == 0
end

function Engine.Leave(self: any, client: any)
	signalOf(self.Server.Game:GetService("Players"), "PlayerRemoving"):Fire(client.ServerPlayer)
	client.ServerPlayer.Parent = nil
	client.Connected = false
	self._clients[client.ServerPlayer] = nil
	for _, other in self._clients do
		self:_replicate(other, function()
			local players = other.Game:GetService("Players")
			local player = players:GetPlayerByUserId(client.Player.UserId)
			signalOf(players, "PlayerRemoving"):Fire(player)
			player.Parent = nil
		end)
	end
end

return Engine
