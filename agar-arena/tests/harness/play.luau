--[[
	play
	Helpers for the specs that run the whole game: start it, control players, put cells
	where a spec needs them and measure what happens.

	Unless a spec asks for them, there are no wild cells and no dangers, and whoever comes for
	the first time sees the menu, like everybody else.
]]

local roblox = require("@lune/roblox")

local Engine = require("./Engine")
local check = require("./check")

local Vector2 = roblox.Vector2
local PARKED = 2000 -- beyond this x there is nothing to see
local THICKNESS = 0.05 -- of every part of the game

local play = {
	TOP_SPEED = 42, -- of a new cell, in studs per second
	WEEK = 2976, -- the one of Engine.DATE, as in Calendar
}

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

-- Fails unless a warning with these words was written, and forgets every warning.
function play.warned(machine: any, words: string)
	local found = false
	for index = #machine.Output, 1, -1 do
		local line = machine.Output[index]
		if line.Kind == "warn" then
			found = found or string.find(line.Text, words, 1, true) ~= nil
			table.remove(machine.Output, index)
		end
	end
	check.that(found, `no warning about "{words}"`)
end

function play.start(options: any, clients: { any }): (any, any, ...any)
	local settings = table.clone(options)
	settings.Wild = settings.Wild or false
	settings.Hazards = settings.Hazards or false
	if not settings.PlaysAtOnce then
		settings.Changes = table.clone(settings.Changes or {})
		table.insert(settings.Changes, { "Guide", "PlaysAtOnce = true", "PlaysAtOnce = false" })
	end
	local engine = Engine.new(settings)
	local server = engine:StartServer()
	local joined = {}
	for index, client in clients do
		joined[index] = engine:Join(client)
	end
	engine:Run(1)
	return engine, server, table.unpack(joined)
end

-- Where things are --------------------------------------------------------------

function play.world(client: any): any
	return client:Require("Client/Controllers/WorldController")
end

-- One of the cells of the player of a client, as they see it.
function play.own(client: any): any
	local _, cell = next(play.world(client).OwnCells)
	return cell
end

-- One of the arenas of the server, by its position in Config.Modes; the first one if
-- nothing is said.
function play.arena(server: any, index: number?): any
	return server:Require("Server/Services/SimulationService").Arenas[index or 1]
end

function play.serverWorld(server: any, index: number?): any
	return play.arena(server, index).World
end

-- The canvas with the whole interface of a client.
function play.canvas(client: any): any
	return client.Player.PlayerGui.Hud.Canvas
end

-- The names of the pieces of the interface that are on the screen of a client.
function play.shown(client: any): { [string]: boolean }
	local names = {}
	for _, child in play.canvas(client):GetChildren() do
		if child:IsA("GuiObject") and child.Visible then
			names[child.Name] = true
		end
	end
	return names
end

-- Opens a window from the menu. Returns it.
function play.open(engine: any, client: any, name: string): any
	client:Click(play.canvas(client).Menu[name])
	engine:Run(0.6)
	return play.canvas(client)[name]
end

-- The number that a text of the interface shows: "5,000" is 5000.
function play.number(text: string): number
	return tonumber((string.gsub(text, "%D", ""))) or error(`"{text}" is not a number`)
end

-- Waits until just after the server has decided who wears the crown: it will not change
-- during the next second.
function play.afterRanking(engine: any, server: any)
	repeat
		engine:Run(1 / 60)
	until play.serverWorld(server).Tick % 30 == 1
end

-- Fills a data store: the one of the published game and the one of Studio, which are not the
-- same (see Stores), so that it serves for a server of any of the two kinds.
function play.fill(data: any, name: string, values: any)
	data.Stores[name], data.Stores[`{name}/Studio`] = values, values
end

-- Writes the list of a week of the cup: the points of each user. `week` is 0 for the one of
-- Engine.DATE, -1 for the one before it... See CupService.
function play.fillCup(data: any, week: number, points: { [number]: number })
	local period = play.WEEK + week
	local list = {}
	for userId, each in points do
		list[tostring(userId)] = period * 1e7 + each
	end
	play.fill(data, `Cup1_{period % 5 + 1}`, list)
end

-- What a data store has about a player who has been here before.
function play.savedData(userId: number, progress: any): any
	local data = Engine.newData()
	play.fill(data, "Progress1", { [`player_{userId}`] = progress })
	return data
end

-- The folder with the parts of the biggest cell of a player, as a client draws it.
function play.view(client: any, name: string): any
	local biggest, best = nil, 0
	for _, container in client.Game:GetService("Workspace").Cells:GetChildren() do
		local membrane = container:FindFirstChild("Membrane")
		if container.Name == `Cell {name}` and membrane and membrane.CFrame.Position.X < PARKED then
			if membrane.Size.Y > best then
				biggest, best = container, membrane.Size.Y
			end
		end
	end
	return biggest
