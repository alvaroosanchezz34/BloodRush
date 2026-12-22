--!strict
--[[
	Action
	A button for something that costs or gives: an icon and a text together in its middle.
	What cannot be undone asks to be pressed twice.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Pictures = require(script.Parent.Pictures)
local Ui = require(script.Parent.Ui)
local say = require(script.Parent.say)

local COLORS = Config.Theme.Ui
local WHITE = Color3.new(1, 1, 1)
local SURE_SECONDS = 2.5 -- that it waits for the second time
-- Width of a letter, compared with its height. It is only used to centre the icon and the
-- text together, so it does not need to be exact.
local LETTER = 0.64

-- "Accent": the main thing to do. "Quiet": something else. "Off": it does nothing.
export type Style = string

export type Action = {
	Button: TextButton,
	-- `icon` is one of View/Icons.
	Show: (style: Style, text: string, icon: string?) -> (),
	-- Something that costs sparks, for somebody who has `sparks`. With `asksTwice`, the first
	-- touch only asks whether they are sure.
	ShowPrice: (price: number, sparks: number, asksTwice: boolean?) -> (),
}

local Action = {}

-- `properties` need a Size in pixels.
function Action.new(properties: { [string]: any }, act: () -> ()): Action
	local width, height = properties.Size.X.Offset, properties.Size.Y.Offset
	local textSize = math.round(math.clamp(height * 0.4, 12, 20))
	local iconSize = math.round(textSize * 1.35)
	local gradient, outline = Ui.gradient(), Ui.outline()
	local holder = Ui.group({
		Name = "Icon",
		AnchorPoint = Vector2.new(0, 0.5),
		Size = UDim2.fromOffset(iconSize, iconSize),
	})
	local label = Ui.text({
		Name = "Label",
		Size = UDim2.fromScale(1, 1),
		Font = Config.Theme.Fonts.Strong,
		TextSize = textSize,
	})
	local button = Ui.plainButton({ AnchorPoint = Vector2.new(0.5, 0.5) }, {
		Ui.pill(),
		gradient,
		outline,
		holder,
		label,
	})
	for name, value in properties do
		(button :: any)[name] = value
	end

	local style, text, icon, asksTwice = "Off", "", nil :: string?, false
	local drawn: string? = nil -- the icon that is in the holder
	local asked = 0 -- it changes each time that the player is asked whether they are sure

	local function write(shown: string, shownIcon: string?)
		local iconWidth = if shownIcon then iconSize + 6 else 0
		local textWidth = math.ceil(math.min((utf8.len(shown) or 0) * textSize * LETTER, width - 16 - iconWidth))
		local left = (width - textWidth - iconWidth) / 2
		holder.Visible = shownIcon ~= nil
		holder.Position = UDim2.new(0, left, 0.5, 0)
		if shownIcon and shownIcon ~= drawn then
			drawn = shownIcon
			holder:ClearAllChildren()
			Pictures.icon(holder, shownIcon)
		end
		label.Text = shown
		label.Position = UDim2.fromOffset(if shownIcon then left + iconWidth else 0, 0)
		label.Size = if shownIcon then UDim2.new(0, textWidth, 1, 0) else UDim2.fromScale(1, 1)
	end

	button.Activated:Connect(function()
		if style == "Off" then
			return
		elseif asksTwice and asked == 0 then
			asked = os.clock()
			local moment = asked
			write(say("Sure"), nil)
			task.delay(SURE_SECONDS, function()
				if asked == moment then
					asked = 0
					write(text, icon)
				end
			end)
			return
		end
		asked = 0
		write(text, icon)
		act()
	end)

	local function show(newStyle: Style, newText: string, newIcon: string?)
		if newStyle == style and newText == text and newIcon == icon then
			return
		end
		style, text, icon, asked = newStyle, newText, newIcon, 0
		local isAccent = style == "Accent"
		gradient.Enabled, outline.Enabled = isAccent, not isAccent
		button.BackgroundColor3 = if isAccent then WHITE else COLORS.Panel
		button.BackgroundTransparency = if isAccent then 0 elseif style == "Off" then 0.7 else 0.2
		label.TextColor3 = if isAccent
			then COLORS.AccentText
			elseif style == "Off" then COLORS.MutedText
			else COLORS.Text
		write(text, icon)
	end

	return {
		Button = button,
		Show = function(newStyle: Style, newText: string, newIcon: string?)
			asksTwice = false
			show(newStyle, newText, newIcon)
		end,
		ShowPrice = function(price: number, sparks: number, twice: boolean?)
			local isEnough = sparks >= price
			-- Without enough sparks, a touch says how many are missing: there is nothing to ask.
			asksTwice = twice == true and isEnough
			show(if isEnough then "Accent" else "Quiet", Ui.number(price), "Sparks")
		end,
	}
end

return Action
