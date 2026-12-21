--!strict
--[[
	CellView
	The body of one cell: a faint halo, a dark membrane, the body, a nucleus that leans
	where the cell is heading and a small highlight, plus the owner's name.

	Every layer is a flat disc at its own height. The camera has perspective, so something
	higher would look bigger and farther from the centre; Draw compensates for it and each
	disc appears exactly where the simulation says, whatever its height.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local CellMath = require(Shared.Simulation.CellMath)

local Parts = require(script.Parent.Parts)
local create = require(script.Parent.create)

local THEME = Config.Theme
local STYLE = THEME.CellStyle
local FLOOR_Y = Config.Arena.FloorY
local MAX_SPEED = CellMath.maxSpeed(Config.Cell.StartMass)

local WHITE = Color3.new(1, 1, 1)
local THICKNESS = 0.05
local SIZE_TOLERANCE = 0.002 -- relative change of size too small to be worth applying

local APPEAR_SECONDS = 0.4
local VANISH_SECONDS = 0.2
local GROWTH_RATE = 10 -- how quickly the drawn radius follows the real one (1 / seconds)
local LEAN_RATE = 7
local DRIFT = 0.035 -- idle movement of the nucleus, as a fraction of the radius

type LayerStyle = { Name: string, Radius: number, Transparency: number, Discs: number }
type Layer = { Style: LayerStyle, Parts: { Part }, Diameter: number }

-- From bottom to top. The big layers use several discs to look rounder (see Parts).
local LAYERS: { LayerStyle } = {
	{ Name = "Halo", Radius = STYLE.Halo, Transparency = STYLE.HaloTransparency, Discs = 3 },
	{ Name = "Membrane", Radius = 1, Transparency = 0, Discs = 3 },
	{ Name = "Body", Radius = STYLE.Body, Transparency = 0, Discs = 3 },
	{ Name = "Core", Radius = STYLE.Core, Transparency = 0, Discs = 1 },
	{ Name = "Gloss", Radius = STYLE.Gloss, Transparency = STYLE.GlossTransparency, Discs = 1 },
}

-- What is common to all the cells drawn in one frame.
export type Frame = {
	-- Filled by Draw: every part with its new position, for BulkMoveTo.
	Parts: { BasePart },
	Places: { CFrame },
	-- The camera is over (CameraX, CameraZ), `Altitude` studs above the floor.
	CameraX: number,
	CameraZ: number,
	Altitude: number,
	HaloHeight: number, -- over the floor
	Step: number, -- distance between layers
	TextSize: number, -- of the names, in pixels
}

export type Subject = {
	Id: number,
	Name: string,
	Color: Color3,
	IsOwn: boolean,
	X: number,
	Z: number,
	VX: number,
	VZ: number,
	Radius: number,
}

local CellView = {
	-- Heights needed by one cell, in steps. The halo stays on the floor, under all cells.
	STEPS = #LAYERS,
}
CellView.__index = CellView

export type CellView = typeof(setmetatable(
	{} :: {
		Id: number, -- of the cell being drawn
		Radius: number, -- radius being drawn
		_container: Folder,
		_layers: { Layer },
		_billboard: BillboardGui,
		_label: TextLabel,
		_textSize: number,
		_subject: Subject,
		_age: number,
		_vanishing: number?, -- seconds since the cell disappeared
		_bodyRadius: number,
		_leanX: number,
		_leanZ: number,
		_phase: number,
	},
	CellView
))

function CellView.new(subject: Subject): CellView
	local container = Instance.new("Folder")
	local layers: { Layer } = {}
	for index, style in LAYERS do
		local parts = table.create(style.Discs) :: { Part }
		for disc = 1, style.Discs do
			local part = Parts.disc(style.Name, WHITE)
			part.Transparency = style.Transparency
			part.Parent = container
			parts[disc] = part
		end
		layers[index] = { Style = style, Parts = parts, Diameter = 0 }
	end

	local label: TextLabel = create("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Font = THEME.Fonts.Strong,
		TextColor3 = THEME.Ui.Text,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, {
		create("UIStroke", { Color = THEME.Arena.Void, Thickness = 1.5, Transparency = 0.35 }),
	})
	local billboard: BillboardGui = create("BillboardGui", {
		Name = "NameTag",
		SizeOffset = Vector2.new(0, -0.5), -- hangs from its upper edge
		LightInfluence = 0,
	}, { label })
	billboard.Parent = layers[2].Parts[1]

	local self = setmetatable({
		Id = subject.Id,
		Radius = 0,
		_container = container,
		_layers = layers,
		_billboard = billboard,
		_label = label,
		_textSize = 0,
		_subject = subject,
		_age = 0,
		_vanishing = nil :: number?,
		_bodyRadius = 0,
		_leanX = 0,
		_leanZ = 0,
		_phase = 0,
	}, CellView)
	self:Show(subject)
	return self
end

-- Starts drawing `subject`. Views are reused, so everything is set again here.
function CellView.Show(self: CellView, subject: Subject)
	self.Id = subject.Id
	self._subject = subject
	self._age = 0
	self._vanishing = nil
	self._bodyRadius = subject.Radius
	self._leanX, self._leanZ = 0, 0
	self._phase = math.random() * 2 * math.pi

	local color = subject.Color
	local colors = {
		Halo = color,
		Membrane = color:Lerp(THEME.Arena.Void, STYLE.MembraneShade),
		Body = color,
		Core = color:Lerp(WHITE, STYLE.CoreTint),
		Gloss = WHITE,
	}
	for _, layer in self._layers do
		for _, part in layer.Parts do
			part.Color = colors[layer.Style.Name]
		end
	end
	for _, part in self._layers[1].Parts do
		part.Transparency = if subject.IsOwn then STYLE.OwnHaloTransparency else STYLE.HaloTransparency
	end
	self._label.Text = subject.Name
	self._container.Name = `Cell {subject.Name}`
end

function CellView.Vanish(self: CellView)
	self._vanishing = 0
end

function CellView.SetParent(self: CellView, parent: Instance?)
	self._container.Parent = parent
end

-- Overshoots a little before settling, for a lively appearance.
local function appearScale(progress: number): number
	local rest = math.min(progress, 1) - 1
	return 1 + 2.4 * rest ^ 3 + 1.4 * rest ^ 2
end

-- Advances the animations. Returns false once the cell has completely vanished.
function CellView.Animate(self: CellView, dt: number): boolean
	local subject = self._subject
	self._age += dt
	self._bodyRadius += (subject.Radius - self._bodyRadius) * (1 - math.exp(-GROWTH_RATE * dt))

	local scale = appearScale(self._age / APPEAR_SECONDS)
	if self._vanishing then
		self._vanishing += dt
		scale *= math.max(1 - self._vanishing / VANISH_SECONDS, 0)
	end
	self.Radius = self._bodyRadius * scale

	local blend = 1 - math.exp(-LEAN_RATE * dt)
	self._leanX += (subject.VX / MAX_SPEED - self._leanX) * blend
	self._leanZ += (subject.VZ / MAX_SPEED - self._leanZ) * blend
	return self._vanishing == nil or self._vanishing < VANISH_SECONDS
end

-- `height` is the height over the floor of the lowest opaque layer of this cell.
function CellView.Draw(self: CellView, frame: Frame, height: number)
	local subject = self._subject
	local radius = self.Radius
	local cameraX, cameraZ = frame.CameraX, frame.CameraZ
	for index, layer in self._layers do
		local style = layer.Style
		local x, z = subject.X, subject.Z
		if style.Name == "Core" then
			local time = self._age + self._phase
			x += (self._leanX * STYLE.CoreLean + math.sin(time * 1.1) * DRIFT) * radius
			z += (self._leanZ * STYLE.CoreLean + math.cos(time * 0.8) * DRIFT) * radius
		elseif style.Name == "Gloss" then
			x -= STYLE.GlossOffset * radius
			z -= STYLE.GlossOffset * radius
		end

		local layerHeight = if index == 1 then frame.HaloHeight else height + (index - 2) * frame.Step
		local perspective = 1 - layerHeight / frame.Altitude
		local diameter = math.max(2 * radius * style.Radius * perspective, 0.05)
		local resized = math.abs(diameter - layer.Diameter) > SIZE_TOLERANCE * diameter
		if resized then
			layer.Diameter = diameter
		end
		local place = CFrame.new(
			cameraX + (x - cameraX) * perspective,
			FLOOR_Y + layerHeight - THICKNESS / 2,
			cameraZ + (z - cameraZ) * perspective
		)
		for disc, part in layer.Parts do
			if resized then
				part.Size = Parts.discSize(diameter / 2, THICKNESS)
			end
			table.insert(frame.Parts, part)
			table.insert(frame.Places, place * Parts.DISC_TURNS[disc])
		end
		if resized and style.Name == "Membrane" then
			self._billboard.StudsOffset = Vector3.new(0, -diameter / 2 * STYLE.NameOffset, 0)
		end
	end

	if frame.TextSize ~= self._textSize then
		self._textSize = frame.TextSize
		self._label.TextSize = frame.TextSize
		self._billboard.Size = UDim2.fromOffset(frame.TextSize * 14, frame.TextSize * 1.6)
	end
end

return CellView
