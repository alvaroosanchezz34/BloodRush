--[[
	Players who touch anything, in any order and at any moment, while others come and go:
	what no other spec thinks of. The same seed gives the same session, so whatever fails can
	be repeated. To look for more, change the seeds and the turns.
]]

local roblox = require("@lune/roblox")

local Engine = require("../harness/Engine")
local check = require("../harness/check")
local play = require("../harness/play")
local screens = require("../harness/screens")

local KeyCode = roblox.Enum.KeyCode

local TURNS = 8
local STEPS = 25 -- in which they touch something, in each turn
local STEP = 0.1
local CALM = 1.2 -- seconds without touching anything, after them
-- Half a session before the end of a month, of a week and of a day: Sunday, 28 February 2027.
local MIDNIGHT = 1803859200 - TURNS * (STEPS * STEP + CALM) / 2

-- One who has just arrived and others who can pay for almost everything.
local PLAYERS = {
	{ Version = 2 },
	{ Version = 2, Sparks = 9000, Experience = 9000, Lives = 50, Stock = { Ticket = 12, GoldChest = 3 } },
	{ Version = 2, Sparks = 3000, Experience = 900, Lives = 5, Stock = { BronzeChest = 2, SilverChest = 1 } },
	{ Version = 2, Sparks = 20000, Lives = 5, Stock = {} },
}
-- The keys that only exist in Studio, some of them more often than others.
local KEYS = { "L", "L", "L", "K", "R", "X", "X", "G", "P", "P", "N", "F3" }
local WORDS = { "arena", "GACHAPON", "nothing", "", string.rep("x", 300) }
local PACK, PASS = 1000149, 1000399
local PRODUCTS = {
	{ "Shop", 'Id = "NeonPack", Product = 0', `Id = "NeonPack", Product = {PACK}` },
	{ "Pass", "Product = 0", `Product = {PASS}` },
}
-- The buttons that lead back to the start.
local WAYS_OUT = { Continue = true, Close = true, Menu = true }

-- What there is on the screen of a client, by class.
local function visible(client: any): { [string]: { any } }
	local found = { GuiButton = {}, TextBox = {}, ScrollingFrame = {} }
	local function look(parent: any)
		for _, child in parent:GetChildren() do
			if child:IsA("GuiObject") and child.Visible then
				for class, list in found do
					if child:IsA(class) then
						table.insert(list, child)
					end
				end
				look(child)
			end
		end
	end
	look(play.canvas(client))
	return found
end

-- Whether it could be pressed: something can be over it.
local function press(client: any, button: any): boolean
	return (pcall(client.Click, client, button))
end

local function same(server: any, client: any, path: string)
	if type(server) ~= "table" or type(client) ~= "table" then
		check.equal(client, server, path)
		return
	end
	for key, value in server do
		same(value, client[key], `{path}.{key}`)
	end
	for key, value in client do
		check.that(server[key] ~= nil, `{path}.{key}: only the client has it, with {value}`)
	end
end

