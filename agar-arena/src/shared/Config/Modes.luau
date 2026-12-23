--!strict
--[[
	Config.Modes
	The ways to play. Every server has an arena for each one of them, and players choose
	where to go in the menu. Everybody starts in the first one.

	Here is only what changes from one to another: all of them share the rules of Cell,
	Food and Hazards. The Id is part of the names of their texts and of their colours
	(Theme.Modes), and is saved with the progress of the players: never change it.
]]

export type Closing = {
	AfterSeconds: number, -- from the start of the round until the border begins to move
	Seconds: number, -- that it takes to stop
	Radius: number, -- at the end
}

export type Round = {
	Seconds: number, -- the most that it lasts
	PauseSeconds: number, -- with the result on screen, before the next one
	-- true: whoever is absorbed does not come back, and the last one wins. false: the team
	-- with most mass at the end wins.
	LastStanding: boolean,
	GatherSeconds: number, -- countdown since somebody wants to play
	JoinSeconds: number, -- after the start, during which it is still possible to get in
	Closing: Closing?,
	-- Experience for the first place, the second one... Of a team, for each member that has
	-- been playing at least half of the round.
	Prizes: { number },
}

export type Mode = {
	Id: string,
	Radius: number, -- of the arena; never more than Arena.Radius
	Food: number, -- fraction of Food.Count that is in the arena
	Crystals: number, -- how many of Hazards.Crystals.Count
	Whirlpools: number, -- how many of Hazards.Whirlpools.Orbits
	Population: number, -- players and wild cells together; players always fit
	StartMass: number, -- of the cells of a player
	WildMass: number, -- the most that a wild cell appears with, times StartMass
	-- Times StartMass that a player has to weigh, at some moment of a life, before the wild
	-- cells go after them. More for whoever is new: Guide.Mercy.
	Mercy: number,
	MaxPieces: number, -- cells that each one can have at once
	Speed: number, -- times the usual one
	Merge: number, -- times the usual wait before joining again
	Decay: number, -- times the usual loss of mass of the big ones
	Experience: number, -- times the usual one
	Ranked: boolean, -- whether it counts for the biggest cells ever
	Cup: number, -- points for the weekly cup, times the usual ones (see Config.Cup)
	ShowsParty: boolean, -- the members of a group see on the map where the others are
	Teams: number, -- 0: everybody for themselves
	Round: Round?, -- nil: it never ends
}

local LIST: { Mode } = {
	{
		Id = "Classic",
		Radius = 500,
		Food = 1,
		Crystals = 16,
		Whirlpools = 3,
		Population = 24,
		StartMass = 20,
		WildMass = 6,
		Mercy = 3,
		MaxPieces = 8,
		Speed = 1,
		Merge = 1,
		Decay = 1,
		Experience = 1,
		Ranked = true,
		Cup = 1,
		ShowsParty = true,
		Teams = 0,
		Round = nil,
	},
	{
		Id = "Teams",
		Radius = 500,
		Food = 1,
		Crystals = 16,
		Whirlpools = 3,
		Population = 24,
		StartMass = 30,
		WildMass = 4,
		Mercy = 2,
		MaxPieces = 8,
		Speed = 1,
		Merge = 1,
		Decay = 1,
		Experience = 1,
		Ranked = false,
		Cup = 1.5, -- a life never lasts more than the round
		ShowsParty = true,
		Teams = 3,
		Round = {
			Seconds = 360,
			PauseSeconds = 12,
			LastStanding = false,
			GatherSeconds = 0,
			JoinSeconds = 360,
			Closing = nil,
			Prizes = { 120, 40 },
		},
	},
	{
		Id = "LastCell",
		Radius = 420,
		Food = 1,
		Crystals = 12,
		Whirlpools = 0,
		Population = 24,
		StartMass = 40,
		WildMass = 1.25,
		Mercy = 0, -- the last one wins: nobody should gain anything by not eating
		MaxPieces = 8,
		Speed = 1.1,
		Merge = 0.7,
		Decay = 1,
		Experience = 1,
		Ranked = false,
		Cup = 1.5,
		ShowsParty = false, -- knowing where a friend is decides too much when nobody comes back
		Teams = 0,
		Round = {
			Seconds = 200,
			PauseSeconds = 9,
			LastStanding = true,
			GatherSeconds = 10,
			JoinSeconds = 20,
			Closing = { AfterSeconds = 30, Seconds = 130, Radius = 70 },
			Prizes = { 200, 120, 80, 60, 60, 40, 40, 40, 25, 25 },
		},
	},
	{
		Id = "Frenzy",
		Radius = 340,
		Food = 0.8,
		Crystals = 10,
		Whirlpools = 2,
		Population = 20,
		StartMass = 60,
		WildMass = 4,
		Mercy = 1.5,
		MaxPieces = 12,
		Speed = 1.3,
		Merge = 0.35,
		Decay = 8,
		Experience = 1.5, -- nobody gets as big as in the others
		Ranked = false,
		Cup = 1,
		ShowsParty = true,
		Teams = 0,
		Round = nil,
	},
}

return LIST
