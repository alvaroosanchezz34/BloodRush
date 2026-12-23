--!strict
--[[
	checkModes
	The part of ConfigValidator about the ways to play.
]]

local Shared = script.Parent.Parent
local SnapshotCodec = require(Shared.Net.SnapshotCodec)
local CellId = require(Shared.Simulation.CellId)

local checkNumber = require(script.Parent.checkNumber)

type Check = checkNumber.Check

local function checkRound(mode: any, check: Check)
	local round, name = mode.Round, `Modes.{mode.Id}.Round`
	checkNumber(check, `{name}.Seconds`, round.Seconds, 30, 3600)
	checkNumber(check, `{name}.PauseSeconds`, round.PauseSeconds, 1, 120)
	checkNumber(check, `{name}.GatherSeconds`, round.GatherSeconds, 0, 120)
	checkNumber(check, `{name}.JoinSeconds`, round.JoinSeconds, 0, round.Seconds)
	check(
		round.LastStanding or mode.Teams > 0,
		`{name}.LastStanding must be true: without teams there is nobody to add up at the end`
	)
	check(
		not round.LastStanding or mode.Mercy == 0,
		`Modes.{mode.Id}.Mercy must be 0: the best way of being the last one would be not to eat`
	)
	check(#round.Prizes > 0, `{name}.Prizes must not be empty`)
	for place, prize in round.Prizes do
		check(
			prize >= 0 and prize <= (round.Prizes[place - 1] or math.huge),
			`{name}.Prizes[{place}] must not be negative nor more than the one before`
		)
	end
	local closing = round.Closing
	if closing then
		check(
			closing.Radius > 0 and closing.Radius < mode.Radius,
			`{name}.Closing.Radius must be smaller than the one of the arena`
		)
		check(mode.Whirlpools == 0, `{name}.Closing would leave whirlpools outside of the arena`)
		check(
			closing.AfterSeconds >= 0
				and closing.Seconds > 0
				and closing.AfterSeconds + closing.Seconds <= round.Seconds,
			`{name}.Closing must have finished when the round ends`
		)
	end
end

return function(config: any, check: Check)
	local cell, hazards, theme = config.Cell, config.Hazards, config.Theme
	local known: { [string]: boolean } = {}
	check(#config.Modes >= 1 and #config.Modes <= 255, "Config.Modes must have between 1 and 255 modes")
	for index, mode in config.Modes do
		local function number(field: string, min: number, max: number, isWhole: boolean?): boolean
			return checkNumber(check, `Modes.{mode.Id}.{field}`, mode[field], min, max, isWhole)
		end
		check(not known[mode.Id], `Config.Modes has two modes called {mode.Id}`)
		known[mode.Id] = true

		number("Food", 0, 1)
		number("Crystals", 0, hazards.Crystals.Count, true)
		number("Whirlpools", 0, #hazards.Whirlpools.Orbits, true)
		number("Population", 0, config.Game.MaxPlayers, true)
		number("Speed", 0.1, 4)
		number("Merge", 0, 10)
		number("Decay", 0, 50)
		number("Experience", 0, 10)
		number("Cup", 0, 10)
		number("Mercy", 0, 50)
		number("Teams", 0, #theme.Teams, true)
		check(mode.Teams ~= 1, `Modes.{mode.Id}.Teams cannot be 1: nobody could absorb anybody`)
		check(type(mode.ShowsParty) == "boolean", `Modes.{mode.Id}.ShowsParty must be true or false`)
		if number("Radius", 100, config.Arena.Radius) and number("StartMass", cell.StartMass, cell.MaxMass) then
			local startRadius = cell.RadiusScale * math.sqrt(mode.StartMass)
			check(
				startRadius + cell.Spawn.BorderMargin < mode.Radius,
				`Cell.Spawn.BorderMargin leaves no room for spawning in Modes.{mode.Id}`
			)
			-- Below 1 they would be smaller than a new player.
			number("WildMass", 1, cell.MaxMass / mode.StartMass)
		end
		-- The four that are left are for the cells of a new life, whose ids have to be others.
		if number("MaxPieces", 1, CellId.SLOTS - 4, true) then
			check(
				SnapshotCodec.size(mode.MaxPieces, 1) <= config.Net.MaxPacketBytes,
				`Modes.{mode.Id}.MaxPieces does not fit in one snapshot packet (Net.MaxPacketBytes)`
			)
		end

		local palette = theme.Arenas[mode.Id]
		check(
			palette ~= nil and #palette.Aurora >= 2,
			`Theme.Arenas.{mode.Id} needs its colours, two of Aurora at least`
		)
		if mode.Round then
			checkRound(mode, check)
			check(index > 1, "the first mode must not have rounds: everybody starts in it and nobody should wait")
		end
	end
end
