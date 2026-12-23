--[[
	Groups of players: how somebody gets into one and what it is good for.
]]

local roblox = require("@lune/roblox")

local Engine = require("../harness/Engine")
local check = require("../harness/check")
local play = require("../harness/play")

local Enum = roblox.Enum
local canvas, checkQuiet, start, world = play.canvas, play.quiet, play.start, play.world

return function(test)
	local function partyOf(client: any): any
		return client:Require("Client/Controllers/PartyController")
	end

	-- The names of the group of a client, as their screen has them.
	local function group(client: any): string
		local names = {}
		for _, member in partyOf(client).Members do
			table.insert(names, member.Name)
		end
		return table.concat(names, " ")
	end

	-- What the server says about the group of each one: "1 1 0" are two together and one alone.
	local function groups(server: any, ...: any): string
		local known, list, count = {}, {}, 0
		for index, client in { ... } do
			local party = play.contender(server, client).Party
			if party > 0 and known[party] == nil then
				count += 1
				known[party] = count
			end
			list[index] = tostring(known[party] or 0)
		end
		return table.concat(list, " ")
	end

	-- Writes down everything that a client is told about groups, from now on.
	local function listen(client: any): { string }
		local told = {}
		partyOf(client).Told:Connect(function(message: string)
			table.insert(told, message)
		end)
		return told
	end

	-- `host` asks for it, and `guest` accepts.
	local function together(engine: any, host: any, ...: any)
		for _, guest in { ... } do
			partyOf(host):Invite(guest.Player.UserId)
			engine:Run(0.3)
			partyOf(guest):Answer(true)
			engine:Run(0.3)
		end
	end

	-- The text inside `frame` that says a name.
	local function nameIn(frame: any): string
		return frame:FindFirstChild("Name").Text
	end

	local function row(window: any, name: string): any
		for _, child in window.Content:GetChildren() do
			if string.match(child.Name, "^Other%d") and child.Visible and nameIn(child) == name then
				return child
			end
		end
		return nil
	end

	local function profileOf(client: any): any
		return client:Require("Client/Controllers/ProfileController").Profile
	end

	-- Getting into a group ------------------------------------------------------------

	test("somebody is invited in the window, accepts in the menu and goes where the other one is", function()
		local engine, server, ana, beto, carla = start(
			{ Friends = { "1 3" } },
			{ { Name = "Ana" }, { Name = "Beto" }, { Name = "Carla" } }
		)
		for _, client in { ana, beto, carla } do
			play.dismiss(engine, client)
		end
		ana:Click(canvas(ana).Menu.Teams)
		engine:Run(1)
		local teams = play.modeOf(server, "Teams")
		check.equal(world(ana).Arena, teams)
		check.equal(canvas(ana).Menu.Party.Texts.Title.Text, "PLAY WITH FRIENDS")
		check.equal(canvas(ana).Menu.Party.Texts.Note.Text, "1 friend is here")
		check.equal(canvas(beto).Menu.Party.Texts.Note.Text, "Make a group")

		local window = play.open(engine, ana, "Party")
		check.equal(window.Content.Leave.Visible, false, "leaving nothing")
		check.equal(window.Content.Nobody.Visible, false, "the note about nobody")
		-- The friends go first.
		check.equal(nameIn(window.Content.Other1), "Carla")
		check.equal(window.Content.Other1.Friend.Visible, true, "Carla is a friend")
		check.equal(row(window, "Beto").Friend.Visible, false, "Beto is not")
		check.equal(row(window, "Ana"), nil, "nobody invites themselves")
		check.equal(canvas(beto).Invitation.Visible, false)

		local told, toldBeto = listen(ana), listen(beto)
		local heard = beto.Played.Prize -- with what they have received at first
		ana:Click(row(window, "Beto").Invite)
		engine:Run(0.3)
		check.equal(row(window, "Beto").Invite.Label.Text, "INVITED")
		local banner = canvas(beto).Invitation
		check.that(banner.Visible, "the invitation")
		check.equal(banner.From.Text, "Ana")
		check.equal(banner.Accept.Label.Text, "ACCEPT (Y)")
		check.equal(canvas(carla).Invitation.Visible, false, "the invitation of somebody else")
		check.equal(beto.Played.Prize, heard + 1, "the sound of an invitation")
		beto:Click(banner.Accept)
		engine:Run(1.5)

		check.equal(banner.Visible, false, "it has been answered")
		check.equal(groups(server, ana, beto, carla), "1 1 0")
		check.equal(group(ana), "Ana Beto")
		check.equal(group(beto), "Ana Beto")
		check.equal(group(carla), "")
		check.equal(told[1], "You are in a group with Beto")
		check.equal(toldBeto[1], "You are in a group with Ana")
		check.equal(#told + #toldBeto, 2, "messages")
		check.equal(world(beto).Arena, teams, "where Beto is")
		check.equal(play.contender(server, beto).Team, play.contender(server, ana).Team, "their team")
		check.equal(canvas(beto).Menu.Party.Texts.Title.Text, "GROUP")
		check.equal(#canvas(beto).Menu.Party.Texts.Members:GetChildren(), 2, "cells on the button")
		check.equal(canvas(beto).Menu.Teams.Texts.Players.Text, "Your group: 2")
		check.equal(canvas(carla).Menu.Teams.Texts.Players.Visible, false, "nobody is playing")
		-- While nothing changes, nothing is told.
		local changes = 0
		partyOf(beto).Changed:Connect(function()
			changes += 1
		end)
		engine:Run(5)
		check.equal(changes, 0, "messages about the group")

		-- The window tells where each one is.
		check.equal(row(window, "Beto"), nil, "Beto is not to be invited any more")
		check.equal(nameIn(window.Content.Member2), "Beto")
		check.equal(window.Content.Member2.Place.Text, "In the menu")
		check.equal(window.Content.Member3.Empty.Visible, true, "room for another one")
		check.that(window.Content.Leave.Visible, "the button to leave")
		play.join(engine, beto)
		engine:Run(1.5)
		check.equal(window.Content.Member2.Place.Text, "TEAMS")
		play.wear(server, beto, { Skin = 5 })
		engine:Run(1.5)
		check.equal(partyOf(ana).Members[2].Outfit.Skin, 5, "how Beto looks now")

		-- And with somebody else, who hears about everybody.
		local toldCarla = listen(carla)
		ana:Click(row(window, "Carla").Invite)
		engine:Run(0.3)
		carla:Press(Enum.KeyCode.Y)
		engine:Run(1)
		check.equal(group(carla), "Ana Beto Carla")
		check.equal(toldCarla[1], "You are in a group with Ana, Beto")
		check.equal(told[2], "Carla is in your group now")
		check.equal(window.Content.Nobody.Visible, true, "there is nobody else to invite")

		-- Leaving is up to each one.
		ana:Click(window.Content.Leave)
		engine:Run(0.5)
		check.equal(groups(server, ana, beto, carla), "0 1 1")
		check.equal(told[3], "You are not in a group any more")
		check.equal(toldCarla[2], "Ana has left the group")
		check.equal(window.Content.Leave.Visible, false)
		check.that(row(window, "Beto") and row(window, "Carla"), "they can be invited again")
		-- With one of the two that are left, the group ends.
		engine:Leave(carla)
		engine:Run(0.5)
		check.equal(group(beto), "")
		check.equal(play.contender(server, beto).Party, 0)
		check.equal(row(window, "Carla"), nil, "Carla has left the server")
		checkQuiet(engine)
	end)

	test("in the middle of a match it can be answered with a key, and the news make room", function()
		local engine, server, ana, beto = start({}, { { Name = "Ana" }, { Name = "Beto" } })
		play.join(engine, ana, beto)
		play.put(server, ana, { -300, 0, 100 })
		play.put(server, beto, { 300, 0, 100 })
		engine:Run(4)
		local news = beto:Require("Client/Controllers/NewsController")
		news:Say("Something")
		local function firstLine(): number
			for _, child in canvas(beto):GetChildren() do
				if child.Name == "News" and child.Text == "Something" then
					return child.Position.Y.Offset
				end
			end
			error("there are no news")
		end
		local before = firstLine()
		partyOf(ana):Invite(2)
		engine:Run(0.3)
		local banner = canvas(beto).Invitation
		check.that(banner.Visible, "the invitation")
		check.that(firstLine() >= banner.Position.Y.Offset + banner.Size.Y.Offset, "the news are under it")
		-- The time that is left can be seen.
		local fraction = banner.Rest.Fill.Size.X.Scale
		engine:Run(3)
		check.near(banner.Rest.Fill.Size.X.Scale, fraction - 3 / 30, 0.02)
		-- A key that is being used to write is not an answer.
		beto:Hold(Enum.KeyCode.Y, true)()
		engine:Run(0.3)
		check.equal(groups(server, ana, beto), "0 0")
		beto:Press(Enum.KeyCode.Y)
		engine:Run(0.5)
		check.equal(groups(server, ana, beto), "1 1")
		check.equal(banner.Visible, false)
		check.equal(firstLine(), before, "the news go back to their place")
		check.that(world(beto).Playing, "Beto is still playing")
		-- Without an invitation, the key does nothing.
		beto:Press(Enum.KeyCode.Y)
		engine:Run(0.3)
		check.equal(groups(server, ana, beto), "1 1")
		checkQuiet(engine)
	end)

	test("a no, a silence and a setting are told in the same way, and it is not asked again at once", function()
		local engine, server, ana, beto = start({}, { { Name = "Ana" }, { Name = "Beto" } })
		play.dismiss(engine, ana)
		play.dismiss(engine, beto)
		local told, toldBeto = listen(ana), listen(beto)
		local NO = "Beto cannot join you right now"
		local banner = canvas(beto).Invitation
		partyOf(ana):Invite(2)
		engine:Run(0.3)
		check.that(partyOf(ana):IsInvited(2))
		beto:Click(banner.Decline)
		engine:Run(0.3)
		check.equal(banner.Visible, false)
		check.equal(told[1], NO)
		check.that(not partyOf(ana):IsInvited(2), "the button is there again")
		-- Asking again bothers nobody for three minutes.
		partyOf(ana):Invite(2)
		engine:Run(0.3)
		check.equal(banner.Visible, false, "asked again at once")
		check.equal(told[2], NO)
		engine:Run(180)
		local changes = 0
		local connection = partyOf(ana).Changed:Connect(function()
			changes += 1
		end)
		partyOf(ana):Invite(2)
		partyOf(ana):Invite(2)
		engine:Run(0.3)
		connection:Disconnect()
		check.equal(changes, 1, "asked twice")
		check.equal(banner.Visible, true, "asked again after a while")

		-- Nobody answers: it goes away.
		engine:Run(29)
		check.equal(banner.Visible, true)
		engine:Run(1.5)
		check.equal(banner.Visible, false, "after its time")
		engine:Run(3)
		check.equal(told[3], NO)
		check.equal(#toldBeto, 0, "what Beto has been told")

		-- Beto does not want to be asked.
		engine:Run(180)
		beto:Require("Client/Controllers/ProfileController"):Choose("Invites", 0)
		engine:Run(1)
		partyOf(ana):Invite(2)
		engine:Run(0.3)
		check.equal(banner.Visible, false, "with the setting on nobody")
		check.equal(told[4], NO)
		beto:Require("Client/Controllers/ProfileController"):Choose("Invites", 1)
		engine:Run(1)
		partyOf(ana):Invite(2)
		engine:Run(0.3)
		check.equal(banner.Visible, false, "from somebody who is not a friend")
		check.equal(groups(server, ana, beto), "0 0")
		-- The other way round nothing has changed: Ana accepts anybody.
		partyOf(beto):Invite(1)
		engine:Run(0.3)
		check.equal(canvas(ana).Invitation.Visible, true)
		checkQuiet(engine)
	end)

	test("friends can invite somebody who only wants friends", function()
		local engine, server, ana, beto = start({ Friends = { "1 2" } }, { { Name = "Ana" }, { Name = "Beto" } })
		beto:Require("Client/Controllers/ProfileController"):Choose("Invites", 1)
		engine:Run(1)
		partyOf(ana):Invite(2)
		engine:Run(0.3)
		play.dismiss(engine, beto)
		check.equal(canvas(beto).Invitation.Visible, true)
		partyOf(beto):Answer(true)
		engine:Run(0.3)
		check.equal(groups(server, ana, beto), "1 1")
		checkQuiet(engine)
	end)

	test("two players who invite each other are together without answering", function()
		local engine, server, ana, beto = start({}, { { Name = "Ana", Ping = 0.3 }, { Name = "Beto", Ping = 0.3 } })
		partyOf(ana):Invite(2)
		partyOf(beto):Invite(1)
		engine:Run(1)
		check.equal(groups(server, ana, beto), "1 1")
		check.equal(partyOf(ana):Invitation(), nil)
		check.equal(partyOf(beto):Invitation(), nil)
		-- An answer that arrives late changes nothing.
		beto.Game:GetService("ReplicatedStorage").Shared.Remotes.Party:FireServer("Accept", 1)
		engine:Run(1)
		check.equal(groups(server, ana, beto), "1 1")
		checkQuiet(engine)
	end)

	test("invitations wait in line, and those of somebody who leaves go away", function()
		local engine, server, ana, beto, carla, dani = start(
			{},
			{ { Name = "Ana" }, { Name = "Beto" }, { Name = "Carla" }, { Name = "Dani" } }
		)
		play.dismiss(engine, ana)
		local banner = canvas(ana).Invitation
		for _, client in { beto, carla, dani } do
			partyOf(client):Invite(1)
			engine:Run(0.3)
		end
		check.equal(banner.From.Text, "Beto")
		engine:Leave(beto)
		engine:Run(0.3)
		check.equal(banner.From.Text, "Carla")
		ana:Click(banner.Decline)
		engine:Run(0.3)
		check.equal(banner.From.Text, "Dani")
		ana:Click(banner.Accept)
		engine:Run(0.3)
		check.equal(banner.Visible, false)
		check.equal(groups(server, ana, carla, dani), "1 0 1")

		-- What was waiting when somebody gets into a group is forgotten: a modified client
		-- cannot accept it later.
		partyOf(ana):Leave()
		engine:Run(1)
		partyOf(carla):Invite(2) -- who is not here any more
		partyOf(dani):Invite(3)
		partyOf(ana):Invite(3)
		engine:Run(0.3)
		partyOf(carla):Answer(true)
		engine:Run(0.3)
		check.equal(group(carla), "Dani Carla")
		carla.Game:GetService("ReplicatedStorage").Shared.Remotes.Party:FireServer("Accept", 1)
		engine:Run(0.3)
		check.equal(group(carla), "Dani Carla")
		partyOf(carla):Leave()
		engine:Run(60)

		-- Whoever invites the player and leaves just before the answer arrives.
		local told = listen(carla)
		partyOf(ana):Invite(3)
		engine:Run(0.3)
		check.that(partyOf(carla):Invitation(), "the invitation")
		carla.Ping = 1
		partyOf(carla):Answer(true)
		engine:Leave(ana)
		engine:Run(1.5)
		check.equal(told[1], "That invitation is not valid any more")
		check.equal(groups(server, carla, dani), "0 0")
		checkQuiet(engine)
	end)

	test("in a group there is room for six", function()
		local clients = {}
		for index = 1, 8 do
			clients[index] = { Name = `Player{index}` }
		end
		local joined = { start({}, clients) }
		local engine, server = joined[1], joined[2]
		local players = table.move(joined, 3, 10, 1, {})
		local host = players[1]
		together(engine, host, players[2], players[3], players[4], players[5])
		engine:Run(5)
		-- Two have been invited while there was room only for one of them.
		local told, late = listen(host), listen(players[7])
		partyOf(host):Invite(6)
		partyOf(host):Invite(7)
		engine:Run(0.3)
		partyOf(players[6]):Answer(true)
		engine:Run(0.3)
		partyOf(players[7]):Answer(true)
		engine:Run(0.3)
		check.equal(groups(server, table.unpack(players)), "1 1 1 1 1 1 0 0")
		check.equal(late[1], "That group is full")
		check.equal(#partyOf(players[4]).Members, 6)
		partyOf(host):Invite(8)
		engine:Run(0.3)
		check.equal(partyOf(players[8]):Invitation(), nil, "an invitation without room")
		check.equal(told[2], "That group is full")
		-- Somebody who accepts another invitation changes of group.
		partyOf(players[8]):Invite(2)
		engine:Run(0.3)
		partyOf(players[2]):Answer(true)
		engine:Run(0.3)
		check.equal(groups(server, table.unpack(players)), "1 2 1 1 1 1 0 2")
		check.equal(group(host), "Player1 Player3 Player4 Player5 Player6")
		checkQuiet(engine)
	end)

	-- Without asking --------------------------------------------------------------------

	test("those who are in the same party of Roblox are together from the beginning", function()
		local engine, server, ana, beto, carla = start({}, {
			{ Name = "Ana", Party = "abc" },
			{ Name = "Beto" },
			{ Name = "Carla", Party = "abc" },
		})
		check.equal(groups(server, ana, beto, carla), "1 0 1")
		-- Beto gets into it later, outside of the game.
		engine:SetParty(beto, "abc")
		engine:Run(0.5)
		check.equal(groups(server, ana, beto, carla), "1 1 1")
		check.that(group(beto) == "Ana Carla Beto" or group(beto) == "Carla Ana Beto", group(beto))
		-- Whoever leaves is not put there again because of it...
		partyOf(beto):Leave()
		engine:Run(0.5)
		engine:SetParty(beto, "abc")
		engine:Run(0.5)
		local dani = engine:Join({ Name = "Dani", Party = "abc" })
		engine:Run(1)
		check.equal(groups(server, ana, beto, carla, dani), "1 0 1 1")
		-- ...but another party is something else.
		engine:SetParty(beto, "xyz")
		engine:SetParty(dani, "xyz")
		engine:Run(0.5)
		check.equal(groups(server, ana, beto, carla, dani), "1 1 1 1", "with Dani, who has not left")
		-- And without any, nothing changes.
		engine:SetParty(ana, "")
		engine:Run(0.5)
		check.equal(groups(server, ana, beto, carla, dani), "1 1 1 1")
		checkQuiet(engine)
	end)

	test("whoever comes after a friend is with them, and goes where they are", function()
		local engine, server, ana, beto = start(
			{ Friends = { "1 3", "1 4", "1 6", "2 3" } },
			{ { Name = "Ana" }, { Name = "Beto" } }
		)
		world(ana):RequestArena(play.modeOf(server, "Frenzy"))
		engine:Run(1)
		-- With the button to join them.
		local carla = engine:Join({ Name = "Carla", UserId = 3, Follows = 1 })
		engine:Run(2)
		check.equal(groups(server, ana, beto, carla), "1 0 1")
		check.equal(world(carla).Arena, play.modeOf(server, "Frenzy"))
		-- With an invitation of Roblox.
		local dani = engine:Join({ Name = "Dani", UserId = 4, Referrer = 1 })
		engine:Run(2)
		check.equal(groups(server, ana, beto, carla, dani), "1 0 1 1")
		-- A stranger only gets into the server.
		local eva = engine:Join({ Name = "Eva", UserId = 5, Follows = 1 })
		engine:Run(2)
		check.equal(groups(server, ana, beto, carla, dani, eva), "1 0 1 1 0")
		-- Ana does not want anybody any more.
		ana:Require("Client/Controllers/ProfileController"):Choose("Invites", 0)
		engine:Run(1)
		local fran = engine:Join({ Name = "Fran", UserId = 6, Follows = 1 })
		engine:Run(2)
		check.equal(groups(server, ana, fran), "1 0")
		-- A friend who has come on their own is not in the group.
		engine:Leave(carla)
		engine:Run(1)
		carla = engine:Join({ Name = "Carla", UserId = 3 })
		engine:Run(2)
		check.equal(groups(server, ana, beto, carla), "1 0 0")
		checkQuiet(engine)
	end)

	test("friends who are not in the server are called with the window of Roblox", function()
		local engine, _, ana, beto = start({}, { { Name = "Ana" }, { Name = "Beto", CanInvite = false } })
		for _, client in { ana, beto } do
			play.dismiss(engine, client)
			local window = play.open(engine, client, "Party")
			client:Click(window.Content.Call)
			client:Click(window.Content.Call)
			engine:Run(0.5)
		end
		check.equal(ana.Calls, 1, "windows for Ana")
		check.equal(canvas(ana).Toast.Visible, false)
		check.equal(beto.Calls, 0, "windows for Beto")
		check.equal(canvas(beto).Toast.Visible, true)
		check.equal(canvas(beto).Toast.Message.Text, "Roblox cannot send invitations right now")
		checkQuiet(engine)
	end)

	test("the invitations of somebody who is blocked are not even seen", function()
		local engine, server, ana, beto = start({}, { { Name = "Ana" }, { Name = "Beto", Blocked = { 1 } } })
		play.dismiss(engine, beto)
		local told = listen(ana)
		partyOf(ana):Invite(2)
		engine:Run(0.5)
		check.equal(canvas(beto).Invitation.Visible, false)
		check.equal(told[1], "Beto cannot join you right now")
		check.equal(groups(server, ana, beto), "0 0")
		checkQuiet(engine)
	end)

	test("a modified client gets nothing by asking for strange things", function()
		local engine, server, ana, beto = start({}, { { Name = "Ana" }, { Name = "Beto" } })
		local remote = ana.Game:GetService("ReplicatedStorage").Shared.Remotes.Party
		local toldAna, toldBeto = listen(ana), listen(beto)
		for _, message in
			{
				{},
				{ "Accept" },
				{ "Accept", 2 }, -- nobody has invited them
				{ "Decline", 2 },
				{ "Invite" },
				{ "Invite", "2" },
				{ "Invite", { 2 } },
				{ "Invite", 0 / 0 },
				{ "Invite", 1 }, -- themselves
				{ "Invite", 99 },
				{ "Leave", {} },
				{ "Nothing", 2 },
				{ 5, 2 },
			} :: { { any } }
		do
			remote:FireServer(table.unpack(message))
			engine:Run(1.2)
		end
		check.equal(groups(server, ana, beto), "0 0")
		check.equal(partyOf(beto):Invitation(), nil)
		check.equal(#toldBeto, 0, "what Beto has been told")
		-- Nor by asking a lot.
		engine:Run(10)
		table.clear(toldAna)
		for _ = 1, 200 do
			remote:FireServer("Invite", 99)
		end
		engine:Run(1)
		check.between(#toldAna, 1, 10, "answers")
		engine:Run(10)
		local told = 0
		partyOf(beto).Changed:Connect(function()
			told += 1
		end)
		for _ = 1, 200 do
			remote:FireServer("Invite", 2)
		end
		engine:Run(1)
		check.that(told <= 1, `Beto has been told {told} times`)
		checkQuiet(engine)
	end)

	-- What it is good for ---------------------------------------------------------------

	test("a group goes to the same team, but nobody changes in the middle of a round", function()
		local clients = {}
		for index, name in { "Ana", "Beto", "Carla", "Dani", "Eva", "Fran", "Gabi" } do
			clients[index] = { Name = name }
		end
		local joined = { start({ Wild = true }, clients) }
		local engine, server = joined[1], joined[2]
		local players = table.move(joined, 3, 9, 1, {})
		local ana, beto, carla = players[1], players[2], players[3]
		local teams = play.modeOf(server, "Teams")
		local roster = server:Require("Server/Services/RosterService")
		for _, client in players do
			world(client):RequestArena(teams)
		end
		engine:Run(1)
		local function teamOf(client: any): number
			return play.contender(server, client).Team
		end
		-- How many players and how many cells there are in each team.
		local function shares(): (string, string)
			local people, all = { 0, 0, 0 }, { 0, 0, 0 }
			for _, contender in roster:In(teams) do
				all[contender.Team] += 1
				if contender.UserId > 0 then
					people[contender.Team] += 1
				end
			end
			return table.concat(people, " "), table.concat(all, " ")
		end
		check.that(teamOf(ana) ~= teamOf(beto) and teamOf(beto) ~= teamOf(carla), "three teams for three players")

		-- Ana and Beto are playing: they stay as they are until the next round.
		play.join(engine, ana, beto)
		engine:Run(2)
		local before = { teamOf(ana), teamOf(beto) }
		together(engine, ana, beto)
		check.equal(teamOf(ana), before[1])
		check.equal(teamOf(beto), before[2])
		-- Carla has only been looking: she goes with one of them. With one in each of two teams,
		-- it is the first one.
		together(engine, ana, carla)
		check.equal(teamOf(carla), math.min(before[1], before[2]))
		check.equal(play.colony(server, beto).Team, before[2], "the team of their cells")
		-- Leaving and coming back does not change it either.
		world(beto):RequestArena(1)
		engine:Run(1)
		world(beto):RequestArena(teams)
		engine:Run(1)
		check.equal(teamOf(beto), before[2], "the team with which Beto comes back")

		-- The next round begins with them together, and the others shared out.
		local arena = play.arena(server, teams)
		local rounds = server:Require("Server/Services/RoundService")
		rounds:Skip(arena)
		engine:Run(0.3)
		rounds:Skip(arena)
		engine:Run(0.5)
		check.equal(teamOf(ana), teamOf(beto))
		check.equal(teamOf(ana), teamOf(carla))
		local people, all = shares()
		check.that(string.find("3 2 2 3 2 2 3", people, 1, true) ~= nil, `players in each team: {people}`)
		check.equal(all, "8 8 8", "cells in each team, with the wild ones")
		check.equal(world(carla).Contenders[play.contender(server, ana).Owner].Team, teamOf(ana), "what Carla sees")
		play.join(engine, ana)
		engine:Run(0.5)
		check.equal(play.colony(server, ana).Team, teamOf(ana))

		-- Whoever is not in a group stays in the same team while it is fair.
		local others = { teamOf(players[4]), teamOf(players[5]), teamOf(players[6]), teamOf(players[7]) }
		rounds:Skip(arena)
		engine:Run(0.3)
		rounds:Skip(arena)
		engine:Run(0.5)
		for index, team in others do
			check.equal(teamOf(players[index + 3]), team, `the team of player {index + 3}`)
		end
		checkQuiet(engine)
	end)

	test("a new member who has not played goes with the group at once, and whoever arrives too", function()
		local engine, server, ana, beto, carla = start({}, { { Name = "Ana" }, { Name = "Beto" }, { Name = "Carla" } })
		local teams = play.modeOf(server, "Teams")
		world(ana):RequestArena(teams)
		world(beto):RequestArena(teams)
		engine:Run(1)
		local function teamOf(client: any): number
			return play.contender(server, client).Team
		end
		check.that(teamOf(ana) ~= teamOf(beto), "each one in a team")
		-- Beto invites somebody who is already playing. It is Beto who changes.
		play.join(engine, ana)
		engine:Run(2)
		local team = teamOf(ana)
		together(engine, beto, ana)
		check.equal(teamOf(ana), team)
		check.equal(teamOf(beto), team)
		-- Carla is in another arena when she gets into the group, and stays there because she is
		-- playing. When she comes, she comes with them.
		play.join(engine, carla)
		together(engine, beto, carla)
		engine:Run(1)
		check.that(world(carla).Playing and world(carla).Arena == 1, "Carla has lost her cells")
		world(carla):RequestArena(teams)
		engine:Run(1)
		check.equal(teamOf(carla), team)
		checkQuiet(engine)
	end)

	test("the members see each other on the map, in the names and in the ranking", function()
		local engine, server, ana, beto, carla = start({}, { { Name = "Ana" }, { Name = "Beto" }, { Name = "Carla" } })
		play.join(engine, ana, beto, carla)
		together(engine, ana, beto)
		play.put(server, ana, { 0, 0, 100 })
		play.put(server, beto, { 40, 0, 120 })
		play.put(server, carla, { -40, 0, 110 })
		engine:Run(2.5)
		local COLORS = ana:Require("Shared/Config").Theme.Ui
		local function nameColor(viewer: any, name: string): any
			return play.view(viewer, name).Membrane.NameTag.TextLabel.TextColor3
		end
		check.equal(nameColor(ana, "Beto"), COLORS.Positive, "the name of Beto")
		check.equal(nameColor(ana, "Carla"), COLORS.Text, "the name of Carla")
		check.equal(nameColor(ana, "Ana"), COLORS.Text, "their own name")
		check.equal(nameColor(carla, "Beto"), COLORS.Text, "the name of Beto for Carla")

		local function rankingColor(viewer: any, name: string): any
			for _, child in canvas(viewer).Ranking:GetChildren() do
				if string.match(child.Name, "^Row") and child.Visible and child.Name ~= "" then
					local label = child:FindFirstChild("Name")
					if label.Text == name then
						return label.TextColor3
					end
				end
			end
			return nil
		end
		check.equal(rankingColor(ana, "Beto"), COLORS.Positive)
		check.equal(rankingColor(ana, "Carla"), COLORS.Text)

		local function dots(viewer: any): { any }
			local list = {}
			for _, child in canvas(viewer).Minimap:GetChildren() do
				if child.Name == "Companion" and child.Visible then
					table.insert(list, child)
				end
			end
			return list
		end
		check.equal(#dots(ana), 1, "who Ana sees on the map")
		check.equal(#dots(carla), 0, "who Carla sees")
		local radius = world(ana).Ground.Rules.Radius
		check.near(dots(ana)[1].Position.X.Scale, 0.5 + 40 / radius / 2, 0.01, "where Beto is")
		check.equal(dots(ana)[1].BackgroundColor3, play.tint(server, ana, beto))

		-- Out of the group everything is as before.
		partyOf(beto):Leave()
		engine:Run(1.5)
		check.equal(nameColor(ana, "Beto"), COLORS.Text)
		check.equal(rankingColor(ana, "Beto"), COLORS.Text)
		check.equal(#dots(ana), 0)
		-- Outside of the teams, they could absorb each other all the time.
		together(engine, ana, beto)
		play.put(server, ana, { 0, 0, 900 })
		play.put(server, beto, { 3, 0, 40 })
		engine:Run(0.6)
		check.equal(play.colony(server, beto), nil, "Beto has not been absorbed")
		-- Beto looks at the group while they decide to come back.
		engine:Run(1)
		check.equal(world(beto).Followed, play.contender(server, ana).Owner)
		checkQuiet(engine)
	end)

	test("where the rest are is a secret when nobody comes back, but it is possible to look at them", function()
		local engine, server, ana, beto, carla, dani = start(
			{},
			{ { Name = "Ana" }, { Name = "Beto" }, { Name = "Carla" }, { Name = "Dani" } }
		)
		local last = play.modeOf(server, "LastCell")
		together(engine, beto, dani)
		for _, client in { ana, beto, carla, dani } do
			world(client):RequestArena(last)
		end
		engine:Run(1)
		for _, client in { ana, beto, carla, dani } do
			world(client):RequestSpawn()
		end
		engine:Run(12)
		check.equal(#beto:Require("Client/Controllers/RankingController").Ranking.Companions, 0)
		for index, client in { ana, beto, carla, dani } do
			check.that(world(client).Playing, `player {index} is not playing`)
			play.stop(client)
			play.put(server, client, { index * 60 - 150, 0, 40 })
		end
		-- Carla is the biggest one and absorbs Dani, who then looks at Beto.
		play.put(server, carla, { 0, 200, 900 })
		play.put(server, dani, { 3, 200, 40 })
		engine:Run(2)
		check.equal(play.colony(server, dani), nil, "Dani has not been absorbed")
		check.equal(world(dani).Followed, play.contender(server, beto).Owner)
		-- When there is nobody of the group left, at who absorbed them.
		play.put(server, beto, { 3, 200, 40 })
		engine:Run(2)
		check.equal(world(dani).Followed, play.contender(server, carla).Owner)
		checkQuiet(engine)
	end)

	test("the group gives more experience, as friends do, and nobody counts twice", function()
		local engine, server, ana, beto, carla = start(
			{ Friends = { "1 2" } },
			{ { Name = "Ana" }, { Name = "Beto" }, { Name = "Carla" } }
		)
		engine:Run(1)
		check.equal(profileOf(ana).Friends, 1)
		check.equal(profileOf(carla).Friends, 0)
		together(engine, ana, beto)
		check.equal(profileOf(ana).Friends, 1, "a friend who is in the group")
		together(engine, ana, carla)
		check.equal(profileOf(ana).Friends, 2)
		check.equal(profileOf(beto).Friends, 2)
		check.equal(profileOf(carla).Friends, 2)
		partyOf(ana):Leave()
		engine:Run(0.5)
		check.equal(profileOf(ana).Friends, 1)
		check.equal(profileOf(beto).Friends, 2)
		check.equal(profileOf(carla).Friends, 1)
		engine:Leave(beto)
		engine:Run(0.5)
		check.equal(profileOf(ana).Friends, 0)
		check.equal(profileOf(carla).Friends, 0)
		check.equal(groups(server, ana, carla), "0 0")
		-- It is known also when the progress takes its time to arrive.
		local dani = engine:Join({ Name = "Dani", UserId = 2, Party = "abc" })
		engine:SetParty(carla, "abc")
		engine:Run(2)
		check.equal(groups(server, carla, dani), "1 1")
		check.equal(profileOf(dani).Friends, 2)
		checkQuiet(engine)
	end)

	test("an invitation waits until what has just been received is closed", function()
		local engine, _, ana, beto = start({ Date = Engine.DATE }, { { Name = "Ana" }, { Name = "Beto" } })
		play.dismiss(engine, beto)
		beto:Require("Client/Controllers/ProfileController"):Request("ClaimGift")
		engine:Run(1)
		check.that(canvas(beto).Reward.Visible, "the gift")
		partyOf(ana):Invite(2)
		engine:Run(0.5)
		check.equal(canvas(beto).Invitation.Visible, false, "over the gift")
		play.dismiss(engine, beto)
		engine:Run(0.2)
		check.equal(canvas(beto).Invitation.Visible, true, "after it")
		checkQuiet(engine)
	end)
end
