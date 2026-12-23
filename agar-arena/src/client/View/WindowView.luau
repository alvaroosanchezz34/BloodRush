--!strict
--[[
	WindowView
	The frame that all the windows share: a title, a button to close it and a content that
	can be scrolled when the screen is not tall enough. A window that is wider than the
	screen is reduced, and also a little when that is enough to see all of it.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local KeyView = require(script.Parent.KeyView)
local Ui = require(script.Parent.Ui)
local create = require(script.Parent.create)
local say = require(script.Parent.say)

local COLORS = Config.Theme.Ui
local FONTS = Config.Theme.Fonts
local MARGIN = 20 -- to the edges of the screen
local TITLE_HEIGHT = 60
local BOTTOM = 18 -- between the content and the lower edge
local LEAST_SCALE = 0.86 -- to which a window is reduced so that its height fits

export type WindowView = {
	Frame: Frame,
	Content: ScrollingFrame,
	Close: TextButton,
	Open: () -> (),
	Fit: (screen: Vector2) -> (), -- the size of the canvas has changed
	SetHeight: (height: number) -> (), -- of the content
}

local WindowView = {}

-- `height` is that of its content, which is 40 pixels narrower than the window.
function WindowView.new(parent: Instance, name: string, width: number, height: number): WindowView
	local scale = Instance.new("UIScale")
	local fitted = 1 -- scale with which it fits in the screen
	local wanted = TITLE_HEIGHT + height + BOTTOM
	local available: Vector2? = nil -- the canvas without the margins
	local content: ScrollingFrame = create("ScrollingFrame", {
		Name = "Content",
		Position = UDim2.fromOffset(24, TITLE_HEIGHT),
		Size = UDim2.new(1, -30, 1, -TITLE_HEIGHT - BOTTOM),
		CanvasSize = UDim2.fromOffset(0, height),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = COLORS.Outline,
		ScrollingDirection = Enum.ScrollingDirection.Y,
	})
	local close = Ui.plainButton({
		Name = "Close",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.new(1, -36, 0, 34),
		Size = UDim2.fromOffset(44, 44),
		BackgroundColor3 = COLORS.Outline,
		BackgroundTransparency = 0.6,
		SelectionOrder = 10, -- the last thing that somebody comes to a window for
	}, {
		Ui.pill(),
		KeyView.new(Config.Input.Decline, 22, {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.new(1, -5, 1, -11),
			ZIndex = 3,
		}).Frame,
		-- A cross made of two bars.
		create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(16, 2.5),
			Rotation = 45,
			BackgroundColor3 = COLORS.Text,
			BorderSizePixel = 0,
		}),
		create("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(16, 2.5),
			Rotation = -45,
			BackgroundColor3 = COLORS.Text,
			BorderSizePixel = 0,
		}),
	})
	local frame = Ui.panel({
		Name = name,
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(width, wanted),
		BackgroundTransparency = 0.06,
		Visible = false,
		Active = true, -- touches on it do not reach what is behind
		Parent = parent,
	}, {
		Ui.corner(20),
		Ui.outline(),
		scale,
		Ui.text({
			Name = "Title",
			Position = UDim2.fromOffset(26, 12),
			Size = UDim2.new(1, -100, 0, 44),
			Font = FONTS.Display,
			TextSize = 24,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = say(name),
		}),
		close,
		content,
	})
	local function fit()
		if available then
			local byHeight = math.max(available.Y / wanted, LEAST_SCALE)
			fitted = math.min(available.X / width, byHeight, 1)
			scale.Scale = fitted
			frame.Size = UDim2.fromOffset(width, math.min(wanted, available.Y / fitted))
		end
	end
	return {
		Frame = frame,
		Content = content,
		Close = close,
		Open = function()
			frame.Visible = true
			content.CanvasPosition = Vector2.zero
			Ui.pop(scale, fitted)
		end,
		Fit = function(screen: Vector2)
			available = screen - 2 * Vector2.new(MARGIN, MARGIN)
			fit()
		end,
		SetHeight = function(newHeight: number)
			wanted = TITLE_HEIGHT + newHeight + BOTTOM
			content.CanvasSize = UDim2.fromOffset(0, newHeight)
			fit()
		end,
	}
end

return WindowView
