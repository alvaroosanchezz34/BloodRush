--[[
	What there is on screen while playing in each mode and when it ends: everything has to
	fit on any device, without anything over anything else. The menu is in screens.spec.
]]

local check = require("../harness/check")
local layout = require("../harness/layout")
local play = require("../harness/play")
local screens = require("../harness/screens")

local canvas, checkQuiet, start = play.canvas, play.quiet, play.start

return function(test)
	-- Plays in every mode with something to see, on a device. Calls `look` with each screen.
	local function visit(screen: any, locale: string, look: (client: any, name: string) -> ())
		local data = play.savedData(1, { Version = 2, Lives = 1, LevelPaid = 1, BestMass = 5 })
		local engine, server, ana, beto, carla = start({ Wild = true, Hazards = true, Data = data }, {
			screens.client(screen, locale),
			{ Name = "MMMMMMMMMMMMMMMMMMMM" },
			{ Name = "WWWWWWWWWWWWWWWWWWWA" },
		})
		local Rounds = server:Require("Server/Services/RoundService")
		local news = ana:Require("Client/Controllers/NewsController")
		local say = ana:Require("Client/View/say")
		local function partyOf(client: any): any
			return client:Require("Client/Controllers/PartyController")
		end
		-- As it is, and with an invitation over it.
		local function see(name: string)
			look(ana, name)
			-- From the same arena: accepting takes the player to where the other one is.
			play.world(carla):RequestArena(play.world(ana).Arena)
			engine:Run(0.4)
			partyOf(carla):Invite(1)
			engine:Run(0.4)
			check.that(canvas(ana).Invitation.Visible, `{name}: there is no invitation`)
			look(ana, `{name}, with an invitation`)
			partyOf(ana):Answer(true)
			engine:Run(0.4)
			partyOf(ana):Leave()
			engine:Run(0.4)
		end
		local function skip(mode: string)
			Rounds:Skip(play.arena(server, play.modeOf(server, mode)))
			engine:Run(1.5)
		end
		-- The busiest moment: three long messages, the protection and the hints.
		local function playing(mode: string)
			for _ = 1, 3 do
				news:Say(say("YouAreKing"))
			end
			engine:Run(0.5)
			see(`playing {mode}`)
		end
		local function choose(mode: string)
			ana:Click(canvas(ana).Summary.Menu)
			engine:Run(0.5)
			ana:Click(canvas(ana).Menu[mode])
			engine:Run(1)
			see(`menu with {mode}`)
		end

		play.join(engine, ana, beto)
		play.colony(server, ana).ShieldTick = 1e9
		playing("Classic")
		-- A life with a bit of everything.
		local colony = play.colony(server, ana)
		colony.Pellets, colony.Players, colony.KingSeconds = 4321, 123, 3601
		play.put(server, ana, { 0, 0, 11000 })
		engine:Run(1)
		play.put(server, ana, { 0, 0, 100 })
		play.put(server, beto, { 5, 0, 9999 })
		engine:Run(3)
		see("summary")

		choose("LastCell")
		ana:Click(canvas(ana).Menu.Play)
		engine:Run(1.5)
		see("waiting in the menu")
		skip("LastCell")
		play.colony(server, ana).ShieldTick = 1e9
		playing("LastCell")
		play.put(server, ana, { 0, 0, 9000 })
		skip("LastCell")
		see("victory")

		choose("Teams")
		ana:Click(canvas(ana).Menu.Play)
		engine:Run(1.5)
		play.colony(server, ana).ShieldTick = 1e9
		playing("Teams")
		skip("Teams")
		see("the end of a round of teams")
		checkQuiet(engine)
	end

	for _, screen in screens.LIST do
		test(`everything while playing fits on a {screen.Name}`, function()
			local problems = {}
			for _, locale in screen.Locales do
				visit(screen, locale, function(client: any, name: string)
					for _, problem in layout.problems(client, canvas(client)) do
						table.insert(problems, `{name}, {locale}: {problem}`)
					end
				end)
			end
			check.equal(table.concat(problems, "\n"), "")
		end)
	end
end