return function(test)
	local function session(seed: number, isStudio: boolean)
		local data = Engine.newData()
		local saved = {}
		for userId, progress in PLAYERS do
			saved[`player_{userId}`] = progress
		end
		play.fill(data, "Progress1", saved)
		local engine, server = play.start({
			Seed = seed,
			Studio = isStudio,
			Date = MIDNIGHT,
			Data = data,
			Wild = true,
			Hazards = true,
			Friends = { "1 2", "2 3" },
			Changes = if isStudio then nil else PRODUCTS,
		}, {})

		local function below(limit: number): number
			return math.floor(engine:Random() * limit)
		end
		local function pick(list: { any }): any
			return list[below(#list) + 1]
		end
		local function join(userId: number): any
			local options = screens.client(pick(screens.LIST), pick({ "en-us", "es-es" }))
			options.UserId = userId
			options.Follows, options.Party = below(#PLAYERS + 1), pick({ "", "", "abc" })
			options.Fps = 20
			options.Ping, options.Jitter, options.Loss = engine:Random() * 0.2, 0.02, 0.02
			return engine:Join(options)
		end

		local presses = 0
		local function act(client: any)
			local there = visible(client)
			local choice = below(100)
			if choice < 60 and #there.GuiButton > 0 then
				local button = pick(there.GuiButton)
				for _ = 1, if below(4) == 0 then 3 else 1 do
					presses += if press(client, button) then 1 else 0
				end
			elseif choice < 78 then
				play.point(client, below(360), below(300))
				client:Press(pick({ KeyCode.Space, KeyCode.W, KeyCode.Y }))
			elseif choice < 86 then
				client:Press(KeyCode[pick(KEYS)])
			elseif choice < 90 and #there.ScrollingFrame > 0 then
				client:Scroll(pick(there.ScrollingFrame), below(3000))
			elseif choice < 94 and #there.TextBox > 0 then
				client:Type(pick(there.TextBox), pick(WORDS))
			elseif choice < 96 then
				client:SetTouch(below(2) == 0)
			elseif choice < 98 and not isStudio then
				engine:Pay(client, pick({ PACK, PASS }))
			elseif not isStudio then
				data.Failures = below(3)
			end
		end

		-- Who is in the group of a client, for itself and for the server.
		local function group(client: any): (string, string)
			local known, actual = {}, {}
			for _, member in client:Require("Client/Controllers/PartyController").Members do
				table.insert(known, member.UserId)
			end
			local party = play.contender(server, client).Party
			for _, contender in server:Require("Server/Services/RosterService").Contenders do
				if party > 0 and contender.Party == party then
					table.insert(actual, contender.UserId)
				end
			end
			table.sort(known)
			table.sort(actual)
			return table.concat(known, " "), table.concat(actual, " ")
		end

		-- Each client has what the server knows.
		local function compare(client: any)
			local known, actual = group(client)
			check.equal(known, actual, `the group of {client.Player.UserId}`)
			local Players = server:Require("Server/Services/PlayerService")
			local Progress = server:Require("Server/Services/ProgressService")
			local profile = Progress:Of(Players.Sessions[client.ServerPlayer])
			if profile then -- it may still be waiting for the data stores
				local Profile = client:Require("Client/Controllers/ProfileController")
				if not pcall(same, profile:View(), Profile.Profile, "") then
					engine:Run(0.5) -- a life can end now: they are about to know
				end
				local seen = Profile.Profile
				same(profile:View(), seen, client.Player.Name)
				check.that(seen.Sparks >= 0 and seen.Sparks % 1 == 0, `{seen.Sparks} sparks`)
				for good, count in seen.Stock do
					check.that(count >= 0 and count % 1 == 0, `{count} of {good}`)
				end
			end
		end

		-- From wherever they are, they can go back to the menu and play.
		local function playAgain(client: any)
			local canvas, deadline = play.canvas(client), engine.Now + 20
			while not play.world(client).Playing do
				check.that(engine.Now < deadline, `{client.Player.Name} cannot play`)
				if press(client, canvas.Menu.Classic) then
					engine:Run(1)
					press(client, canvas.Menu.Play)
					engine:Run(1)
				else
					for _, button in visible(client).GuiButton do
						if WAYS_OUT[button.Name] then
							press(client, button)
						end
					end
					engine:Run(STEP)
				end
			end
		end

		local clients = {}
		for userId in PLAYERS do
			clients[userId] = join(userId)
		end
		for _ = 1, TURNS do
			for _ = 1, STEPS do
				for _, client in clients do
					if below(3) == 0 then
						act(client)
					end
				end
				engine:Run(STEP)
			end
			engine:Run(CALM)
			for _, client in clients do
				compare(client)
			end
			local userId = below(#PLAYERS) + 1
			engine:Leave(clients[userId])
			engine:Run(STEP)
			clients[userId] = join(userId)
		end

		data.Failures = 0
		engine:Run(8)
		for _, client in clients do
			compare(client)
			playAgain(client)
		end
		play.quiet(engine)
		check.that(presses > 50, `only {presses} buttons were pressed`)
	end

	test("players who touch anything break nothing", function()
		session(1, true)
	end)

	test("nor in the published game, with purchases and data stores that fail", function()
		session(2, false)
	end)
end
