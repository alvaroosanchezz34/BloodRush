--!strict
--[[
	Parts
	Creates the only two shapes in the game, both seen from above: boxes and flat discs.
	They are decoration that lives on this client: anchored and invisible to physics.

	A Cylinder part is not a perfect circle but a 24-sided shape. Small discs look fine,
	large ones show their corners, so those are drawn with three cylinders in the same
	place, each turned a little.
]]

local Parts = {}

-- A cylinder lies on its side; this turns its round face to the camera.
local FACE_UP = CFrame.Angles(0, 0, math.pi / 2)

-- Orientation of each cylinder of a disc.
Parts.DISC_TURNS = table.freeze({
	FACE_UP,
	CFrame.Angles(0, math.rad(24), 0) * FACE_UP,
	CFrame.Angles(0, math.rad(48), 0) * FACE_UP,
})

local function create(name: string, shape: Enum.PartType, color: Color3, neon: boolean?): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = shape
	part.Color = color
	part.Material = if neon then Enum.Material.Neon else Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	return part
end

function Parts.box(name: string, color: Color3, neon: boolean?): Part
	return create(name, Enum.PartType.Block, color, neon)
end

function Parts.disc(name: string, color: Color3, neon: boolean?): Part
	return create(name, Enum.PartType.Cylinder, color, neon)
end

function Parts.discSize(radius: number, thickness: number): Vector3
	return Vector3.new(thickness, radius * 2, radius * 2)
end

return Parts
