--!strict
--[[
	Fader
	Shows and hides a piece of interface, with everything inside it, by fading it. It
	remembers the transparency that each element had when the Fader was created.
]]

local TweenService = game:GetService("TweenService")

type Fade = { Instance: Instance, Property: string, Shown: number }

local Fader = {}
Fader.__index = Fader

export type Fader = typeof(setmetatable(
	{} :: {
		Visible: boolean,
		_root: GuiObject,
		_fades: { Fade },
		_token: number,
	},
	Fader
))

local function collect(instance: Instance, fades: { Fade })
	local function add(property: string)
		local shown = (instance :: any)[property]
		if shown < 1 then
			table.insert(fades, { Instance = instance, Property = property, Shown = shown })
		end
	end
	if instance:IsA("GuiObject") then
		add("BackgroundTransparency")
	end
	if instance:IsA("TextLabel") or instance:IsA("TextButton") then
		add("TextTransparency")
	end
	if instance:IsA("ImageLabel") then
		add("ImageTransparency")
	end
	if instance:IsA("UIStroke") then
		add("Transparency")
	end
end

-- `root` starts hidden.
function Fader.new(root: GuiObject): Fader
	local fades: { Fade } = {}
	collect(root, fades)
	for _, descendant in root:GetDescendants() do
		collect(descendant, fades)
	end
	for _, fade in fades do
		(fade.Instance :: any)[fade.Property] = 1
	end
	root.Visible = false
	return setmetatable({ Visible = false, _root = root, _fades = fades, _token = 0 }, Fader)
end

function Fader.Set(self: Fader, visible: boolean, seconds: number)
	if visible == self.Visible then
		return
	end
	self.Visible = visible
	self._token += 1
	local token = self._token
	if visible then
		self._root.Visible = true
	end
	local info = TweenInfo.new(seconds, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	for _, fade in self._fades do
		TweenService:Create(fade.Instance, info, { [fade.Property] = if visible then fade.Shown else 1 }):Play()
	end
	if not visible then
		task.delay(seconds, function()
			-- Unless it was shown again in the meantime.
			if self._token == token then
				self._root.Visible = false
			end
		end)
	end
end

return Fader
