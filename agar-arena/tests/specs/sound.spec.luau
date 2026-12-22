--[[
	Sound: what is heard and when, how loud, and that every sound exists. Whether it sounds
	good can only be judged by ear.
]]

local roblox = require("@lune/roblox")

local check = require("../harness/check")
local play = require("../harness/play")

local KeyCode = roblox.Enum.KeyCode
local checkQuiet, start = play.quiet, play.start

-- The ones that come with every Roblox client, from the list of its files.
local BUILT_IN = {
	["rbxasset://sounds/action_falling.ogg"] = true,
	["rbxasset://sounds/action_get_up.mp3"] = true,
	["rbxasset://sounds/action_jump.mp3"] = true,
	["rbxasset://sounds/action_jump_land.mp3"] = true,
	["rbxasset://sounds/action_swim.mp3"] = true,
	["rbxasset://sounds/impact_explosion_03.mp3"] = true,
	["rbxasset://sounds/impact_water.mp3"] = true,
	["rbxasset://sounds/volume_slider.ogg"] = true,
}

return function(test)
	local function soundsOf(client: any): any
		return client.Game:GetService("SoundService")
	end

	-- What has been played since the last call.
	local function heard(client: any): { [string]: number }
		local played = table.clone(client.Played)
		table.clear(client.Played)
		return played
	end

	test("every sound comes with Roblox until the original ones are uploaded", function()
		local _, _, ana = start({}, { {} })
		local count = 0
		for _, sound in soundsOf(ana):GetDescendants() do
			if sound:IsA("Sound") then
				count += 1
				local isMusic = sound.Name == "Music"
				check.that(
					BUILT_IN[sound.SoundId] or (isMusic and sound.SoundId == ""),
					`{sound.Name}: {sound.SoundId}`
				)
			end
		end
		check.equal(count, 15 * 3 + 2)

		local _, _, beto = start({
			Changes = { { "Sounds", "Eat = {%s*Original = 0", "Eat = { Original = 1234" } },
		}, { {} })
		check.equal(soundsOf(beto).Effects.Eat.SoundId, "rbxassetid://1234")
		check.equal(soundsOf(beto).Effects.Eat.PlaybackSpeed, 1, "speed of an original sound")
		check.that(soundsOf(ana).Effects.Eat.PlaybackSpeed ~= 1, "speed of a sound of Roblox")
	end)

	test("each thing that happens to the player has its sound", function()
		local engine, server, ana, beto = start({ Pellets = 0 }, { {}, {} })
		play.dismiss(engine, ana)
		heard(ana)
		play.join(engine, ana, beto)
		local sounds = heard(ana)
		check.equal(sounds.Spawn, 1, "appearing")
		check.equal(sounds.Click, 1, "the button to play")
		check.equal(sounds.Split, nil)

		play.put(server, ana, { 300, 300, 400 })
		play.put(server, beto, { -300, -300, 300 })
		engine:Run(1.2)
		check.equal(heard(ana).Crown, 1, "the crown")
		ana:Press(KeyCode.Space)
		engine:Run(0.5)
		check.equal(heard(ana).Split, 1, "dividing")
		ana:Press(KeyCode.W)
		engine:Run(0.3)
		check.that((heard(ana).Throw or 0) >= 1, "throwing")

		local colony = play.colony(server, ana)
		play.put(server, ana, { 280, 300, 200, 0 }, { 320, 300, 200, 0 })
		play.stop(ana)
		engine:Run(2)
		check.equal(#colony.Pieces, 1)
		check.equal(heard(ana).Join, 1, "joining")

		play.put(server, beto, { 360, 300, 100 })
		play.stop(ana)
		engine:Run(1)
		heard(ana)
		play.move(server, beto, 305, 300)
		engine:Run(0.5)
		check.equal(heard(ana).Absorb, 1, "absorbing")
		check.equal(heard(beto).Lost, 1, "being absorbed")

		ana:Press(KeyCode.X)
		engine:Run(0.5)
		check.equal(heard(ana).Level, 1, "a new level")
		checkQuiet(engine)
	end)

	test("a chest that opens and what comes out of it have their sounds", function()
		local engine, _, ana = start({
			Data = play.savedData(1, { Version = 2, Stock = { BronzeChest = 2, Ticket = 10 } }),
		}, { { UserId = 1 } })
		play.dismiss(engine, ana)
		local content = play.open(engine, ana, "Chests").Content
		heard(ana)
		ana:Click(content.ChestsPage.BronzeChest.Open)
		engine:Run(0.6)
		check.equal(heard(ana).Open, nil, "it is still closed")
		engine:Run(3)
		local sounds = heard(ana)
		check.equal(sounds.Open, 1, "the lid")
		check.equal(sounds.Prize, 1, "the prize")
		play.dismiss(engine, ana)

		-- Whoever does not want to wait only hears what comes out.
		ana:Click(content.ChestsPage.BronzeChest.Open)
		engine:Run(0.4)
		heard(ana)
		ana:Click(play.canvas(ana).Reward)
		engine:Run(2)
		sounds = heard(ana)
		check.equal(sounds.Open, nil, "the lid, after skipping it")
		check.equal(sounds.Prize, 1, "the prize, after skipping the chest")
		play.dismiss(engine, ana)

		ana:Click(content.GachaTab)
		engine:Run(0.5)
		heard(ana)
		ana:Click(content.GachaPage.Turns.Pull10)
		engine:Run(6)
		sounds = heard(ana)
		check.equal(sounds.Open, 1, "the capsules")
		check.equal(sounds.Prize, 10, "one by one")
		checkQuiet(engine)
	end)

	test("a round is heard when it starts, when the border begins to move and when it is won", function()
		local engine, server, ana, beto, carla = start({
			Changes = { { "Modes", "AfterSeconds = 30", "AfterSeconds = 3" } },
		}, { {}, {}, {} })
		for _, client in { ana, beto, carla } do
			play.dismiss(engine, client)
			client:Click(play.canvas(client).Menu.LastCell)
		end
		engine:Run(1)
		ana:Click(play.canvas(ana).Menu.Play)
		beto:Click(play.canvas(beto).Menu.Play)
		engine:Run(5)
		check.equal(heard(ana).Round, nil, "it has not started")
		engine:Run(6)
		check.equal(heard(ana).Round, 1, "the start")
		play.stop(ana)
		play.stop(beto)
		engine:Run(3)
		check.equal(heard(ana).Round, 1, "the border")
		local told = false
		for _, label in play.canvas(ana):GetChildren() do
			told = told or (label.Name == "News" and label.Visible and label.Text == "The arena starts to close in")
		end
		check.that(told, "nobody has told that the border moves")

		play.put(server, ana, { 0, 0, 900 })
		play.put(server, beto, { 90, 0, 40 })
		engine:Run(1)
		heard(beto)
		play.move(server, beto, 4, 0)
		engine:Run(2)
		check.equal(heard(ana).Victory, 1, "the victory")
		local sounds = heard(beto)
		check.equal(sounds.Lost, 1)
		check.equal(sounds.Victory, nil, "Beto has not won")
		check.equal(heard(carla).Round, nil, "Carla was only looking")
		checkQuiet(engine)
	end)

	test("eating sounds higher and higher while it does not stop", function()
		local engine, _, ana = start({}, { {} })
		play.join(engine, ana)
		local pitches = {}
		local voices = {}
		for _, sound in soundsOf(ana).Effects:GetChildren() do
			if sound.Name == "Eat" then
				voices[sound] = sound.PlaybackSpeed
			end
		end
		ana:OnFrame(function()
			for sound, before in voices do
				if sound.PlaybackSpeed ~= before then
					voices[sound] = sound.PlaybackSpeed
					table.insert(pitches, sound.PlaybackSpeed)
				end
			end
		end)
		play.hunt(ana)
		engine:Run(12)
		check.that(#pitches > 10, `only {#pitches} bites have been heard`)
		check.equal(ana.Played.Eat, #pitches)
		local highest = 0
		for _, pitch in pitches do
			highest = math.max(highest, pitch)
			check.between(pitch, 1.5 * 0.8 - 0.01, 1.5 * 1.36 * 1.2 + 0.01)
		end
		check.that(highest > 1.5 * 1.2, "it never gets higher")
		checkQuiet(engine)
	end)

	test("what happens to others sounds softer, and nothing when it is far away", function()
		local engine, server, ana, beto, carla = start({ Pellets = 0 }, { {}, {}, {} })
		play.join(engine, ana, beto, carla)
		local function loudest(): number
			local volume = 0
			for _, sound in soundsOf(ana).Effects:GetChildren() do
				if sound.Name == "Absorb" then
					volume = math.max(volume, sound.Volume)
					sound.Volume = 0
				end
			end
			return volume
		end
		local volumes = {}
		for index, x in { 0, 70, 400 } do
			play.put(server, ana, { 0, 40, 60 })
			play.put(server, beto, { x, 0, 400 })
			engine:Run(1)
			if not play.colony(server, carla) then
				play.join(engine, carla)
			end
			play.put(server, carla, { x + 45, 0, 100 })
			engine:Run(1)
			loudest()
			play.move(server, carla, x + 5, 0)
			engine:Run(0.5)
			volumes[index] = loudest()
			engine:Run(3)
		end
		check.that(volumes[1] > 0.1, `volume in the middle of the screen: {volumes[1]}`)
		check.that(volumes[2] < volumes[1], "distance changes nothing")
		check.equal(volumes[3], 0, "volume out of the screen")
	end)

	test("the settings change the volume of the effects and of the music", function()
		local engine, _, ana = start({}, { {} })
		local groups = soundsOf(ana)
		engine:Run(0.5)
		check.near(groups.Effects.Volume, 0.8, 1e-6)
		check.near(groups.Music.Volume, 0.5, 1e-6)
		local profile = ana:Require("Client/Controllers/ProfileController")
		profile:Choose("Effects", 0)
		profile:Choose("Music", 100)
		engine:Run(0.1)
		check.equal(groups.Effects.Volume, 0)
		check.equal(groups.Music.Volume, 1)
		for _, group in groups:GetChildren() do
			for _, sound in group:GetChildren() do
				check.equal(sound.SoundGroup, group, `group of {sound.Name}`)
			end
		end
	end)

	test("a whirlpool is heard when it is near", function()
		local engine, server, ana = start({ Hazards = true, Pellets = 0 }, { {} })
		play.join(engine, ana)
		local loop = soundsOf(ana).Effects.Whirlpool
		check.equal(loop.Looped, true)
		check.equal(ana.Played.Whirlpool, 1, "the loop has not started")
		local Whirlpools = ana:Require("Shared/Simulation/Whirlpools")
		local function goTo(share: number)
			local x, z = Whirlpools.place(play.arena(server).Ground, 1, play.serverWorld(server).Tick)
			play.put(server, ana, { x * share, z * share, 60 })
			engine:Run(2)
		end
		goTo(0.95)
		local near = loop.Volume
		goTo(0)
		local far = loop.Volume
		check.that(near > 0.2, `next to it its volume is only {near}`)
		check.that(far < near * 0.3, `far away its volume is {far}`)
		checkQuiet(engine)
	end)
end
