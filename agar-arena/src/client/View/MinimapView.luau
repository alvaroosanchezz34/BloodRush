--!strict
--[[
	MinimapView
	The whole arena in a small circle: the player's own cells, the king, the whirlpools and
	the piece of the arena that is on screen. The other players are not shown: finding them,
	and hiding from them, is part of the game.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local CellId = require(Shared.Simulation.CellId)
local Whirlpools = require(Shared.Simulation.Whirlpools)

local Pictures = require(script.Parent.Pictures)
local Ui = require(script.Parent.Ui)
local create = require(script.Parent.create)

local THEME = Config.Theme
local ARENA_RADIUS = Config.Arena.Radius
local MIN_DOT = 5 -- pixels
local CROWN_SIZE = 20

export type Place = { X: number, Z: number }
export type State = {
	Tick: number,
	CameraX: number,
	CameraZ: number,
	HalfWidth: number,
	HalfHeight: number,
	King: Place?,
	Own: { [any]: { X: number, Z: number, Radius: number, [any]: any } },
	OwnColor: Color3,
}

local MinimapView = {}
MinimapView.__index = MinimapView

export type MinimapView = typeof(setmetatable(
	{} :: {
		Frame: Frame,
		_whirlpools: { Frame },
		_dots: { Frame },
		_crown: Frame,
		_screen: Frame,
	},
	MinimapView
))

-- Place of the arena as a position inside the map.
local function toMap(x: number, z: number): UDim2
	return UDim2.fromScale(0.5 + x / ARENA_RADIUS / 2, 0.5 + z / ARENA_RADIUS / 2)
end

function MinimapView.new(parent: Instance): MinimapView
	local whirlpools: { Frame } = {}
	for index = 1, Whirlpools.COUNT do
		local size = Config.Hazards.Whirlpools.Radius / ARENA_RADIUS
		whirlpools[index] = Ui.circle({
			Name = "Whirlpool",
			Size = UDim2.fromScale(size, size),
			BackgroundColor3 = THEME.Whirlpool.Arm,
			BackgroundTransparency = 0.65,
		})
	end
	local screen = create("Frame", {
		Name = "Screen",
		AnchorPoint = Vector2.new(0.5, 0.5),
		BackgroundColor3 = THEME.Ui.Text,
		BackgroundTransparency = 0.93,
		BorderSizePixel = 0,
	}, { Ui.corner(3) })
	local dots: { Frame } = {}
	for index = 1, CellId.SLOTS do
		dots[index] = Ui.circle({ Name = "Own", Visible = false, ZIndex = 3 })
	end
	local crown = Ui.group({
		Name = "King",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(CROWN_SIZE, CROWN_SIZE),
		ZIndex = 4,
		Visible = false,
	})
	Pictures.crown(crown)

	local children: { any } = { Ui.pill(), Ui.outline(0.3), screen, crown }
	table.move(whirlpools, 1, #whirlpools, #children + 1, children)
	table.move(dots, 1, #dots, #children + 1, children)
	local frame = Ui.panel({
		Name = "Minimap",
		BackgroundColor3 = THEME.Arena.FloorEdge,
		BackgroundTransparency = 0.3,
		Parent = parent,
	}, children)
	return setmetatable({
		Frame = frame,
		_whirlpools = whirlpools,
		_dots = dots,
		_crown = crown,
		_screen = screen,
	}, MinimapView)
end

-- `size` is in pixels.
function MinimapView.Place(self: MinimapView, anchor: Vector2, position: UDim2, size: number)
	self.Frame.AnchorPoint = anchor
	self.Frame.Position = position
	self.Frame.Size = UDim2.fromOffset(size, size)
end

function MinimapView.Show(self: MinimapView, state: State)
	for index, frame in self._whirlpools do
		frame.Position = toMap(Whirlpools.place(index, state.Tick))
	end
	self._screen.Position = toMap(state.CameraX, state.CameraZ)
	self._screen.Size = UDim2.fromScale(state.HalfWidth / ARENA_RADIUS, state.HalfHeight / ARENA_RADIUS)
	self._crown.Visible = state.King ~= nil
	if state.King then
		self._crown.Position = toMap(state.King.X, state.King.Z)
	end

	local pixels = self.Frame.Size.X.Offset / ARENA_RADIUS / 2 -- per stud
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
end

return MinimapView
