--!strict
--[[
	Toast
	A short message over everything else: what cannot be done and why, or something that has
	happened meanwhile.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Fader = require(script.Parent.Fader)
local Ui = require(script.Parent.Ui)

local FADE_SECONDS = 0.2
local SECONDS = 2.6 -- that it stays

export type Toast = {
	Frame: Frame,
	Say: (message: string, color: Color3?) -> (), -- red unless it is said otherwise
	Update: (dt: number) -> (),
}

local Toast = {}

function Toast.new(parent: Instance): Toast
	local danger = Config.Theme.Ui.Danger
	local outline = Ui.outline(0.1, danger)
	local label = Ui.text({
		Name = "Message",
		Size = UDim2.fromScale(1, 1),
		Font = Config.Theme.Fonts.Strong,
		TextSize = 16,
		Text = "",
	})
	local frame = Ui.panel({
		Name = "Toast",
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -26),
		Size = UDim2.fromOffset(460, 46),
		BackgroundTransparency = 0.05,
		ZIndex = 90,
		Parent = parent,
	}, { Ui.pill(), outline, label })
	local fader = Fader.new(frame)
	local rest = 0
	return {
		Frame = frame,
		Say = function(message: string, color: Color3?)
			label.Text = message
			outline.Color = color or danger
			rest = SECONDS
			fader:Set(true, FADE_SECONDS)
		end,
		Update = function(dt: number)
			if rest > 0 then
				rest -= dt
				if rest <= 0 then
					fader:Set(false, FADE_SECONDS)
				end
			end
		end,
	}
end

return Toast
