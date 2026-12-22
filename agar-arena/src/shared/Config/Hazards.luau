--!strict
--[[
	Config.Hazards
	The dangers of the arena. They only punish big cells: for the small ones a crystal is a
	shelter and a whirlpool a shortcut that throws food.
]]

return {
	-- A cell bigger than a crystal that reaches its centre breaks it and is shattered into
	-- pieces. Mass thrown at a crystal pushes it, so it can also be used as a weapon.
	Crystals = {
		Count = 16,
		Radius = 11.5, -- studs; cells with a bigger radius break it
		RegrowSeconds = 14, -- until it appears again somewhere else

		-- What it does to the cell that breaks it.
		Shards = 5, -- most pieces that come out of the cell
		ShardShare = 0.45, -- of its mass, divided between those pieces
		ShardDistance = 34, -- studs that they are launched, plus the radius of the cell
		SpillShare = 0.12, -- of its mass, that is thrown around as food
		MaxSpill = 12, -- pellets

		PushDistance = 26, -- studs that it slides when it is hit by thrown mass
		PushTicks = 18,
		Gap = 70, -- wanted distance to the closest crystal when it appears
		BorderMargin = 40,
	},

	-- Whirlpools travel around the arena. They pull cells towards their centre, where those
	-- that are too slow to escape lose mass. Their position only depends on the time.
	Whirlpools = {
		Radius = 78, -- studs; the pull is stronger towards the centre and zero at the edge
		Pull = 32, -- studs per second, at the centre
		Swirl = 26, -- studs per second around the centre
		Drain = 0.09, -- fraction of the mass above StartMass lost per second, at the centre
		-- The mass that they drain is thrown away as food, not closer than this to the edge.
		SpoutGap = 12,
		SpoutsPerSecond = 6, -- most pellets that each one throws

		-- Each one goes around the centre of the arena at Distance studs, and moves closer
		-- and farther by Sway studs. Negative seconds turn the other way.
		Orbits = {
			{ Distance = 300, Seconds = 300, Phase = 0, Sway = 75, SwaySeconds = 83 },
			{ Distance = 210, Seconds = -240, Phase = 0.45, Sway = 90, SwaySeconds = 67 },
			{ Distance = 350, Seconds = -380, Phase = 0.7, Sway = 50, SwaySeconds = 59 },
		},
	},
}
