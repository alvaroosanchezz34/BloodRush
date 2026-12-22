--!strict
--[[
	HudController
	The least that a player needs while playing: their mass, how long they are protected
	and, at the start of each life, a short hint about the controls.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Fader = require(script.Parent.Parent.View.Fader)
local Ui = require(script.Parent.Parent.View.Ui)
local say = require(script.Parent.Parent.View.say)
local InputController = require(script.Parent.InputController)
local ScreenController = require(script.Parent.ScreenController)
local WorldController = require(script.Parent.WorldController)

local COLORS = Config.Theme.Ui
local FONTS = Config.Theme.Fonts
local FADE_SECONDS = 0.35
local HINT_SECONDS = 7
local FLASH_SECONDS = 0.4 -- the mass lights up for this long when it grows

local massValue: TextLabel
local shieldText: TextLabel
local hintText: TextLabel
local keysText: TextLabel
local mass: Fader.Fader
local shield: Fader.Fader
local hint: Fader.Fader

local HudController = {
	Priority = 50,
	_hintTime = 0, -- seconds the hint has left on screen
	_shownMass = -1,
	_shownShield = -1,
	_flash = 0, -- from 1 to 0 after growing
}

local function buildMass(): Frame
	massValue = Ui.text({
		Name = "Value",
		Size = UDim2.fromScale(1, 1),
		Font = FONTS.Strong,
		TextSize = 22,
		TextXAlignment = Enum.TextXAlignment.Right,
	})
	return Ui.panel({
		Name = "Mass",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -22),
		Size = UDim2.fromOffset(164, 44),
	}, {
		Ui.pill(),
		Ui.outline(),
		Ui.group({
			Name = "Content",
			Position = UDim2.fromOffset(24, 0),
			Size = UDim2.new(1, -48, 1, 0),
		}, {
			Ui.text({
				Name = "Caption",
				Size = UDim2.fromScale(1, 1),
				TextSize = 13,
				TextColor3 = COLORS.MutedText,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = say("Mass"),
			}),
			massValue,
		}),
	})
end

local function floatingText(name: string, above: number, size: number, color: Color3): TextLabel
	return Ui.text({
		Name = name,
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -above),
		Size = UDim2.fromOffset(620, 26),
		TextSize = size,
		TextColor3 = color,
	}, { Ui.textShadow() })
end

local function refresh()
	local playing, connecting = WorldController.Playing, not WorldController.Joined
	mass:Set(playing, FADE_SECONDS)
	keysText.Text = ""
	if connecting then
		hintText.Text = say("Connecting")
	elseif playing then
		hintText.Text = say(if InputController.UsesTouch then "HintTouch" else "HintPointer")
		keysText.Text = if InputController.UsesTouch then "" else say("KeysPointer")
		HudController._hintTime = HINT_SECONDS
	end
	hint:Set(connecting or playing, FADE_SECONDS)
end

function HudController.Init(_self: any)
	local massPanel = buildMass()
	shieldText = floatingText("Shield", 74, 17, COLORS.AccentStart)
	hintText = floatingText("Hint", 26, 18, COLORS.Text)
	keysText = floatingText("Keys", 0, 15, COLORS.MutedText)
	local hintGroup = Ui.group({
		Name = "Hints",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -106),
		Size = UDim2.fromOffset(620, 56),
	}, { hintText, keysText })
	for _, element in { massPanel, shieldText, hintGroup } :: { any } do
		element.Parent = ScreenController.Canvas
	end
	mass, shield, hint = Fader.new(massPanel), Fader.new(shieldText), Fader.new(hintGroup)

	WorldController.StateChanged:Connect(refresh)
	InputController.SchemeChanged:Connect(refresh)
	refresh()
end

function HudController._showMass(self: any, dt: number)
	local total = 0
	for _, cell in WorldController.OwnCells do
		total += cell.Mass
	end
	local current = math.round(total)
	if current ~= self._shownMass then
		self._flash = if current > self._shownMass then 1 else self._flash
		self._shownMass = current
		massValue.Text = Ui.number(current)
	end
	if self._flash > 0 then
		self._flash = math.max(self._flash - dt / FLASH_SECONDS, 0)
		massValue.TextColor3 = COLORS.Text:Lerp(COLORS.AccentStart, self._flash)
	end
end

function HudController._showShield(self: any)
	local prediction = WorldController.Prediction
	local seconds = 0
	if WorldController.Playing then
		seconds = math.ceil((prediction.ShieldTick - prediction:Tick()) / Config.Net.TickRate)
	end
	if seconds ~= self._shownShield then
		self._shownShield = seconds
		if seconds > 0 then
			shieldText.Text = say("Shield", { seconds = seconds })
		end
		shield:Set(seconds > 0, FADE_SECONDS)
	end
end

function HudController.Update(self: any, dt: number)
	self:_showShield()
	if WorldController.Playing then
		self:_showMass(dt)
		if self._hintTime > 0 then
			self._hintTime -= dt
			if self._hintTime <= 0 then
				hint:Set(false, FADE_SECONDS)
			end
		end
	end
end

return HudController
