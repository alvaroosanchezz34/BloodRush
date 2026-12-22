--!strict
--[[
	Config.Bots
	Wild cells: they keep the arena alive when there are few players, and leave as players
	arrive. They follow the same rules and see no more than a player does. They are
	presented as creatures, never as people.
]]

return {
	Enabled = true,
	Total = 24, -- wild cells and players together; never more than Game.MaxPlayers

	RespawnSeconds = { Min = 3, Max = 9 },
	StartMass = { Min = 20, Max = 120 }, -- so that they are not all the same

	-- Each one decides what to do every few ticks.
	ThinkTicks = 6,
	Sight = 0.75, -- how far they see, compared with a player of the same size

	-- Each one has its own character, so there is always somebody to chase and somebody to
	-- run away from.
	Courage = { Min = 0.35, Max = 0.9 }, -- chance to split in order to catch somebody
	Caution = { Min = 0.2, Max = 1 }, -- 1 runs away in time; the lower, the easier to catch
	CarelessSeconds = 300, -- they lose that caution little by little, all of it after this time
	Ambition = { Min = 40, Max = 1400 }, -- mass that is enough for it; most want little

	Names = {
		"Ameba",
		"Rotifer",
		"Diatom",
		"Volvox",
		"Euglena",
		"Stentor",
		"Paramecium",
		"Vorticella",
		"Radiolaria",
		"Copepod",
		"Hydra",
		"Tardigrade",
		"Plankton",
		"Didinium",
		"Heliozoa",
		"Spirogyra",
		"Noctiluca",
		"Foram",
		"Chlorella",
		"Krill",
		"Nauplius",
		"Cyclops",
		"Lacrymaria",
		"Actinia",
	},
}
