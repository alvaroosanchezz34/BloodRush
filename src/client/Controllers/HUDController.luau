--!strict
--[[
	HUDController
	Combat HUD (graybox): health bar, weapon + ammo, crosshair, hit markers, damage
	flash and a death notice. Reads WeaponController's authoritative state; never
	computes gameplay results itself.
]]

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local WeaponConfig = require(Shared:WaitForChild("Config"):WaitForChild("WeaponConfig") :: ModuleScript)

local WeaponController = require(script.Parent:WaitForChild("WeaponController") :: ModuleScript)

local TEXT_COLOR = Color3.fromRGB(232, 226, 214)
local ACCENT = Color3.fromRGB(176, 24, 28)
local HEAL_COLOR = Color3.fromRGB(255, 70, 70)
local FONT = Font.fromEnum(Enum.Font.GothamBlack)
local HITMARKER_TIME = 0.12

local HUDController = {
	Priority = 60,
}

local healthFill: Frame? = nil
local healthText: TextLabel? = nil
local weaponText: TextLabel? = nil
local ammoText: TextLabel? = nil
local hitmarker: Frame? = nil
local flash: Frame? = nil
local deathText: TextLabel? = nil
local parryText: TextLabel? = nil
local chargeBar: Frame? = nil
local parryTimer = 0
local parryWhite = 0
local hitmarkerTimer = 0
local flashAlpha = 0
local lastHealth: number? = nil

local function label(parent: Instance, name: string, size: UDim2, position: UDim2, textSize: number): TextLabel
	local text = Instance.new("TextLabel")
	text.Name = name
	text.BackgroundTransparency = 1
	text.Size = size
	text.Position = position
	text.FontFace = FONT
	text.TextSize = textSize
	text.TextColor3 = TEXT_COLOR
	text.TextStrokeTransparency = 0.5
	text.Parent = parent
	return text
end

local function bar(parent: Instance, size: UDim2, position: UDim2, rotation: number): Frame
	local frame = Instance.new("Frame")
	frame.AnchorPoint = Vector2.new(0.5, 0.5)
	frame.Size = size
	frame.Position = position
	frame.Rotation = rotation
	frame.BackgroundColor3 = TEXT_COLOR
	frame.BorderSizePixel = 0
	frame.Parent = parent
	return frame
end

local function build()
	local screen = Instance.new("ScreenGui")
	screen.Name = "BloodRushHUD"
	screen.ResetOnSpawn = false
	screen.IgnoreGuiInset = true
	screen.DisplayOrder = 10

	-- Damage flash (full screen, red).
	local flashFrame = Instance.new("Frame")
	flashFrame.Name = "DamageFlash"
	flashFrame.Size = UDim2.fromScale(1, 1)
	flashFrame.BackgroundColor3 = ACCENT
	flashFrame.BackgroundTransparency = 1
	flashFrame.BorderSizePixel = 0
	flashFrame.Parent = screen
	flash = flashFrame

	-- Crosshair: four short ticks around the centre.
	local cross = Instance.new("Frame")
	cross.Name = "Crosshair"
	cross.AnchorPoint = Vector2.new(0.5, 0.5)
	cross.Position = UDim2.fromScale(0.5, 0.5)
	cross.Size = UDim2.fromOffset(24, 24)
	cross.BackgroundTransparency = 1
	cross.Parent = screen
	bar(cross, UDim2.fromOffset(2, 7), UDim2.new(0.5, 0, 0, 3), 0)
	bar(cross, UDim2.fromOffset(2, 7), UDim2.new(0.5, 0, 1, -3), 0)
	bar(cross, UDim2.fromOffset(7, 2), UDim2.new(0, 3, 0.5, 0), 0)
	bar(cross, UDim2.fromOffset(7, 2), UDim2.new(1, -3, 0.5, 0), 0)

	-- Hit marker: diagonal ticks, shown briefly on confirmed hits.
	local marker = Instance.new("Frame")
	marker.Name = "Hitmarker"
	marker.AnchorPoint = Vector2.new(0.5, 0.5)
	marker.Position = UDim2.fromScale(0.5, 0.5)
	marker.Size = UDim2.fromOffset(34, 34)
	marker.BackgroundTransparency = 1
	marker.Visible = false
	marker.Parent = screen
	for _, corner in { Vector2.new(0.2, 0.2), Vector2.new(0.8, 0.2), Vector2.new(0.2, 0.8), Vector2.new(0.8, 0.8) } do
		local rotation = if (corner.X < 0.5) == (corner.Y < 0.5) then 45 else -45
		bar(marker, UDim2.fromOffset(2, 10), UDim2.fromScale(corner.X, corner.Y), rotation)
	end
	hitmarker = marker

	-- Health (bottom left).
	local healthBack = Instance.new("Frame")
	healthBack.Name = "Health"
	healthBack.AnchorPoint = Vector2.new(0, 1)
	healthBack.Position = UDim2.new(0, 24, 1, -24)
	healthBack.Size = UDim2.fromOffset(300, 26)
	healthBack.BackgroundColor3 = Color3.fromRGB(20, 18, 18)
	healthBack.BackgroundTransparency = 0.2
	healthBack.BorderSizePixel = 0
	healthBack.Parent = screen
	local fill = Instance.new("Frame")
	fill.Name = "Fill"
	fill.Size = UDim2.fromScale(1, 1)
	fill.BackgroundColor3 = ACCENT
	fill.BorderSizePixel = 0
	fill.Parent = healthBack
	healthFill = fill
	healthText = label(healthBack, "Value", UDim2.fromScale(1, 1), UDim2.fromScale(0, 0), 18)

	-- Weapon + ammo (bottom right).
	weaponText = label(screen, "Weapon", UDim2.fromOffset(300, 28), UDim2.new(1, -324, 1, -88), 20)
	ammoText = label(screen, "Ammo", UDim2.fromOffset(300, 40), UDim2.new(1, -324, 1, -60), 34)
	local currentWeapon = weaponText :: TextLabel
	local currentAmmo = ammoText :: TextLabel
	currentWeapon.TextXAlignment = Enum.TextXAlignment.Right
	currentAmmo.TextXAlignment = Enum.TextXAlignment.Right

	local dead = label(screen, "Death", UDim2.fromScale(1, 0.2), UDim2.fromScale(0, 0.35), 64)
	dead.Text = "DEAD"
	dead.TextColor3 = ACCENT
	dead.Visible = false
	deathText = dead

	-- Parry feedback and the alt-fire charge bar under the crosshair.
	local parryLabel = label(screen, "Parry", UDim2.fromOffset(300, 40), UDim2.new(0.5, -150, 0.5, 40), 30)
	parryLabel.Text = "PARRY"
	parryLabel.Visible = false
	parryText = parryLabel
	local chargeBack = Instance.new("Frame")
	chargeBack.Name = "Charge"
	chargeBack.AnchorPoint = Vector2.new(0.5, 0)
	chargeBack.Position = UDim2.new(0.5, 0, 0.5, 22)
	chargeBack.Size = UDim2.fromOffset(60, 4)
	chargeBack.BackgroundColor3 = Color3.fromRGB(20, 18, 18)
	chargeBack.BorderSizePixel = 0
	chargeBack.Visible = false
	chargeBack.Parent = screen
	local chargeFill = Instance.new("Frame")
	chargeFill.Size = UDim2.fromScale(0, 1)
	chargeFill.BackgroundColor3 = TEXT_COLOR
	chargeFill.BorderSizePixel = 0
	chargeFill.Parent = chargeBack
	chargeBar = chargeFill

	screen.Parent = Players.LocalPlayer:WaitForChild("PlayerGui")