end

-- The parts inside `container` with this name, or all of them, that are on screen now.
-- The ones that are not being used wait far away from the arena.
function play.drawn(container: any, name: string?): { any }
	local parts = {}
	for _, part in container:GetDescendants() do
		if part:IsA("BasePart") and (name == nil or part.Name == name) then
			-- Written like this, a part whose place is not a number counts as one that is seen.
			if not (part.CFrame.Position.X >= PARKED) then
				table.insert(parts, part)
			end
		end
	end
	return parts
end

-- The place of the playing surface where the camera shows a flat part, and how much bigger
-- it looks because of its height.
function play.seen(client: any, part: any): (number, number, number)
	local eye, place = client.Camera.CFrame.Position, part.CFrame.Position
	local floor = client:Require("Shared/Config").Arena.FloorY
	local scale = (eye.Y - floor) / (eye.Y - place.Y - THICKNESS / 2)
	return eye.X + (place.X - eye.X) * scale, eye.Z + (place.Z - eye.Z) * scale, scale
end

-- What the server knows about the player of a client: who they are and their cells.
function play.contender(server: any, client: any): any
	for _, contender in server:Require("Server/Services/RosterService").Contenders do
		if contender.UserId == client.Player.UserId then
			return contender
		end
	end
	return nil
end

function play.colony(server: any, client: any): any
	local contender = play.contender(server, client)
	return if contender then play.serverWorld(server, contender.Arena).Colonies[contender.Owner] else nil
end

-- Changes some of what a player wears, by position in the list of each kind.
function play.wear(server: any, client: any, changes: { [string]: number })
	local contender = play.contender(server, client)
	local outfit = table.clone(contender.Outfit)
	for kind, index in changes do
		outfit[kind] = index
	end
	server:Require("Server/Services/RosterService"):SetOutfit(contender, outfit)
end

-- The colour that stands for the player of `client` on the screen of `viewer`.
function play.tint(server: any, viewer: any, client: any): any
	return viewer:Require("Client/View/Wear").tint(play.contender(server, client))
end

-- Mass of a player for the server, or 0 when they have no cells.
function play.mass(server: any, client: any): number
	local colony = play.colony(server, client)
	return if colony then colony.Mass else 0
end

function play.count(list: { [any]: any }): number
	local count = 0
	for _ in list do
		count += 1
	end
	return count
end

-- An arena without the rest of the server, with the rules of a mode or of the first one.
function play.newWorld(machine: any, random: () -> number, mode: number?): any
	local ground = machine:Require("Shared/Simulation/Ground").new(mode or 1)
	return machine:Require("Server/World/ArenaWorld").new(ground, random)
end

-- The position of a mode in Config.Modes.
function play.modeOf(machine: any, id: string): number
	for index, mode in machine:Require("Shared/Config").Modes do
		if mode.Id == id then
			return index
		end
	end
	error(`there is no mode {id}`)
end

-- Replaces the cells of a colony of `world` with others, without protection. Each one is
-- { x, z, mass, tick from which it can join the others }.
function play.arrange(machine: any, world: any, colony: any, ...: { number })
	local Body = machine:Require("Shared/Simulation/Body")
	table.clear(colony.Pieces)
	for index, place in { ... } do
		Body.add(colony, place[1], place[2], place[3], place[4] or world.Tick + 1e6)
		if index == 1 then
			colony.Intent = { X = place[1], Z = place[2], Actions = 0 }
		end
	end
	colony.ShieldTick = 0
	world:_gather()
end

-- A new colony of `world` with these cells; see arrange.
function play.add(machine: any, world: any, owner: number, ...: { number }): any
	local colony = world:AddColony(owner, machine:Require("Shared/Config").Cell.StartMass)
	play.arrange(machine, world, colony, ...)
	return colony
end

-- The events of one kind since the last call; the others are forgotten.
function play.take(world: any, kind: string): { any }
	local events = {}
	for _, event in world:TakeEvents() do
		if event.Kind == kind then
			table.insert(events, event)
		end
	end
	return events
end

-- The same for the player of a client, in the middle of a game.
function play.put(server: any, client: any, ...: { number })
	local colony = play.colony(server, client)
	check.that(colony, `{client.Player.Name} is not playing`)
	play.arrange(server, play.serverWorld(server, play.contender(server, client).Arena), colony, ...)
end

-- Moves the first cell of a player, without giving it a new id.
function play.move(server: any, client: any, x: number, z: number)
	local piece = play.colony(server, client).Pieces[1]
	piece.X, piece.Z = x, z
end

-- Playing -----------------------------------------------------------------------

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

