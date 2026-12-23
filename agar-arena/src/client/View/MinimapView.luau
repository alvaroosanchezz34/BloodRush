--!strict
--[[
	MinimapView
	The whole arena in a small circle: the player's own cells, those of their team and of
	their group, the king, the whirlpools, how far the border has closed and the piece of the
	arena that is on screen. The other players are not shown: finding them, and hiding from
	them, is part of the game.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local CellId = require(Shared.Simulation.CellId)
local Ground = require(Shared.Simulation.Ground)
local Whirlpools = require(Shared.Simulation.Whirlpools)

local Pictures = require(script.Parent.Pictures)
local Ui = require(script.Parent.Ui)
local create = require(script.Parent.create)

local THEME = Config.Theme
local MIN_DOT = 5 -- pixels
local ALLY_DOT, COMPANION_DOT = 6, 10
local CROWN_SIZE = 20

export type Place = { X: number, Z: number }
export type Companion = { X: number, Z: number, Color: Color3 }
export type State = {
	Ground: Ground.Ground,
	Tick: number,
	CameraX: number,
	CameraZ: number,
	HalfWidth: number,
	HalfHeight: number,
	King: Place?,
	Own: { [any]: { X: number, Z: number, Radius: number, [any]: any } },
	OwnColor: Color3,
	Allies: { Place },
	AllyColor: Color3,
	Companions: { Companion },
}

local MinimapView = {}
MinimapView.__index = MinimapView

export type MinimapView = typeof(setmetatable(
	{} :: {
		Frame: Frame,
		_floor: Frame,
		_whirlpools: { Frame },
		_dots: { Frame },
		_allies: { Frame }, -- created as they are needed, like the next ones
		_companions: { Frame },
		_crown: Frame,
		_screen: Frame,
		_mode: number, -- whose colours it has
	},
	MinimapView
))

function MinimapView.new(parent: Instance): MinimapView
	local floor = Ui.circle({ Name = "Floor", Position = UDim2.fromScale(0.5, 0.5) })
	local whirlpools: { Frame } = {}
	for index = 1, Whirlpools.MAX do
		whirlpools[index] = Ui.circle({
			Name = "Whirlpool",
			BackgroundColor3 = THEME.Whirlpool.Arm,
			BackgroundTransparency = 0.65,
			ZIndex = 2,
		})
	end
	local screen = create("Frame", {
		Name = "Screen",
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = THEME.Ui.Text,
		BackgroundTransparency = 0.93,
		BorderSizePixel = 0,
		ZIndex = 2,
	}, { Ui.corner(3) })
	local dots: { Frame } = {}
	for index = 1, CellId.SLOTS do
		dots[index] = Ui.circle({ Name = "Own", Visible = false, ZIndex = 4 })
	end
	local crown = Ui.group({
		Name = "King",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(CROWN_SIZE, CROWN_SIZE),
		ZIndex = 5,
		Visible = false,
	})
	Pictures.crown(crown)

	local children: { any } = { Ui.pill(), Ui.outline(0.3), floor, screen, crown }
	table.move(whirlpools, 1, #whirlpools, #children + 1, children)
	table.move(dots, 1, #dots, #children + 1, children)
	local frame = Ui.panel({ Name = "Minimap", BackgroundTransparency = 0.3, Parent = parent }, children)
	return setmetatable({
		Frame = frame,
		_floor = floor,
		_whirlpools = whirlpools,
		_dots = dots,
		_allies = {} :: { Frame },
		_companions = {} :: { Frame },
		_crown = crown,
		_screen = screen,
		_mode = 0,
	}, MinimapView)
end

-- `size` is in pixels.
function MinimapView.Place(self: MinimapView, anchor: Vector2, position: UDim2, size: number)
	self.Frame.AnchorPoint = anchor
	self.Frame.Position = position
	self.Frame.Size = UDim2.fromOffset(size, size)
end

-- The arena of another mode has another size and other colours.
function MinimapView._change(self: MinimapView, ground: Ground.Ground)
	self._mode = ground.Mode
	local palette = THEME.Arenas[ground.Rules.Id]
	self.Frame.BackgroundColor3 = palette.Void
	self._floor.BackgroundColor3 = palette.FloorCenter
	self._floor.BackgroundTransparency = 0.25
	local size = Config.Hazards.Whirlpools.Radius / ground.Rules.Radius
	for index, frame in self._whirlpools do
		frame.Visible = index <= Whirlpools.count(ground)
		frame.Size = UDim2.fromScale(size, size)
	end
end

function MinimapView.Show(self: MinimapView, state: State)
	local ground = state.Ground
	if ground.Mode ~= self._mode then
		self:_change(ground)
	end
	local radius = ground.Rules.Radius
	-- Place of the arena as a position inside the map.
	local function toMap(x: number, z: number): UDim2
		return UDim2.fromScale(0.5 + x / radius / 2, 0.5 + z / radius / 2)
	end

	local open = ground:RadiusAt(state.Tick) / radius
	self._floor.Size = UDim2.fromScale(open, open)
	for index = 1, Whirlpools.count(ground) do
		self._whirlpools[index].Position = toMap(Whirlpools.place(ground, index, state.Tick))
	end
	self._screen.Position = toMap(state.CameraX, state.CameraZ)
	self._screen.Size = UDim2.fromScale(state.HalfWidth / radius, state.HalfHeight / radius)
	self._crown.Visible = state.King ~= nil
	if state.King then
		self._crown.Position = toMap(state.King.X, state.King.Z)
	end

	local pixels = self.Frame.Size.X.Offset / radius / 2 -- per stud
	local used = 0
	for _, cell in state.Own do
		used += 1
		local dot = self._dots[used]
		local size = math.max(2 * cell.Radius * pixels, MIN_DOT)
		dot.Visible = true
		dot.BackgroundColor3 = state.OwnColor
		dot.Position = toMap(cell.X, cell.Z)
		dot.Size = UDim2.fromOffset(size, size)
	end
	for index = used + 1, #self._dots do
		self._dots[index].Visible = false
	end
	for index = #self._companions + 1, #state.Companions do
		self._companions[index] = Ui.circle({
			Name = "Companion",
			Size = UDim2.fromOffset(COMPANION_DOT, COMPANION_DOT),
			ZIndex = 4,
			Parent = self.Frame,
		}, { create("UIStroke", { Color = THEME.Ui.Text, Thickness = 1.5 }) })
	end
	for index, dot in self._companions do
		local companion = state.Companions[index]
		dot.Visible = companion ~= nil
		if companion then
			dot.BackgroundColor3 = companion.Color
			dot.Position = toMap(companion.X, companion.Z)
		end
	end
	for index = #self._allies + 1, #state.Allies do
		self._allies[index] = Ui.circle({
			Name = "Ally",
			Size = UDim2.fromOffset(ALLY_DOT, ALLY_DOT),
			BackgroundTransparency = 0.15,
			ZIndex = 3,
			Parent = self.Frame,
		})
	end
	for index, dot in self._allies do
		local ally = state.Allies[index]
		dot.Visible = ally ~= nil
		if ally then
			dot.BackgroundColor3 = state.AllyColor
			dot.Position = toMap(ally.X, ally.Z)
		end
	end
end

return MinimapView
