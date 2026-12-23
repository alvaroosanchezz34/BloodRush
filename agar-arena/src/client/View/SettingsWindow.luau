--!strict
--[[
	SettingsWindow
	One line for each entry of Config.Settings: a switch when it only has two values, and
	otherwise two buttons to go up and down.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Ui = require(script.Parent.Ui)
local WindowView = require(script.Parent.WindowView)
local create = require(script.Parent.create)
local say = require(script.Parent.say)

local COLORS = Config.Theme.Ui
local FONTS = Config.Theme.Fonts
local WIDTH = 540
local ROW_HEIGHT = 50
local VALUE_WIDTH = 128
-- The settings whose values have a name, from their first one.
local NAMES: { [string]: { string } } = {
	Quality = { "Automatic", "QualityLow", "QualityMedium", "QualityHigh" },
	Invites = { "InvitesNobody", "InvitesFriends", "InvitesAnybody" },
}

export type Values = { [string]: number }

export type SettingsWindow = {
	Window: WindowView.WindowView,
	Show: (settings: Values) -> (),
}

local SettingsWindow = {}

local function describe(name: string, value: number): string
	if NAMES[name] then
		return say(NAMES[name][value + 1])
	elseif name == "Music" or name == "Effects" then
		return `{value} %`
	end
	return say(if value == 1 then "On" else "Off")
end

-- A round button with a minus or a plus sign made of bars.
local function stepButton(sign: number, x: number): TextButton
	local function bar(rotation: number): Frame
		return create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(14, 2.5),
			Rotation = rotation,
			BackgroundColor3 = COLORS.Text,
			BorderSizePixel = 0,
		})
	end
	return Ui.plainButton({
		Name = if sign > 0 then "More" else "Less",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, x, 0.5, 0),
		Size = UDim2.fromOffset(38, 38),
		BackgroundColor3 = COLORS.Outline,
		BackgroundTransparency = 0.55,
	}, if sign > 0 then { Ui.pill(), bar(0), bar(90) } else { Ui.pill(), bar(0) })
end

function SettingsWindow.new(parent: Instance, choose: (name: string, value: number) -> ()): SettingsWindow
	local window = WindowView.new(parent, "Settings", WIDTH, #Config.Settings * ROW_HEIGHT)
	local current: Values = {}
	local labels: { [string]: TextLabel } = {}
	local switches: { [string]: TextButton } = {}

	for index, setting in Config.Settings do
		local name = setting.Name
		local row = Ui.group({
			Name = name,
			Position = UDim2.fromOffset(2, (index - 1) * ROW_HEIGHT),
			Size = UDim2.new(1, -14, 0, ROW_HEIGHT),
			Parent = window.Content,
		}, {
			Ui.text({
				Name = "Caption",
				Size = UDim2.new(1, -230, 1, 0),
				TextSize = 17,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = say("Setting" .. name),
			}),
		})
		local value = Ui.text({
			Name = "Value",
			Size = UDim2.fromScale(1, 1),
			Font = FONTS.Strong,
			TextSize = 16,
		})
		labels[name] = value
		if setting.Max - setting.Min == setting.Step then
			local switch = Ui.plainButton({
				Name = "Switch",
				AnchorPoint = Vector2.new(0.5, 0.5),
				Position = UDim2.new(1, -111, 0.5, 0),
				Size = UDim2.fromOffset(VALUE_WIDTH - 20, 36),
				BackgroundTransparency = 0,
				Parent = row,
			}, { Ui.pill(), value })
			switch.Activated:Connect(function()
				choose(name, setting.Min + setting.Max - current[name])
			end)
			switches[name] = switch
		else
			local less, more = stepButton(-1, -202), stepButton(1, -20)
			less.Activated:Connect(function()
				choose(name, math.max(current[name] - setting.Step, setting.Min))
			end)
			more.Activated:Connect(function()
				choose(name, math.min(current[name] + setting.Step, setting.Max))
			end)
			value.AnchorPoint = Vector2.new(0.5, 0)
			value.Position = UDim2.new(1, -111, 0, 0)
			value.Size = UDim2.new(0, VALUE_WIDTH, 1, 0)
			for _, instance in { less, value, more } :: { any } do
				instance.Parent = row
			end
		end
	end

	return {
		Window = window,
		Show = function(settings: Values)
			for name, value in settings do
				current[name] = value
				labels[name].Text = describe(name, value)
				local switch = switches[name]
				if switch then
					switch.BackgroundColor3 = if value == 1 then COLORS.AccentStart else COLORS.Outline
					labels[name].TextColor3 = if value == 1 then COLORS.AccentText else COLORS.Text
				end
			end
		end,
	}
end

return SettingsWindow
