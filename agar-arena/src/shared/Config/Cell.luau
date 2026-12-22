--!strict
--[[
	Config.Cell
	How mass turns into size and speed, and everything that a player can do with their
	cells. Mass has no unit; distances are studs and speeds are studs per second.
]]

return {
	StartMass = 20,
	MaxMass = 12000, -- of one cell

	-- radius = RadiusScale * sqrt(mass), so the area on screen is proportional to mass.
	RadiusScale = 0.9,

	-- speed = BaseSpeed * (mass / StartMass) ^ -SpeedExponent, never below MinSpeed.
	BaseSpeed = 42,
	SpeedExponent = 0.2,
	MinSpeed = 10,

	-- How quickly velocity follows the input (1 / seconds). Higher is snappier.
	Response = 9,

	-- A cell slows down as it gets close to the place where its player points. Distances
	-- from its centre, in radii.
	Deadzone = 0.2, -- closer than this it stops
	FullSpeed = 1.6, -- farther than this it moves at full speed

	-- Fraction of the mass above StartMass that a cell loses every second. The bigger it
	-- is, the more it has to eat to stay the same.
	DecayRate = 0.002,

	Spawn = {
		ClearDistance = 60, -- wanted gap between a new cell and any other cell or danger
		BorderMargin = 40, -- wanted gap between a new cell and the border
		Attempts = 24, -- random candidates tried before accepting the best one
		ShieldSeconds = 4, -- during which it cannot absorb anybody nor be absorbed
	},

	-- A cell absorbs a smaller one when it has MassRatio times its mass and covers it up to
	-- a little beyond its centre. Cover is a fraction of the radius of the smaller one.
	Absorb = {
		MassRatio = 1.25,
		Cover = 0.3,
	},

	-- Dividing in two halves. One of them is launched forwards.
	Split = {
		MaxPieces = 8, -- cells that a player can have at once
		MinMass = 40, -- that a cell needs to divide
		LaunchDistance = 42, -- studs that the launched half travels...
		LaunchPerRadius = 3, -- ...plus this many times its radius
		LaunchDrag = 3.5, -- how quickly the launch fades (1 / seconds)
	},

	-- The cells of a player push each other until enough time has passed; then they
	-- attract each other and become one again.
	Merge = {
		Seconds = 10,
		SecondsPerRadius = 0.25, -- bigger cells take longer
		Push = 0.75, -- fraction of the overlap undone on every tick...
		PushSpeed = 90, -- ...without going faster than this, in studs per second
		Attraction = 16, -- studs per second
	},

	-- Throwing a little mass forwards, as a pellet that anybody can eat (Config.Food).
	Throw = {
		MinMass = 34, -- that a cell needs to throw
		Cost = 12,
		Distance = 46, -- from the edge of the cell
		FlightTicks = 14,
		CooldownTicks = 4,
	},
}
