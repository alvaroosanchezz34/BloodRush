--!strict
--[[
	ArenaController
	Builds the arena when the client starts. It is created here and not on the server
	because it is pure decoration: the simulation only knows a radius.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local Workspace = game:GetService("Workspace")

local Config = require(ReplicatedStorage.Shared.Config)

local ArenaBlueprint = require(script.Parent.Parent.View.ArenaBlueprint)
local Parts = require(script.Parent.Parent.View.Parts)

local ArenaController = {
	Priority = 5,
}

function ArenaController.Init(_self: any)
	local arena = Instance.new("Folder")
	arena.Name = "Arena"
	for _, piece in ArenaBlueprint.build() do
		local top = Config.Arena.FloorY + piece.Level * ArenaBlueprint.LEVEL
		local place = CFrame.new(piece.X, top - Parts.THICKNESS / 2, piece.Z) * CFrame.Angles(0, piece.Angle, 0)
		if piece.Round then
			for _, turn in Parts.DISC_TURNS do
				local part = Parts.disc(piece.Name, piece.Color, piece.Neon)
				part.Size = Parts.discSize(piece.SizeX / 2)
				part.CFrame = place * turn
				part.Parent = arena
			end
		else
			local part = Parts.box(piece.Name, piece.Color, piece.Neon)
			part.Size = Vector3.new(piece.SizeX, Parts.THICKNESS, piece.SizeZ)
			part.CFrame = place
			part.Parent = arena
		end
	end
	arena.Parent = Workspace
end

return ArenaController