end

local function render(state: WeaponController.ClientState)
	local fill, value = healthFill, healthText
	if fill and value then
		local fraction = math.clamp(state.Health / math.max(state.MaxHealth, 1), 0, 1)
		fill.Size = UDim2.fromScale(fraction, 1)
		value.Text = tostring(math.ceil(state.Health))
	end
	local previous = lastHealth
	if previous and state.Health < previous then
		flashAlpha = math.min(0.45, flashAlpha + (previous - state.Health) / 60)
	end
	lastHealth = state.Health

	local cfg = WeaponConfig[state.Equipped]
	local weapon, ammo = weaponText, ammoText
	if weapon and ammo and cfg then
		weapon.Text = cfg.DisplayName .. (if state.Reloading then "  RELOADING" else "")
		local view = state.Ammo[state.Equipped]
		if view then
			local reserve = if view.Reserve < 0 then "∞" else tostring(view.Reserve)
			ammo.Text = `{view.Magazine} / {reserve}`
		end
	end
	local death = deathText
	if death then
		death.Visible = state.Dead
	end
end

local function onHit(result: any)
	local marker = hitmarker
	if marker == nil or (result.Hits or 0) <= 0 then
		return
	end
	hitmarkerTimer = HITMARKER_TIME * (if (result.Kills or 0) > 0 then 2.5 else 1)
	local color = if (result.Kills or 0) > 0
		then ACCENT
		elseif (result.Weakpoints or 0) > 0 then HEAL_COLOR
		else TEXT_COLOR
	for _, child in marker:GetChildren() do
		if child:IsA("Frame") then
			child.BackgroundColor3 = color
		end
	end
	marker.Visible = true
end

local function update(dt: number)
	local marker = hitmarker
	if marker and hitmarkerTimer > 0 then
		hitmarkerTimer -= dt
		marker.Visible = hitmarkerTimer > 0
	end
	local frame = flash
	if frame then
		flashAlpha *= math.exp(-5 * dt)
		parryWhite *= math.exp(-9 * dt)
		-- A successful parry flashes white; damage flashes red.
		if parryWhite > flashAlpha then
			frame.BackgroundColor3 = TEXT_COLOR
			frame.BackgroundTransparency = 1 - parryWhite
		else
			frame.BackgroundColor3 = ACCENT
			frame.BackgroundTransparency = 1 - flashAlpha
		end
	end
	local parryLabel = parryText
	if parryLabel and parryTimer > 0 then
		parryTimer -= dt
		parryLabel.Visible = parryTimer > 0
	end
end

local function onParried(success: boolean)
	local parryLabel = parryText
	if parryLabel == nil then
		return
	end
	parryLabel.Text = if success then "PARRY" else "WHIFF"
	parryLabel.TextColor3 = if success then TEXT_COLOR else Color3.fromRGB(120, 116, 110)
	parryLabel.Visible = true
	parryTimer = if success then 0.6 else 0.3
	if success then
		parryWhite = 0.5
	end
end

local function onCharge(fraction: number)
	local fill = chargeBar
	if fill == nil then
		return
	end
	local back = fill.Parent :: Frame
	back.Visible = fraction > 0
	fill.Size = UDim2.fromScale(fraction, 1)
	fill.BackgroundColor3 = if fraction >= 1 then ACCENT else TEXT_COLOR
end

function HUDController.Init(_self)
	WeaponController.Changed:Connect(render)
	WeaponController.HitConfirmed:Connect(onHit)
	WeaponController.Parried:Connect(onParried)
	WeaponController.AltCharge:Connect(onCharge)
end

function HUDController.Start(_self)
	build()
	render(WeaponController:GetState())
	RunService.RenderStepped:Connect(update)
end

return HUDController
