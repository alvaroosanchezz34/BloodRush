--[[
	What the analytics of Roblox are told: the first steps of a new player, the sparks that
	come and go, and how the lives are.
]]

local Engine = require("../harness/Engine")
local check = require("../harness/check")
local play = require("../harness/play")

local checkQuiet, start = play.quiet, play.start

return function(test)
	local Config = Engine.new():Sandbox():Require("Shared/Config")

	-- One player with that progress (none for a new one), in a published game.
	local function visit(progress: any?, clients: { any }?): (any, any, any, any, any)
		local data = if progress then play.savedData(1, progress) else Engine.newData()
		local engine, server, ana, beto = start({ Data = data, Studio = false }, clients or { {} })
		engine:Run(2)
		return engine, server, data, ana, beto
	end

	local function sessionOf(server: any, client: any): any
		return server:Require("Server/Services/PlayerService").Sessions[client.ServerPlayer]
	end

	local function sparksOf(server: any, client: any): number
		return server:Require("Server/Services/ProgressService"):Of(sessionOf(server, client)):View().Sparks
	end

	-- The events of one kind, in the order in which they were sent.
	local function eventsOf(data: any, method: string, name: string?): { any }
		local found = {}
		for _, event in data.Events do
			if event.Method == method and (name == nil or event.Name == name) then
				table.insert(found, event)
			end
		end
		return found
	end

	local function stepsOf(data: any): string
		local steps = {}
		for index, event in eventsOf(data, "LogOnboardingFunnelStepEvent") do
			steps[index] = `{event.Step} {event.Name}`
		end
		return table.concat(steps, ", ")
	end

	local function live(engine: any, server: any, client: any, mass: number)
		if not play.world(client).Playing then
			play.join(engine, client)
		end
		play.put(server, client, { 0, 0, mass })
		engine:Run(1)
		server:Require("Server/Services/LifeService"):Finish(sessionOf(server, client))
		engine:Run(1) -- to appear again and again has a limit
	end

	test("the first steps of a new player are told, each one when it happens", function()
		local engine, server, data, ana = visit()
		check.equal(stepsOf(data), "1 Arrived")
		play.join(engine, ana)
		check.equal(stepsOf(data), "1 Arrived, 2 Played")
		live(engine, server, ana, 100)
		check.equal(stepsOf(data), "1 Arrived, 2 Played, 3 First life over")
		live(engine, server, ana, 100)
		check.equal(stepsOf(data), "1 Arrived, 2 Played, 3 First life over, 4 Played again")
		for _ = 1, 8 do
			live(engine, server, ana, 100)
		end
		check.equal(
			stepsOf(data),
			"1 Arrived, 2 Played, 3 First life over, 4 Played again, 5 Third life over, 6 Tenth life over"
		)
		checkQuiet(engine)
	end)

	test("nothing is told about the first steps of whoever has played before", function()
		local engine, server, data, ana = visit({ Version = 2, Lives = 40, LevelPaid = 3, Experience = 900 })
		live(engine, server, ana, 100)
		check.equal(stepsOf(data), "")
		checkQuiet(engine)
	end)

	test("each life says how long and how big it was, in which mode and with whom", function()
		local engine, server, data, ana, beto = visit(nil, { {}, {} })
		play.join(engine, ana)
		play.put(server, ana, { 0, 0, 500 })
		engine:Run(10)
		play.join(engine, beto)
		play.put(server, ana, { 0, 0, 500 })
		play.put(server, beto, { 3, 0, 2000 })
		engine:Run(1)
		local seconds, mass =
			eventsOf(data, "LogCustomEvent", "LifeSeconds"), eventsOf(data, "LogCustomEvent", "LifeMass")
		check.equal(#seconds, 1)
		check.equal(#mass, 1)
		check.equal(seconds[1].UserId, 1)
		check.between(seconds[1].Value, 10, 14, "seconds")
		check.between(mass[1].Value, 490, 520, "mass")
		check.equal(seconds[1].Fields.CustomField01, "Mode - Classic")
		check.equal(seconds[1].Fields.CustomField02, "Alone")
		check.equal(seconds[1].Fields.CustomField03, "Absorbed nobody")

		-- In a group, in another mode and after absorbing somebody.
		local party = server:Require("Server/Services/PartyService")
		check.that(party.Joined, "there is no way to know about the groups")
		ana:Require("Client/Controllers/PartyController"):Invite(2)
		engine:Run(0.3)
		beto:Require("Client/Controllers/PartyController"):Answer(true)
		engine:Run(0.5)
		local groups = eventsOf(data, "LogCustomEvent", "GroupJoined")
		check.equal(#groups, 1)
		check.equal(groups[1].UserId, 2)
		check.equal(groups[1].Value, 2)
		play.colony(server, beto).Wild = 2
		server:Require("Server/Services/LifeService"):Finish(sessionOf(server, beto))
		local last = eventsOf(data, "LogCustomEvent", "LifeSeconds")[2]
		check.equal(last.Fields.CustomField02, "In a group")
		check.equal(last.Fields.CustomField03, "Absorbed 1 to 3")

		-- A round can end while somebody is out of it: that is not a life.
		local nothing = server:Require("Shared/Progress/Levels").emptyLife(play.modeOf(server, "LastCell"))
		nothing.Round = { Place = 9, Prize = 60 }
		server:Require("Server/Services/ProgressService"):AddLife(sessionOf(server, beto), nothing)
		check.equal(#eventsOf(data, "LogCustomEvent", "LifeSeconds"), 2)
		checkQuiet(engine)
	end)

	test("the sparks that come and go are told, and they add up to what there is", function()
		local engine, server, data, ana = visit({
			Version = 2,
			Lives = 40,
			LevelPaid = 100,
			Experience = 1e6,
			Sparks = 9000,
			Stock = { BronzeChest = 1 },
			Month = { Period = 2027 * 12, Points = 5 * Config.Pass.Points },
		})
		local profile = ana:Require("Client/Controllers/ProfileController")
		check.equal(#eventsOf(data, "LogEconomyEvent"), 0, "events before doing anything")
		local before = sparksOf(server, ana)
		for _, request in
			{
				{ "OpenChest", "SilverChest" },
				{ "OpenChest", "BronzeChest" }, -- the one that they had: it is free
				{ "Pull", 1 },
				{ "ClaimPass" },
				{ "ClaimGift" },
				{ "Redeem", "arena" },
				{ "BuyItem", "Star" },
				{ "BuyPass" },
			}
		do
			profile:Request(table.unpack(request))
			engine:Run(1.5)
			play.dismiss(engine, ana)
		end
		live(engine, server, ana, 900)

		local balance, names = before, {}
		for _, event in eventsOf(data, "LogEconomyEvent") do
			check.equal(event.Currency, "Sparks")
			check.that(event.Amount > 0, `{event.Item}: an amount of {event.Amount}`)
			balance += if event.Flow.Name == "Source" then event.Amount else -event.Amount
			check.equal(event.Balance, balance, `what is left after {event.Item}`)
			names[event.Item] = event.Type
		end
		check.equal(balance, sparksOf(server, ana), "what all of them add up to")
		check.equal(names.SilverChest, "Shop")
		check.equal(names.Gachapon, "Shop")
		check.equal(names.Life, "Gameplay")
		check.equal(names.Gift, "TimedReward")
		checkQuiet(engine)
	end)

	test("a place in the cup is told", function()
		local data =
			play.savedData(1, { Version = 2, Lives = 9, LevelPaid = 100, Experience = 1e6, CupPaid = play.WEEK - 2 })
		play.fillCup(data, -1, { [5] = 9000, [1] = 8000 })
		local engine = start({ Data = data, Studio = false }, { {} })
		engine:Run(4)
		local places = eventsOf(data, "LogCustomEvent", "CupPlace")
		check.equal(#places, 1)
		check.equal(places[1].Value, 2)
		local flows = eventsOf(data, "LogEconomyEvent")
		check.equal(#flows, 1)
		check.equal(flows[1].Item, "Cup")
		check.equal(flows[1].Amount, 2000)
		checkQuiet(engine)
	end)

	test("nothing is sent from Studio, and the game goes on when Roblox does not take it", function()
		local engine, server, ana = start({}, { {} })
		engine:Run(2)
		live(engine, server, ana, 100)
		check.equal(#engine.Data.Events, 0)
		checkQuiet(engine)

		local data = Engine.newData()
		data.Broken.Analytics = true
		local published, other, carla = start({ Data = data, Studio = false }, { {} })
		published:Run(2)
		live(published, other, carla, 100)
		live(published, other, carla, 100)
		check.equal(#data.Events, 0)
		check.equal(#published.Errors, 0)
		local warnings = 0
		for _, line in other.Output do
			warnings += if string.find(line.Text, "an event was not sent", 1, true) then 1 else 0
		end
		check.equal(warnings, 1, "warnings")
		check.equal(carla:Require("Client/Controllers/ProfileController").Profile.Lives, 2)
	end)
end
