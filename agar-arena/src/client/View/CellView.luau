--!strict
--[[
	CellView
	One cell on screen: a faint halo, a membrane, the body with the pattern of its skin, a
	nucleus that leans where the cell is heading and a small shine; plus its name and, when it
	applies, the ring that protects it, the hat and the crown.

	Every layer is a flat shape at its own height (see Canvas). Small cells are drawn with
	fewer layers: nobody can tell the difference and most cells on screen are small.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Choices = require(Shared.Progress.Choices)
local CellMath = require(Shared.Simulation.CellMath)

local Canvas = require(script.Parent.Canvas)
local CrownBlueprint = require(script.Parent.CrownBlueprint)
local Shape = require(script.Parent.Shape)
local Ui = require(script.Parent.Ui)
local Wear = require(script.Parent.Wear)
local create = require(script.Parent.create)
local popIn = require(script.Parent.popIn)

local THEME = Config.Theme
local STYLE = THEME.CellStyle
local MAX_SPEED = CellMath.maxSpeed(Config.Cell.StartMass)
local WHITE = Color3.new(1, 1, 1)

local APPEAR_SECONDS = 0.4
local VANISH_SECONDS = 0.2
local GROWTH_RATE = 10 -- how quickly the drawn radius follows the real one (1 / seconds)
local LEAN_RATE = 7
local DRIFT = 0.035 -- idle movement of the nucleus, as a fraction of the radius
local MASS_SECONDS = 0.2 -- between two changes of the number of a cell
local TINT_SECONDS = 0.12 -- the same, of the colour of those that change with time

-- Relative change of size that moves a cell to another place of the stack. Without it, two
-- cells of almost the same size would swap places again and again.
local ORDER_TOLERANCE = 0.01

-- The crown and the hats are worn on the upper edge. They do not grow beyond a point: over a
-- huge cell they would hide the ones that are running away from it.
local MAX_HAT_WIDTH = 44 -- studs
local HAT_TILT = math.rad(7) -- when the cell goes to one side at full speed
local CROWN_WIDTH = 0.7 -- as a fraction of the diameter
local MAX_CROWN_WIDTH = 26 -- studs
local MIN_CROWN_PIXELS = 26
local CROWN_RISE = 0.1 -- from the edge to its centre, as a fraction of its width

-- What is common to all the cells drawn in one frame.
export type Frame = {
	Canvas: Canvas.Canvas,
	Quality: typeof(Config.Quality.Levels[1]),
	HaloHeight: number, -- over the playing surface
	TextSize: number, -- of the names, in pixels
	Names: boolean,
	Masses: boolean,
	Time: number,
}

export type Subject = {
	Id: number,
	Contender: Choices.Contender,
	IsOwn: boolean,
	Shielded: boolean,
	X: number,
	Z: number,
	VX: number,
	VZ: number,
	Mass: number,
	Radius: number,
	[any]: any,
}

local CellView = {}
CellView.__index = CellView

export type CellView = typeof(setmetatable(
	{} :: {
		Id: number, -- of the cell being drawn
		Radius: number, -- radius being drawn
		Order: number, -- the views with a higher one are drawn over this one
		Leads: boolean, -- it is the biggest cell of its owner: the one that wears the hat
		Crowned: boolean,
		_container: Folder,
		_halo: Shape.Shape,
		_shield: Shape.Shape,
		_membrane: Shape.Shape,
		_body: Shape.Shape,
		_core: Shape.Shape,
		_gloss: Shape.Shape,
		_colors: Wear.Colors,
		_base: Color3, -- of the body now
		_tintTime: number, -- when it can change again
		_pattern: { Shape.Shape }, -- one for each shape of the skin
		_patternSkin: number, -- the skin that they are, and the colour that they have
		_patternBase: Color3?,
		_hat: { Shape.Shape }, -- one for each shape of the hat
		_hatIndex: number,
		_crown: { Shape.Shape }, -- empty until it is needed
		_billboard: BillboardGui,
		_name: TextLabel,
		_mass: TextLabel,
		_textSize: number,
		_massShown: number,
		_massTime: number, -- seconds until the number can change again
		_subject: Subject,
		_age: number,
		_vanishing: number?, -- seconds since the cell disappeared
		_target: Subject?, -- the cell into which it is disappearing
		_x: number,
		_z: number,
		_bodyRadius: number,
		_leanX: number,
		_leanZ: number,
		_phase: number,
		_visible: boolean,
	},
	CellView
))

local function label(font: Enum.Font): TextLabel
	return create("TextLabel", {
		BackgroundTransparency = 1,
		Font = font,
		TextColor3 = THEME.Ui.Text,
		TextTruncate = Enum.TextTruncate.AtEnd,
	}, {
		create("UIStroke", { Color = THEME.Ui.Shade, Thickness = 1.5, Transparency = 0.35 }),
	})
end

-- `isCompanion`: its owner is in the group of the player.
function CellView.new(subject: Subject, isCompanion: boolean?): CellView
	local container = Instance.new("Folder")
	local name, mass = label(THEME.Fonts.Strong), label(THEME.Fonts.Body)
	local billboard: BillboardGui = create("BillboardGui", {
		Name = "NameTag",
		SizeOffset = Vector2.new(0, -0.5), -- hangs from its upper edge
		LightInfluence = 0,
		AutoLocalize = false,
		Enabled = false,
	}, { name, mass })

	local self = setmetatable({
		Id = subject.Id,
		Radius = 0,
		Order = 0,
		Leads = false,
		Crowned = false,
		_container = container,
		_halo = Shape.new(container, "Halo", true),
		_shield = Shape.new(container, "Shield", true),
		_membrane = Shape.new(container, "Membrane", true),
		_body = Shape.new(container, "Body", true),
		_core = Shape.new(container, "Core", true),
		_gloss = Shape.new(container, "Gloss", true),
		_colors = Wear.colors(subject.Contender.Outfit, 0),
		_base = WHITE,
		_tintTime = 0,
		_pattern = {} :: { Shape.Shape },
		_patternSkin = 0,
		_patternBase = nil :: Color3?,
		_hat = {} :: { Shape.Shape },
		_hatIndex = 0,
		_crown = {} :: { Shape.Shape },
		_billboard = billboard,
		_name = name,
		_mass = mass,
		_textSize = 0,
		_massShown = -1,
		_massTime = 0,
		_subject = subject,
		_age = 0,
		_vanishing = nil :: number?,
		_target = nil :: Subject?,
		_x = 0,
		_z = 0,
		_bodyRadius = 0,
		_leanX = 0,
		_leanZ = 0,
		_phase = 0,
		_visible = false,
	}, CellView)
	self:Show(subject, isCompanion)
	return self
end

-- Starts drawing `subject`. Views are reused, so everything is set again here.
function CellView.Show(self: CellView, subject: Subject, isCompanion: boolean?)
	self.Id = subject.Id
	self.Leads, self.Crowned = false, false
	self._subject = subject
	-- Only a new life grows from nothing: the other cells come out of one that was there,
	-- or were outside the screen.
	self._age = if subject.Shielded then 0 else APPEAR_SECONDS
	self._vanishing = nil
	self._target = nil
	self._x, self._z = subject.X, subject.Z
	self._bodyRadius = subject.Radius
	self._leanX, self._leanZ = 0, 0
	self._phase = math.random() * 2 * math.pi
	self._massShown = -1
	self._massTime = 0
	self:Dress(isCompanion)
end

-- Applies the name and the colours of its owner.
function CellView.Dress(self: CellView, isCompanion: boolean?)
	local contender = self._subject.Contender
	local colors = Wear.colors(contender.Outfit, contender.Team)
	self._colors = colors
	self._tintTime = 0
	self._base = colors.Body
	self._halo:Paint(colors.Glow, if self._subject.IsOwn then STYLE.OwnHaloTransparency else STYLE.HaloTransparency)
	self._shield:Paint(THEME.Ui.Text, STYLE.ShieldTransparency)
	self._membrane:Paint(colors.Rim)
	self._body:Paint(colors.Body)
	self._core:Paint(colors.Core)
	self._gloss:Paint(WHITE, STYLE.GlossTransparency)
	self._name.Text = contender.Name
	self._name.TextColor3 = if contender.UserId == 0
		then THEME.Ui.MutedText
		elseif isCompanion then THEME.Ui.Positive
		else THEME.Ui.Text
	self._container.Name = `Cell {contender.Name}`
end

-- The colour of the body, for the paints that change with time.
function CellView._tint(self: CellView, time: number)
	if self._colors.Cycle and time >= self._tintTime then
		self._tintTime = time + TINT_SECONDS
		self._base = Wear.at(self._colors, time)
		self._body:Paint(self._base)
	end
end

-- Replaces some shapes with the ones of another drawing.
local function remake(shapes: { Shape.Shape }, parent: Instance, name: string, pieces: { any })
	for _, shape in shapes do
		shape:Destroy()
	end
	table.clear(shapes)
	for index, piece in pieces do
		shapes[index] = Shape.new(parent, name, piece.Round)
	end
end

-- Prepares the shapes of the skin, only when they are going to be drawn.
function CellView._weave(self: CellView, skin: number)
	local pieces = Config.Skins[skin].Shapes
	if skin ~= self._patternSkin then
		remake(self._pattern, self._container, "Pattern", pieces)
		self._patternSkin, self._patternBase = skin, nil
	end
	if self._base ~= self._patternBase then
		self._patternBase = self._base
		for index, piece in pieces do
			self._pattern[index]:Paint(Wear.ink(piece, self._base))
		end
	end
end

-- The cell is gone. If it has been absorbed, call SinkInto too.
function CellView.Vanish(self: CellView)
	self._vanishing = self._vanishing or 0
end

function CellView.SinkInto(self: CellView, target: Subject)
	self._target = target
end

function CellView.SetParent(self: CellView, parent: Instance?)
	self._container.Parent = parent
end

-- Advances the animations. Returns false once the cell has completely vanished.
function CellView.Animate(self: CellView, dt: number): boolean
	local subject = self._subject
	self._age += dt
	self._massTime -= dt
	self._bodyRadius += (subject.Radius - self._bodyRadius) * (1 - math.exp(-GROWTH_RATE * dt))

	local scale = popIn(self._age / APPEAR_SECONDS)
	if self._vanishing then
		self._vanishing += dt
		local progress = math.min(self._vanishing / VANISH_SECONDS, 1)
		scale *= 1 - progress
		local target = self._target
		if target then
			-- It gets there at the end, wherever the other one has moved.
			local step = math.min(dt / math.max(VANISH_SECONDS - self._vanishing + dt, dt), 1)
			self._x += (target.X - self._x) * step
			self._z += (target.Z - self._z) * step
		end
	else
		self._x, self._z = subject.X, subject.Z
	end
	self.Radius = self._bodyRadius * scale
	if math.abs(self.Radius - self.Order) > ORDER_TOLERANCE * self.Radius then
		self.Order = self.Radius
	end

	local blend = 1 - math.exp(-LEAN_RATE * dt)
	self._leanX += (math.clamp(subject.VX / MAX_SPEED, -1, 1) - self._leanX) * blend
	self._leanZ += (math.clamp(subject.VZ / MAX_SPEED, -1, 1) - self._leanZ) * blend
	return self._vanishing == nil or self._vanishing < VANISH_SECONDS
end

local function hideAll(shapes: { Shape.Shape }, canvas: Canvas.Canvas)
	for _, shape in shapes do
		shape:Hide(canvas)
	end
end

-- Draws the pattern of the skin, turning. Returns the next free height.
function CellView._drawPattern(self: CellView, frame: Frame, height: number): number
	local canvas = frame.Canvas
	local worn = self._subject.Contender.Outfit.Skin
	local skin = Config.Skins[worn]
	self:_weave(worn)
	local radius = self.Radius
	local turn = math.rad(skin.Spin) * (frame.Time + self._phase)
	local sin, cos = math.sin(turn), math.cos(turn)
	local layers = 0
	for index, piece in skin.Shapes do
		local x = piece.X * cos - piece.Z * sin + self._leanX * piece.Look
		local z = piece.X * sin + piece.Z * cos + self._leanZ * piece.Look
		x, z = self._x + x * radius, self._z + z * radius
		local level = height + (piece.Layer - 1) * canvas.Step
		if piece.Round then
			self._pattern[index]:Disc(canvas, level, x, z, piece.Width / 2 * radius, frame.Quality.Discs)
		else
			local angle = turn + math.rad(piece.Angle)
			self._pattern[index]:Box(canvas, level, x, z, piece.Width * radius, piece.Length * radius, angle)
		end
		layers = math.max(layers, piece.Layer)
	end
	return height + layers * canvas.Step
end

-- How many layers of a hat are under the cell.
local function layersUnder(hat: number): number
	local lowest = 0
	for _, piece in Config.Hats[hat].Shapes do
		lowest = math.min(lowest, piece.Layer)
	end
	return -lowest
end

-- Draws one half of the hat: what is under the cell or what is over it. Returns the next free
-- height.
function CellView._drawHat(self: CellView, frame: Frame, height: number, isUnder: boolean): number
	local canvas, index = frame.Canvas, self._subject.Contender.Outfit.Hat
	local hat = Config.Hats[index]
	if index ~= self._hatIndex then
		self._hatIndex = index
		remake(self._hat, self._container, "Hat", hat.Shapes)
		for position, piece in hat.Shapes do
			self._hat[position]:Paint(Wear.ink(piece, WHITE))
		end
	end
	local radius = self.Radius
	local width = math.min(2 * radius * hat.Width, MAX_HAT_WIDTH)
	local top = self._z - radius
	local tilt = HAT_TILT * self._leanX
	local sin, cos = math.sin(tilt), math.cos(tilt)
	local base = if isUnder then height + layersUnder(index) * canvas.Step else height - canvas.Step
	local free = height
	for position, piece in hat.Shapes do
		if (piece.Layer < 0) == isUnder then
			local x = self._x + (piece.X * cos - piece.Z * sin) * width
			local z = top + (piece.X * sin + piece.Z * cos) * width
			local level = base + piece.Layer * canvas.Step
			if piece.Round then
				self._hat[position]:Disc(canvas, level, x, z, piece.Width / 2 * width, frame.Quality.Discs)
			else
				local angle = tilt + math.rad(piece.Angle)
				self._hat[position]:Box(canvas, level, x, z, piece.Width * width, piece.Length * width, angle)
			end
			free = math.max(free, level + canvas.Step)
		end
	end
	return free
end

function CellView._drawCrown(self: CellView, frame: Frame, height: number): number
	local canvas, shapes = frame.Canvas, self._crown
	if #shapes == 0 then
		for index, piece in CrownBlueprint do
			shapes[index] = Shape.new(self._container, "Crown", piece.Round)
			shapes[index]:Paint(if piece.Jewel then THEME.Jewel else THEME.Crown)
		end
	end
	local radius = self.Radius
	local width = math.min(2 * radius * CROWN_WIDTH, MAX_CROWN_WIDTH)
	width = math.max(width, MIN_CROWN_PIXELS / canvas.PixelsPerStud)
	local top = self._z - radius - width * CROWN_RISE
	for index, piece in CrownBlueprint do
		local shape = shapes[index]
		local x, z = self._x + piece.X * width, top + piece.Z * width
		local level = height + (piece.Layer - 1) * canvas.Step
		if piece.Round then
			shape:Disc(canvas, level, x, z, piece.Width / 2 * width, frame.Quality.Discs)
		else
			shape:Box(canvas, level, x, z, piece.Width * width, piece.Length * width, math.rad(piece.Angle))
		end
	end
	return height + 2 * canvas.Step
end

function CellView._write(self: CellView, frame: Frame, pixels: number)
	local subject = self._subject
	local visible = (frame.Names or frame.Masses) and pixels >= Config.Quality.NamePixels and self._vanishing == nil
	self._billboard.Enabled = visible
	if not visible then
		return
	end
	self._billboard.Parent = self._membrane:Anchor()
	self._billboard.StudsOffset = Vector3.new(0, -self.Radius * STYLE.NameOffset, 0)

	local size = frame.TextSize
	if size ~= self._textSize then
		self._textSize = size
		self._billboard.Size = UDim2.fromOffset(size * 14, size * 2.6)
		self._name.Size = UDim2.new(1, 0, 0, size * 1.4)
		self._name.TextSize = size
		self._mass.Size = UDim2.new(1, 0, 0, size * 1.2)
		self._mass.TextSize = math.round(size * 0.82)
	end
	self._name.Visible = frame.Names
	self._mass.Visible = frame.Masses
	self._mass.Position = UDim2.fromOffset(0, if frame.Names then size * 1.3 else 0)
	local mass = math.round(subject.Mass)
	if mass ~= self._massShown and self._massTime <= 0 then
		self._massShown = mass
		self._massTime = MASS_SECONDS
		self._mass.Text = Ui.number(mass)
	end
end

-- Draws the cell from `height` up, and returns the first height that is free above it.
function CellView.Draw(self: CellView, frame: Frame, height: number): number
	local canvas = frame.Canvas
	local radius, x, z = self.Radius, self._x, self._z
	if not canvas:Shows(x, z, radius * 2) then
		if self._visible then
			self:Hide(canvas)
		end
		return height
	end
	self._visible = true
	local pixels = radius * canvas.PixelsPerStud
	local quality, step = frame.Quality, canvas.Step
	local discs = quality.Discs

	if pixels >= quality.Detail then
		self._halo:Disc(canvas, frame.HaloHeight, x, z, radius * STYLE.Halo, discs)
	else
		self._halo:Hide(canvas)
	end
	if self._subject.Shielded then
		local pulse = 1 + 0.03 * math.sin(frame.Time * 7)
		self._shield:Disc(canvas, height, x, z, radius * STYLE.Shield * pulse, discs)
		height += step
	else
		self._shield:Hide(canvas)
	end
	local isDetailed = pixels >= quality.Pattern
	local hasCrown = self.Crowned and self._vanishing == nil
	local hasHat = self.Leads and not hasCrown and isDetailed and self._subject.Contender.Outfit.Hat > 0
	if hasHat then
		height = self:_drawHat(frame, height, true)
	else
		hideAll(self._hat, canvas)
	end
	self:_tint(frame.Time)
	self._membrane:Disc(canvas, height, x, z, radius, discs)
	self._body:Disc(canvas, height + step, x, z, radius * STYLE.Body, discs)
	height += 2 * step

	local skin = Config.Skins[self._subject.Contender.Outfit.Skin]
	if isDetailed and #skin.Shapes > 0 then
		height = self:_drawPattern(frame, height)
	else
		hideAll(self._pattern, canvas)
	end
	if pixels >= quality.Detail and skin.Core then
		local time = frame.Time + self._phase
		local coreX = self._leanX * STYLE.CoreLean + math.sin(time * 1.1) * DRIFT
		local coreZ = self._leanZ * STYLE.CoreLean + math.cos(time * 0.8) * DRIFT
		self._core:Disc(canvas, height, x + coreX * radius, z + coreZ * radius, radius * STYLE.Core, discs)
		height += step
	else
		self._core:Hide(canvas)
	end
	if pixels >= quality.Detail then
		local offset = STYLE.GlossOffset * radius
		self._gloss:Disc(canvas, height, x - offset, z - offset, radius * STYLE.Gloss, discs)
		height += step
	else
		self._gloss:Hide(canvas)
	end
	if hasHat then
		height = self:_drawHat(frame, height, false)
	end
	if hasCrown then
		height = self:_drawCrown(frame, height)
	else
		hideAll(self._crown, canvas)
	end
	self:_write(frame, pixels)
	return height
end

-- Takes everything out of the screen.
function CellView.Hide(self: CellView, canvas: Canvas.Canvas)
	self._visible = false
	self._billboard.Enabled = false
	hideAll({ self._halo, self._shield, self._membrane, self._body, self._core, self._gloss }, canvas)
	for _, shapes in { self._pattern, self._hat, self._crown } do
		hideAll(shapes, canvas)
	end
end

return CellView
