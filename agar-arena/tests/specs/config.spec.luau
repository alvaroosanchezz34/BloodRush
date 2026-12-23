local Engine = require("../harness/Engine")
local check = require("../harness/check")

return function(test)
	local sandbox = Engine.new():Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local ConfigValidator = sandbox:Require("Shared/ConfigValidator")

	local function clone(value: any): any
		if type(value) ~= "table" then
			return value
		end
		local copy = {}
		for key, child in value do
			copy[key] = clone(child)
		end
		return copy
	end

	-- Validates the shipped configuration after changing something of it.
	local function problemsAfter(change: (config: any) -> ()): string
		local config = clone(Config)
		change(config)
		return table.concat(ConfigValidator.validate(config), "\n")
	end

	-- The same with one value replaced.
	local function problemsWith(path: string, value: any): string
		local config = clone(Config)
		local keys = {} :: { any }
		for index, key in string.split(path, ".") do
			keys[index] = tonumber(key) or key
		end
		local parent = config
		for index = 1, #keys - 1 do
			parent = parent[keys[index]]
		end
		assert(parent[keys[#keys]] ~= nil, `{path} does not exist`)
		parent[keys[#keys]] = value
		return table.concat(ConfigValidator.validate(config), "\n")
	end

	test("the shipped configuration is valid", function()
		check.equal(table.concat(ConfigValidator.validate(Config), "\n"), "")
	end)

	test("no value can be changed at runtime", function()
		check.throws(function()
			Config.Cell.StartMass = 1
		end)
		check.throws(function()
			Config.Arena.Grid.Spacing = 1
		end)
		check.throws(function()
			Config.Food.Kinds[1].Mass = 1000
		end)
		check.throws(function()
			Config.Paints[1] = nil
		end)
		check.throws(function()
			Config.Skins[1].Unlock.Value = 0
		end)
		check.throws(function()
			table.insert(Config.Hazards.Whirlpools.Orbits, {})
		end)
		check.throws(function()
			Config.Shop.Chests[1].Odds[5] = 1
		end)
		check.throws(function()
			Config.Modes[2].Round.Prizes[1] = 1e6
		end)
	end)

	test("a wrong value is reported by name", function()
		local cases = {
			{ "Arena.Radius", -5 },
			{ "Arena.Radius", "600" },
			{ "Arena.Border.Segments", 60.5 },
			{ "Cell.BaseSpeed", 0 / 0 },
			{ "Cell.DecayRate", 0.5 },
			{ "Food.Count", 1800.5 },
			{ "Food.Attempts", 0 },
			{ "Food.Kinds[1].Mass", 0, "Food.Kinds.1.Mass" },
			{ "Food.Kinds[2].Radius", 0, "Food.Kinds.2.Radius" },
			{ "Theme.Food[3]", {}, "Theme.Food.3" },
			{ "Net.TickRate", 0 },
			{ "Camera.FieldOfView", 180 },
			{ "Input.Joystick.Deadzone", 1 },
			{ "Input.Stick.Deadzone", 0.15, "Input.Stick.Full" }, -- at full speed before it begins to count
			{ "Input.Repeat.Seconds", 0 },
			{ "Input.PreviousTab", Config.Input.Split }, -- the same buttons for two things
			{ "Guide.SplitMass", 30 }, -- before it is possible to divide
			{ "Guide.ThrowMass", 30 },
			{ "Guide.NewLives", 1.5 },
			{ "Guide.Mercy", 0.5 }, -- worse for who is new
			{ "Cell.Absorb.MassRatio", 1 },
			{ "Modes.Classic.MaxPieces", 13, "Modes.1.MaxPieces" },
			{ "Modes.Classic.Radius", 501, "Modes.1.Radius" }, -- above Arena.Radius
			{ "Modes.Classic.Food", 1.5, "Modes.1.Food" },
			{ "Modes.Classic.Crystals", 17, "Modes.1.Crystals" }, -- above Hazards.Crystals.Count
			{ "Modes.Classic.Whirlpools", 4, "Modes.1.Whirlpools" },
			{ "Modes.Classic.Population", 31, "Modes.1.Population" }, -- above MaxPlayers
			{ "Modes.Classic.StartMass", 10, "Modes.1.StartMass" }, -- below Cell.StartMass
			{ "Modes.Classic.Speed", 0, "Modes.1.Speed" },
			{ "Modes.Classic.Merge", -1, "Modes.1.Merge" },
			{ "Modes.Classic.Decay", -1, "Modes.1.Decay" },
			{ "Modes.Classic.WildMass", 0.5, "Modes.1.WildMass" }, -- smaller than a new cell
			{ "Modes.Classic.WildMass", 601, "Modes.1.WildMass" }, -- above Cell.MaxMass
			{ "Modes.Classic.Mercy", -1, "Modes.1.Mercy" },
			{ "Modes.LastCell.Mercy", 1, "Modes.3.Mercy" }, -- hiding would win the round
			{ "Modes.Teams.Teams", 9, "Modes.2.Teams" }, -- more than the colours for them
			{ "Modes.Teams.Round.Seconds", 5, "Modes.2.Round.Seconds" },
			{ "Modes.Teams.Round.JoinSeconds", 361, "Modes.2.Round.JoinSeconds" }, -- after the end
			{ "Modes.LastCell.Round.Prizes[2]", 300, "Modes.3.Round.Prizes.2" }, -- more than the winner
			{ "Shop.Gacha.Ten", Config.Shop.Gacha.Price * 10 + 1 }, -- dearer than one at a time
			{ "Shop.Gacha.FeaturedShare", 2 },
			{ "Pass.Points", 0 },
			{ "Pass.Product", -1 },
			{ "Missions.Day.Count", 7 }, -- more than the kinds that there are
			{ "Economy.SparksPerExperience", -1 },
			{ "Economy.Bonus.Weekend", -0.5 },
			{ "Bots.Wears.Hat", 1.5 },
			{ "Game.MaxPlayers", 0 },
			{ "Cell.Merge.PushSpeed", 0 },
			{ "Cell.Throw.FlightTicks", 1.5 },
			{ "Food.Thrown.Max", 5 },
			{ "Hazards.Crystals.ShardShare", 1 },
			{ "Hazards.Whirlpools.SpoutsPerSecond", 0 },
			{ "Contest.King.Margin", 0.9 },
			{ "Contest.Levels.Max", 0 },
			{ "Contest.Experience.PerMass", -1 },
			{ "Contest.SamePlayer.Times", 0 }, -- absorbing somebody would never count
			{ "Contest.SamePlayer.Seconds", 0 },
			{ "Modes.Classic.Cup", -1, "Modes.1.Cup" },
			{ "Party.MaxMembers", 7 }, -- they do not fit in its window
			{ "Cup.Lives", 0 },
			{ "Cup.Places", 101 }, -- more than what Roblox gives at once
			{ "Cup.Lists", 2 }, -- the one of this week would be cleaned too soon
			{ "Cup.RefreshSeconds", 5 },
			{ "Cup.SubmitSeconds", 1 },
			{ "Bots.ThinkTicks", 0 },
			{ "Quality.Automatic.Start", 4 },
			{ "Progress.AutosaveSeconds", 1 }, -- more requests than what Roblox allows
			{ "Progress.Attempts", 0 },
		}
		for _, case in cases do
			local name, value = case[1] :: string, case[2]
			local problems = problemsWith((case[3] or name) :: string, value)
			check.that(string.find(problems, name, 1, true), `{name} = {value} was not reported`)
		end
	end)

	test("contradictory values are reported", function()
		local cases = {
			{ "Arena.Border.Segments", 121 }, -- odd
			{ "Cell.StartMass", 20000 }, -- above MaxMass
			{ "Cell.MaxMass", 1000000 }, -- does not fit in the arena
			{ "Cell.Spawn.BorderMargin", 599 }, -- nowhere to appear
			{ "Food.MinGap", 3 }, -- the biggest pellets would overlap
			{ "Food.Kinds.1.Share", 0.5 }, -- the shares do not add up to 1
			{ "Net.InterpolationDelay", 1 }, -- shorter than the time between snapshots
			{ "Net.TargetInputLead", 7 }, -- would restart the clock all the time
			{ "Camera.BaseViewHeight", 900 }, -- above MaxViewHeight
			{ "Camera.MaxViewHeight", 1900 }, -- would show the end of the backdrop
			{ "Camera.SpawnZoomOut", 3 }, -- would show cells that are not sent
			{ "Cell.Deadzone", 5 }, -- above FullSpeed
			{ "Cell.Spawn.ShieldSeconds", 9 }, -- does not fit in a snapshot
			{ "Cell.Split.MinMass", 30 }, -- halves smaller than a new cell
			{ "Cell.Throw.MinMass", 31 }, -- the same after throwing mass
			{ "Cell.Throw.Cost", 5 }, -- would create mass out of nothing
			{ "Hazards.Whirlpools.Orbits.1.Distance", 560 }, -- out of the arena
			{ "Hazards.Whirlpools.Orbits.2.Seconds", 0 },
			{ "Bots.Courage.Min", 0.95 }, -- above Max
			{ "Bots.Caution.Min", 1.5 },
			{ "Bots.Ambition.Min", 0 },
			{ "Quality.Automatic.SlowFps", 60 }, -- above FastFps
			{ "Quality.Levels.1.Discs", 4 },
			{ "Net.RateLimits.PlayerInput.Rate", 20 }, -- fewer than ticks
			{ "Net.RateLimits.SaveChoice.Burst", 0 },
			{ "Net.MaxPacketBytes", 150 }, -- the cells of one player do not fit
			{ "Settings.1.Default", 101 }, -- above Max
			{ "Settings.1.Step", 7 }, -- never gets to Max
			{ "Modes.2.Id", "Classic" }, -- repeated
			{ "Modes.2.Teams", 1 }, -- nobody to fight against
			{ "Modes.3.Round.LastStanding", false }, -- no teams whose mass can be added up
			{ "Modes.3.Round.Closing.Radius", 420 }, -- it would not close
			{ "Modes.3.Round.Closing.Seconds", 220 }, -- still moving at the end
			{ "Modes.3.Whirlpools", 1 }, -- it would end outside
			{ "Modes.3.Round.Prizes", {} },
			{ "Theme.Arenas.Frenzy.Aurora", {} },
			{ "Skins.2.Id", "Classic" }, -- repeated
			{ "Hats.1.Id", "Classic" }, -- the same, of another kind
			{ "Skins.1.Unlock.Value", 5 }, -- nothing to wear at the beginning
			{ "Skins.3.Unlock.Kind", "Luck" }, -- nobody counts it
			{ "Skins.2.Shapes.1.Width", 2.5 }, -- bigger than the cell
			{ "Skins.2.Shapes.1.Layer", 7 },
			{ "Skins.4.Shapes.1.Look", 0.9 }, -- the eyes would leave the cell when it moves
			{ "Skins.2.Rarity", 6 },
			{ "Paints.1.Unlock.Value", 5 },
			{ "Hats.1.Width", 0 },
			{ "Hats.1.Shapes.1.Layer", 0 }, -- neither over the cell nor under it
			{ "Trails.1.Glyph", "Nothing" },
			{ "Trails.1.Gap", 0.01 }, -- too many marks
			{ "Bursts.1.Glyph", "Nothing" },
			{ "Bursts.1.Count", 100 },
			{ "Rarities.1.Refund", Config.Rarities[1].Price }, -- sparks for nothing
			{ "Rarities.1.Price", 0 },
			{ "Theme.Rarities", {} },
			{ "Theme.Chests.GoldChest", {} },
			{ "Shop.Chests.1.Odds.1", 0.5 }, -- they do not add up to 1
			{ "Shop.Chests.1.Price", 0 },
			{ "Shop.Gacha.Guarantees.1.Rarity", 6 }, -- nothing is that rare
			{ "Shop.Gacha.Collections", {} },
			{ "Shop.Offers.Day.1.Rarities", {} }, -- nothing to offer
			{ "Shop.Offers.Day.1.Discount", 1 },
			{ "Shop.Offers.Day.4.Bundles.1.Price", Config.Shop.Chests[1].Price * 3 }, -- the same as without the offer
			{ "Shop.Offers.Week.3.Bundles.1.Goods.1.Kind", "Cake" },
			{ "Shop.Packs.1.Items.1", "Royal" }, -- it does not say that it comes from there
			{ "Shop.Welcome.1.Count", 0.5 },
			{ "Pass.Tiers", 21 }, -- the last one would give nothing
			{ "Pass.Free.1.Count", 0 },
			{ "Pass.Seasons.1.Premium.1", "Royal" },
			{ "Pass.Sparks", 1e9 }, -- nobody can have that many
			{ "Missions.Day.Kinds.1.Stat", "Jumps" }, -- nobody counts them
			{ "Missions.Day.Kinds.1.Goals", { 0 } },
			{ "Economy.LevelUp.Kind", "Ticket" },
			{ "Economy.Gifts", {} },
			{ "Cup.Prizes.2.Place", 1 }, -- the same as the one before
			{ "Cup.Prizes.6.Place", 90 }, -- the last ones of the list win nothing
			{ "Cup.Prizes.1.Goods.1.Kind", "Cake" },
			{ "Cup.Prizes.1.Goods.1.Count", 0 },
			{ "Cup.Prizes.3.Place", 9 }, -- a cosmetic was for the first ten
			{ "Cup.Goals.2.Points", 1000 }, -- the same as the one before
			{ "Cup.Goals.1.Good.Kind", "Cake" },
			{ "Cup.SettleSeconds", 119 },
			{ "Cup.SubmitSeconds", 301 },
			{ "Sounds.Effects.Eat.Volume", 2 },
			{ "Sounds.Effects.Eat.Speed", 0 },
		}
		for _, case in cases do
			local path, value = case[1], case[2]
			check.that(problemsWith(path :: string, value) ~= "", `{path} = {value} was not reported`)
		end
	end)

	test("a cosmetic that nobody could get is reported", function()
		local function isReported(change: (config: any) -> ())
			check.that(problemsAfter(change) ~= "", "it was not reported")
		end
		-- Missing from its pack or from its season, or in a tier that does not exist.
		isReported(function(config)
			table.remove(config.Shop.Packs[1].Items)
		end)
		isReported(function(config)
			config.Pass.Seasons[1].Premium[20] = nil
		end)
		isReported(function(config)
			config.Pass.Seasons[1].Premium[21] = config.Pass.Seasons[1].Premium[20]
			config.Pass.Seasons[1].Premium[20] = nil
		end)
		-- Given twice.
		isReported(function(config)
			config.Pass.Seasons[1].Premium[3] = config.Pass.Seasons[1].Premium[20]
		end)
		-- A tier with nothing in it.
		isReported(function(config)
			config.Pass.Seasons[2].Free[5] = nil
		end)
	end)

	test("the month in which a season starts must be a month", function()
		local function since(index: number, month: string): string
			return problemsAfter(function(config)
				config.Pass.Seasons[index].Since = month
			end)
		end
		check.equal(since(3, "2027-09"), "")
		check.that(since(3, "2027-13") ~= "", "the month 13")
		check.that(since(3, "September") ~= "", "a name")
		check.that(since(1, "2027-09") ~= "", "until then there would be none")
	end)

	test("the first mode must be always open", function()
		check.that(
			string.find(
				problemsAfter(function(config)
					config.Modes[1].Round = clone(config.Modes[3].Round)
					config.Modes[1].Whirlpools = 0
				end),
				"the first mode must not have rounds",
				1,
				true
			),
			"it was not reported"
		)
	end)

	test("a missing translation is reported", function()
		for _, key in { "Play", "ItemGalaxy", "SettingMusic", "UnlockKingSeconds" } do
			local config = clone(Config)
			config.Text.es[key] = nil
			check.equal(table.concat(ConfigValidator.validate(config)), `Text.es.{key} is missing`)
		end
		-- These depend on a name that is somewhere else, so they are missed in every language.
		local composed = {
			"ModeFrenzy",
			"ModeTeamsText",
			"Team3",
			"RarityEpic",
			"CollectionZoo",
			"SeasonAbyss",
			"GoldChest",
			"NinjaPack",
			"MissionWins",
			"ItemGalaxy",
			"UnlockPack",
		}
		for _, key in composed do
			local config = clone(Config)
			local languages = 0
			for _, texts in config.Text do
				texts[key] = nil
				languages += 1
			end
			check.equal(#ConfigValidator.validate(config), languages, `{key} missing in every language`)
		end
	end)

	test("every language has exactly the same texts, with the same gaps to fill", function()
		local function gaps(text: string): string
			local names = {}
			for name in string.gmatch(text, "{(%w+)}") do
				table.insert(names, name)
			end
			table.sort(names)
			return table.concat(names, ",")
		end
		check.that(Config.Text.en and Config.Text.es and Config.Text.pt, "a language is missing")
		for language, texts in Config.Text do
			for key, text in Config.Text.en do
				check.that(texts[key], `{key} is missing in {language}`)
				check.equal(gaps(texts[key]), gaps(text), `gaps of {key} in {language}`)
			end
			for key in texts do
				check.that(Config.Text.en[key], `{key} is missing in English`)
			end
		end
	end)
end
