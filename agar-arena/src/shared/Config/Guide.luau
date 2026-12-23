--!strict
--[[
	Config.Guide
	How the game explains itself to somebody who has just arrived: one thing at a time, and
	only when it is about to be useful.
]]

return {
	PlaysAtOnce = true, -- the first time, without going through the menu
	ProfileSeconds = 2.5, -- that the menu waits to know whether it is the first time

	NewLives = 3, -- the lives in which the game explains itself
	Mercy = 2.5, -- in them, the wild cells wait for this many times the usual mass (Modes.Mercy)
	HintLives = 20, -- until this one, a life begins with a reminder of the keys
	HintSeconds = 7,

	TaskSeconds = 16, -- that a card waits for the player to do something
	TipSeconds = 7, -- that one stays when it is only something to know
	DoneSeconds = 1.3, -- that it stays once it has been done
	RestSeconds = 1.6, -- between two cards

	-- When each thing is explained.
	Grow = 6, -- mass that the player has won when they have understood how to eat
	SplitMass = 56, -- of a cell
	ThrowMass = 60,
	Near = 60, -- studs from the player to a crystal or to a whirlpool
}
