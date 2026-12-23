--!strict
--[[
	KeyView
	The picture of the key, or of the button of the gamepad, that does something with the
	device that the player is using. With a touch screen there is nothing to see.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Config = require(ReplicatedStorage.Shared.Config)
local Signal = require(ReplicatedStorage.Shared.Util.Signal)

local Ui = require(script.Parent.Ui)
local create = require(script.Parent.create)
local say = require(script.Parent.say)

local COLORS = Config.Theme.Ui
local LETTER = 0.66 -- width of a letter, compared with its height
local SIDES = 12 -- pixels around the name of a key

export type KeyView = {
	Frame: Frame,
	Width: number, -- 0 when there is no key to show
	Keys: { EnumItem }, -- the ones that do it, from Config.Input
	_height: number,
	_cap: Frame,
	_label: TextLabel,
	_picture: ImageLabel,
}

-- Which one of some keys the player has to be told about.
type Choose = (keys: { EnumItem }) -> Enum.KeyCode?

local views: { KeyView } = {}
local choose: Choose = function(_keys)
	return nil
end

local KeyView = {
	Changed = Signal.new(), -- the player uses another device: they have other sizes now
}

local function draw(view: KeyView)
	local key = choose(view.Keys)
	view.Frame.Visible = key ~= nil
	view.Width = 0
	if key == nil then
		return
	end
	local isPad = string.find(key.Name, "^Button") ~= nil or string.find(key.Name, "^Thumbstick") ~= nil
	-- Roblox has the pictures of the gamepads: the ones of PlayStation are not those of Xbox.
	local image = if isPad then UserInputService:GetImageForKeyCode(key) else ""
	local text = ""
	if isPad then
		text = (string.gsub(string.gsub(key.Name, "Button", ""), "Thumbstick1", "L"))
	elseif key == Enum.KeyCode.Space then
		text = say("KeySpace")
	else
		-- Not the name of the key: the letters are in other places on some keyboards.
		text = UserInputService:GetStringForKeyCode(key)
	end
	view._picture.Visible, view._cap.Visible = image ~= "", image == ""
	view._picture.Image, view._label.Text = image, text
	view.Width = view._height
	if image == "" then
		local letters = (utf8.len(text) or 0) * view._label.TextSize * LETTER
		view.Width = math.max(math.ceil(letters + SIDES), view._height)
	end
	view.Frame.Size = UDim2.fromOffset(view.Width, view._height)
end

function KeyView.new(keys: { EnumItem }, height: number, properties: { [string]: any }): KeyView
	local label = Ui.text({
		Name = "Key",
		Size = UDim2.fromScale(1, 1),
		Font = Config.Theme.Fonts.Strong,
		TextSize = math.round(height * 0.56),
		ZIndex = 2,
	})
	local cap = Ui.panel({
		Name = "Cap",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COLORS.Shade,
		BackgroundTransparency = 0.15,
	}, { Ui.corner(math.round(height * 0.3)), Ui.outline(0.2, COLORS.MutedText), label })
	local picture: ImageLabel = create("ImageLabel", {
		Name = "Picture",
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1.12, 1.12), -- they have some empty space around
		BackgroundTransparency = 1,
		ScaleType = Enum.ScaleType.Fit,
	})
	local frame = Ui.group({ Name = "KeyView" }, { cap, picture } :: { any })
	for name, value in properties do
		frame[name] = value
	end
	local view: KeyView = {
		Frame = frame,
		Width = 0,
		Keys = keys,
		_height = height,
		_cap = cap,
		_label = label,
		_picture = picture,
	}
	table.insert(views, view)
	frame.Destroying:Once(function()
		table.remove(views, table.find(views, view) :: number)
	end)
	draw(view)
	return view
end

-- The player is using another device.
function KeyView.use(chooseKey: Choose)
	choose = chooseKey
	for _, view in views do
		draw(view)
	end
	KeyView.Changed:Fire()
end

return KeyView
