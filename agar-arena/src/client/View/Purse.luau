--!strict
--[[
	Purse
	How many sparks and tickets the player has: a chip for each one, with its icon. The
	menu has them at the top, and the windows where they are spent next to their title.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Choices = require(Shared.Progress.Choices)

local Pictures = require(script.Parent.Pictures)
local Ui = require(script.Parent.Ui)

local THEME = Config.Theme
local HEIGHT, GAP = 36, 8
local WIDTHS = { Sparks = 126, Tickets = 84 }
local RIGHT = 70 -- what the button that closes a window takes up

export type Purse = {
	Sparks: Frame,
	Tickets: Frame,
	Show: (profile: Choices.Profile) -> (),
}

local Purse = {}

local function newChip(name: string, icon: string): (Frame, TextLabel)
	local holder = Ui.group({
		Name = "Icon",
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 10, 0.5, 0),
		Size = UDim2.fromOffset(22, 22),
	})
	Pictures.icon(holder, icon)
	local amount = Ui.text({
		Name = "Amount",
		Position = UDim2.fromOffset(34, 0),
		Size = UDim2.new(1, -44, 1, 0),
		Font = THEME.Fonts.Strong,
		TextSize = 15,
		Text = "",
	})
	return Ui.panel({ Name = name }, { Ui.pill(), Ui.outline(), holder, amount }), amount
end

-- The two chips, for whoever is going to place them.
function Purse.new(): Purse
	local sparks, sparksText = newChip("Sparks", "Sparks")
	local tickets, ticketsText = newChip("Tickets", "Ticket")
	return {
		Sparks = sparks,
		Tickets = tickets,
		Show = function(profile: Choices.Profile)
			sparksText.Text = Ui.number(profile.Sparks)
			sparksText.TextSize = if profile.Sparks < 1e6 then 15 else 13
			ticketsText.Text = Ui.number(profile.Stock.Ticket or 0)
		end,
	}
end

-- The two chips in the title of a window. Returns what writes the amounts.
function Purse.inTitle(window: Frame): (profile: Choices.Profile) -> ()
	local purse = Purse.new()
	local right = -RIGHT
	for _, chip in { purse.Tickets, purse.Sparks } do
		local width = (WIDTHS :: any)[chip.Name]
		chip.AnchorPoint = Vector2.new(1, 0.5)
		chip.Position = UDim2.new(1, right, 0, 34)
		chip.Size = UDim2.fromOffset(width, HEIGHT)
		chip.Parent = window
		right -= width + GAP
	end
	return purse.Show
end

return Purse