-- Closes whatever a client has just received, such as the welcome.
function play.dismiss(engine: any, client: any)
	local reward = play.canvas(client).Reward
	while reward.Visible do
		if reward.Stage.Continue.Visible then
			client:Click(reward.Stage.Continue)
		end
		engine:Run(0.1)
	end
end

-- Presses the button to play, in the menu or in the summary of the last life, and waits
-- for the cells to appear. They stay still until a spec moves the cursor.
function play.join(engine: any, ...: any)
	local clients = { ... }
	waitFor(engine, clients, function(client: any): boolean
		return play.canvas(client).Menu.Visible or play.canvas(client).Summary.Visible
	end)
	for _, client in clients do
		play.dismiss(engine, client)
	end
	for _, client in clients do
		-- On a bad connection something can have arrived meanwhile.
		play.dismiss(engine, client)
		local canvas = play.canvas(client)
		client:Click(if canvas.Menu.Visible then canvas.Menu.Play else canvas.Summary.PlayAgain)
	end
	engine:Run(1)
	waitFor(engine, clients, function(client: any): boolean
		return play.world(client).Playing
	end)
	for _, client in clients do
		if client.Resting == nil then
			play.stop(client)
		end
	end
end

-- Puts the cursor `distance` pixels away from the centre of the screen.
function play.point(client: any, degrees: number, distance: number?)
	client.Resting = false
	local angle, far = math.rad(degrees), distance or 400
	client.Mouse = client.Camera.ViewportSize / 2 + Vector2.new(math.cos(angle) * far, math.sin(angle) * far)
end

local function lookAt(client: any, x: number, z: number)
	local camera = client.Camera
	local eye, screen = camera.CFrame.Position, camera.ViewportSize
	local FLOOR = client:Require("Shared/Config").Arena.FloorY
	local pixels = screen.Y / (2 * (eye.Y - FLOOR) * math.tan(math.rad(camera.FieldOfView) / 2))
	client.Mouse = screen / 2 + Vector2.new((x - eye.X) * pixels, (z - eye.Z) * pixels)
end

-- Points at a place of the arena.
function play.aim(client: any, x: number, z: number)
	client.Resting = false
	lookAt(client, x, z)
end

-- Keeps the cursor on the cells, so that they stay where they are even while the camera is
-- still coming to them.
function play.stop(client: any)
	if not client.CanRest then
		client.CanRest = true
		client:OnFrame(function()
			local x, z, count = 0, 0, 0
			for _, cell in play.world(client).OwnCells do
				x, z, count = x + cell.X, z + cell.Z, count + 1
			end
			if client.Resting and count > 0 then
				lookAt(client, x / count, z / count)
			end
		end)
	end
	client.Resting = true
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
		play.stop(client)
	end
end

-- Goes to the closest pellet that this client can see, one after another. Returns a
-- function that stops the cell.
function play.hunt(client: any): () -> ()
	local controller = play.world(client)
	local field = client:Require("Client/Controllers/FoodController").Field
	local found, active = {}, true
	client:OnFrame(function()
		local _, own = next(controller.OwnCells)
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
		play.stop(client)
	end
end

-- Measuring --------------------------------------------------------------------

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

-- Measures, for one client, how far its own cells are from the server's version of the
-- same tick, and how evenly every cell moves on screen.
function play.measure(client: any, history: any): any
	local controller = play.world(client)
	local result = { Predicted = {}, WorstOwnSpeed = 0, WorstOtherSpeed = 0, Frames = 0 }
	local others: { number } = {} -- the speed of the cells of others, each frame
	local last: { [any]: any } = {}
	client:OnFrame(function(dt: number)
		result.Frames += 1
		for _, cell in controller.Cells do
			local before = last[cell]
			if before then
				local moved = math.sqrt((cell.X - before.X) ^ 2 + (cell.Z - before.Z) ^ 2)
				local speed = moved / dt / play.TOP_SPEED
				local key = if cell.IsOwn then "WorstOwnSpeed" else "WorstOtherSpeed"
				result[key] = math.max(result[key], speed)
				if not cell.IsOwn then
					table.insert(others, speed)
				end
			end
			last[cell] = { X = cell.X, Z = cell.Z }
		end
		if controller.Playing then
			local prediction = controller.Prediction
			for _, piece in prediction:Newest().Pieces do
				table.insert(result.Predicted, {
					Tick = prediction:Tick(),
					Id = controller.Me.Owner * 16 + piece.Slot,
					X = piece.X,
					Z = piece.Z,
				})
			end
		end
	end)
	-- The speed that the cells of others do not exceed in that share of the frames.
	function result.OtherSpeed(share: number): number
		table.sort(others)
		return others[math.ceil(#others * share)]
	end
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
		check.that(count > 0, "nothing was measured")
		return total / count, worst
	end
	return result
end

return play
