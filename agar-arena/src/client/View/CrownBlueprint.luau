--!strict
--[[
	CrownBlueprint
	The crown, as a list of shapes: the same data serves for the one over the king and for
	the pictures of the interface. It is one unit wide; X grows to the right and Z downwards.
]]

export type CrownShape = {
	Round: boolean,
	X: number,
	Z: number,
	Width: number,
	Length: number,
	Angle: number, -- degrees
	Jewel: boolean,
	Layer: number,
}

local function box(x: number, z: number, width: number, length: number, angle: number): CrownShape
	return { Round = false, X = x, Z = z, Width = width, Length = length, Angle = angle, Jewel = false, Layer = 1 }
end

local function jewel(x: number, z: number, diameter: number): CrownShape
	return { Round = true, X = x, Z = z, Width = diameter, Length = diameter, Angle = 0, Jewel = true, Layer = 2 }
end

local SHAPES: { CrownShape } = {
	box(0, 0.22, 0.9, 0.26, 0),
	box(-0.3, 0.06, 0.29, 0.29, 45),
	box(0, -0.02, 0.36, 0.36, 45),
	box(0.3, 0.06, 0.29, 0.29, 45),
	jewel(-0.43, -0.14, 0.14),
	jewel(0, -0.26, 0.16),
	jewel(0.43, -0.14, 0.14),
	jewel(0, 0.24, 0.13),
}

return SHAPES
