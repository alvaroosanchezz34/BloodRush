--!strict
--[[
	Config.Cell
	How mass turns into size and speed, and where new cells appear.
	Mass has no unit; distances are studs and speeds are studs per second.
]]

return {
	StartMass = 20,
	MaxMass = 12000,

	-- radius = RadiusScale * sqrt(mass), so the area on screen is proportional to mass.
	RadiusScale = 0.9,

	-- speed = BaseSpeed * (mass / StartMass) ^ -SpeedExponent, never below MinSpeed.
	BaseSpeed = 42,
	SpeedExponent = 0.2,
	MinSpeed = 10,

	-- How quickly velocity follows the input (1 / seconds). Higher is snappier.
	Response = 9,

	Spawn = {
		ClearDistance = 60, -- wanted gap between a new cell and any other cell
		BorderMargin = 40, -- wanted gap between a new cell and the border
		Attempts = 24, -- random candidates tried before accepting the best one
	},
}
