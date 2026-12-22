--[[
	play
	Helpers for the specs that run the whole game: start it, control players and measure
	what happens.
]]

local roblox = require("@lune/roblox")

local Engine = require("./Engine")
local check = require("./check")

local KeyCode = roblox.Enum.KeyCode
local Vector2 = roblox.Vector2

local play = {}

-- Fails if any script raised an error or wrote a warning.
function play.quiet(engine: any)
	check.equal(table.concat(engine.Errors, "\n"), "", "script errors")
	local machines = table.clone(engine.Clients)
	table.insert(machines, engine.Server)
	for _, machine in machines do
		for _, line in machine.Output do
			check.that(line.Kind ~= "warn", `warning on the {machine.Kind}: {line.Text}`)
		end
	end
end

function play.start(options: any, clients: { any }): (any, any, ...any)
	local engine = Engine.new(options)
	local server = engine:StartServer()
	local joined = {}
	for index, settings in clients do
		joined[index] = engine:Join(settings)
	end
	engine:Run(1)
	return engine, server, table.unpack(joined)
end

function play.world(client: any): any
	return client:Require("Client/Controllers/WorldController")
end

function play.serverWorld(server: any): any
	return server:Require("Server/Services/SimulationService").World
end

-- Waits until `ready` is true for all the clients; on a bad connection it takes a while.
local function waitFor(engine: any, clients: { any }, ready: (client: any) -> boolean)
	for _, client in clients do
		local deadline = engine.Now + 10
		while not ready(client) do
			check.that(engine.Now < deadline, `{client.Player.Name} could not join`)
			engine:Run(0.1)
		end
	end
end

-- Presses play and leaves a second for the cells to appear.
function play.join(engine: any, ...: any)
	local clients = { ... }
	waitFor(engine, clients, function(client: any): boolean
		return play.world(client).Joined
	end)
	for _, client in clients do
		client:Press(KeyCode.Space)
	end
	engine:Run(1)
	waitFor(engine, clients, function(client: any): boolean
		return play.world(client).Own ~= nil
	end)
end

-- Puts the cursor `distance` pixels away from the centre of the screen.
function play.point(client: any, degrees: number, distance: number?)
	local angle, far = math.rad(degrees), distance or 400
	client.Mouse = client.Camera.ViewportSize / 2 + Vector2.new(math.cos(angle) * far, math.sin(angle) * far)
end

-- Turns the cursor around the cell, `speed` degrees per second. Returns a function that
-- stops the cell.
function play.steerInCircles(client: any, speed: number): () -> ()
	local degrees, active = 0, true
	client:OnFrame(function(dt: number)
		if active then
			degrees += speed * dt
			play.point(client, degrees)
		end
	end)
	return function()
		active = false
		client.Mouse = client.Camera.ViewportSize / 2
	end
end

-- Goes to the closest pellet that this client can see, one after another. Returns a
-- function that stops the cell.
function play.hunt(client: any): () -> ()
	local controller = play.world(client)
	local field = client:Require("Client/Controllers/FoodController").Field
	local found, active = {}, true
	client:OnFrame(function()
		local own = controller.Own
		if not active or own == nil then
			return
		end
		local closest, targetX, targetZ = math.huge, 0, 0
		for index = 1, field:Find(own.X, own.Z, own.Radius + 60, found) do
			local x, z = field.X[found[index]], field.Z[found[index]]
			local distance = (x - own.X) ^ 2 + (z - own.Z) ^ 2
			if distance < closest then
				closest, targetX, targetZ = distance, x, z
			end
		end
		play.point(client, math.deg(math.atan2(targetZ - own.Z, targetX - own.X)))
	end)
	return function()
		active = false
		client.Mouse = client.Camera.ViewportSize / 2
	end
end

-- Remembers where the server had each cell on every tick.
function play.recordServer(server: any): { [number]: { [number]: any } }
	local history = {}
	local state = play.serverWorld(server)
	server:OnFrame(function()
		local cells = {}
		for _, cell in state.Cells do
			cells[cell.Id] = { X = cell.X, Z = cell.Z }
		end
		history[state.Tick] = cells
	end)
	return history
end

-- Measures, for one client, how far its own cell is from the server's version of the same
-- tick, and how evenly every cell moves on screen.
function play.measure(client: any, history: any, topSpeed: number): any
	local controller = play.world(client)
	local result = { Predicted = {}, WorstOwnSpeed = 0, WorstOtherSpeed = 0, Frames = 0 }
	local last: { [any]: any } = {}
	client:OnFrame(function(dt: number)
		result.Frames += 1
		for _, cell in controller.Cells do
			local before = last[cell]
			if before then
				local speed = math.sqrt((cell.X - before.X) ^ 2 + (cell.Z - before.Z) ^ 2) / dt / topSpeed
				local key = if cell.IsOwn then "WorstOwnSpeed" else "WorstOtherSpeed"
				result[key] = math.max(result[key], speed)
			end
			last[cell] = { X = cell.X, Z = cell.Z }
		end
		local own, prediction = controller.Own, controller.Prediction
		if own then
			local x, z = prediction:Newest()
			table.insert(result.Predicted, { Tick = prediction:Tick(), Id = own.Id, X = x, Z = z })
		end
	end)
	-- Average and worst distance to the server, once it has simulated the same ticks.
	function result.Error(): (number, number)
		local total, worst, count = 0, 0, 0
		for _, sample in result.Predicted do
			local actual = history[sample.Tick] and history[sample.Tick][sample.Id]
			if actual then
				local distance = math.sqrt((sample.X - actual.X) ^ 2 + (sample.Z - actual.Z) ^ 2)
				total += distance
				worst = math.max(worst, distance)
				count += 1
			end
		end
		return total / count, worst
	end
	return result
end

return play
