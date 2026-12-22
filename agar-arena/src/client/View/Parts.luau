--!strict
--[[
	Parts
	Creates the only two shapes in the game, both seen from above: boxes and flat discs.
	They are decoration that lives on this client: anchored and invisible to physics.

	A Cylinder part is not a perfect circle but a 24-sided shape. Small discs look fine,
	large ones show their corners, so those are drawn with up to three cylinders in the
	same place, each turned a little.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

-- A cylinder lies on its side; this turns its round face to the camera.
local FACE_UP = CFrame.Angles(0, 0, math.pi / 2)

local Parts = {
	-- As thin as possible: away from the centre of the screen their sides are visible.
	THICKNESS = 0.05,

	-- Orientation of each cylinder of a disc.
	DISC_TURNS = table.freeze({
		FACE_UP,
		CFrame.Angles(0, math.rad(24), 0) * FACE_UP,
		CFrame.Angles(0, math.rad(48), 0) * FACE_UP,
	}),

	-- Where the parts that are not being used wait: outside every view, which is cheaper
	-- than taking them out of the Workspace.
	PARKED = CFrame.new(5000, Config.Arena.FloorY, 0),
}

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
	part.CFrame = Parts.PARKED
	return part
end

function Parts.box(name: string, color: Color3, neon: boolean?): Part
	return create(name, Enum.PartType.Block, color, neon)
end

function Parts.disc(name: string, color: Color3, neon: boolean?): Part
	return create(name, Enum.PartType.Cylinder, color, neon)
end

function Parts.discSize(radius: number): Vector3
	return Vector3.new(Parts.THICKNESS, radius * 2, radius * 2)
end

return Parts
