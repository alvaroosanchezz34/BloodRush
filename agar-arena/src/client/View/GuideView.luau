--!strict
--[[
	GuideView
	A card that explains something to whoever has just arrived, with a picture and the key
	that does it, and a line that reminds the others of the keys. They go over the mass, where
	they hide neither the cells nor the buttons.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local Fader = require(script.Parent.Fader)
local KeyView = require(script.Parent.KeyView)
local Pictures = require(script.Parent.Pictures)
local Ui = require(script.Parent.Ui)
local say = require(script.Parent.say)

local COLORS = Config.Theme.Ui
local HEIGHT, PICTURE, KEY_SIZE = 54, 38, 26
local SIDE, GAP = 14, 12
local ABOVE = 104 -- from the lower edge of the screen to the card
local ROW_HEIGHT, ROW_ABOVE = 24, 76
local WORD_WIDTH = 112 -- of what each key does
local FADE_SECONDS = 0.25

export type Lesson = {
	Id: string,
	Draw: (parent: GuiObject, color: Color3) -> (),
	Keys: { EnumItem }?, -- the ones that do it, from Config.Input
}

export type GuideView = {
	Card: Frame,
	Keys: Frame,
	Show: (id: string, text: string) -> (),
	Finish: () -> (), -- it has been done
	Hide: () -> (),
	Remind: (isShown: boolean) -> (),
	Place: (center: number, width: number) -> (),
}

local GuideView = {}

local function newRow(parent: Instance): Frame
	local row = Ui.group({ Name = "Keys", AnchorPoint = Vector2.new(0.5, 1), Parent = parent })
	local parts: { { Key: KeyView.KeyView, Word: TextLabel } } = {}
	for index, name in { "Split", "Throw" } do
		parts[index] = {
			Key = KeyView.new((Config.Input :: any)[name], ROW_HEIGHT, { Name = name, Parent = row }),
			Word = Ui.text({
				Name = "Word" .. name,
				Size = UDim2.fromOffset(WORD_WIDTH, ROW_HEIGHT),
				TextSize = 15,
				TextColor3 = COLORS.MutedText,
				TextXAlignment = Enum.TextXAlignment.Left,
				Text = say("Key" .. name),
				Parent = row,
			}, { Ui.textShadow() }),
		}
	end
	local function arrange()
		local x = 0
		for _, part in parts do
			part.Key.Frame.Position = UDim2.fromOffset(x, 0)
			x += part.Key.Width + 8
			part.Word.Position = UDim2.fromOffset(x, 0)
			x += WORD_WIDTH
		end
		row.Size = UDim2.fromOffset(x, ROW_HEIGHT)
	end
	KeyView.Changed:Connect(arrange)
	arrange()
	return row
end

function GuideView.new(parent: Instance, lessons: { Lesson }): GuideView
	local scale = Instance.new("UIScale")
	local outline = Ui.outline(0.1, COLORS.AccentStart)
	local label = Ui.text({
		Name = "Text",
		Position = UDim2.fromOffset(SIDE + PICTURE + GAP, 0),
		TextSize = 15,
		TextWrapped = true,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "",
	})
	local card = Ui.panel({
		Name = "Guide",
		AnchorPoint = Vector2.new(0.5, 1),
		BackgroundTransparency = 0.08,
		Parent = parent,
	}, { Ui.corner(18), outline, scale, label })
	local function newPicture(name: string): Frame
		return Ui.group({
			Name = name,
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, SIDE, 0.5, 0),
			Size = UDim2.fromOffset(PICTURE, PICTURE),
			Visible = false,
			Parent = card,
		})
	end
	local check = newPicture("Check")
	Pictures.icon(check, "Check", COLORS.Positive)
	-- Everything is built at once: what appears later could not be faded.
	local pictures: { [string]: Frame }, keys: { [string]: KeyView.KeyView } = {}, {}
	for _, lesson in lessons do
		pictures[lesson.Id] = newPicture(lesson.Id)
		lesson.Draw(pictures[lesson.Id], COLORS.AccentStart)
		keys[lesson.Id] = KeyView.new(lesson.Keys or {}, KEY_SIZE, {
			AnchorPoint = Vector2.new(1, 0.5),
			Position = UDim2.new(1, -SIDE, 0.5, 0),
			Parent = Ui.group({ Name = "Key" .. lesson.Id, Size = UDim2.fromScale(1, 1), Parent = card }),
		})
	end
	local row = newRow(parent)
	local cardFader, rowFader = Fader.new(card), Fader.new(row)

	local shown = "" -- Id of the lesson
	local function arrange()
		local key = keys[shown]
		local right = SIDE + (if key and key.Width > 0 then key.Width + GAP else 0)
		label.Size = UDim2.new(1, -(SIDE + PICTURE + GAP) - right, 1, 0)
	end
	KeyView.Changed:Connect(arrange)

	return {
		Card = card,
		Keys = row,
		Show = function(id: string, text: string)
			for each, picture in pictures do
				picture.Visible = each == id;
				(keys[each].Frame.Parent :: Frame).Visible = each == id
			end
			check.Visible = false
			outline.Color = COLORS.AccentStart
			label.Text = text
			if id ~= shown or not cardFader.Visible then
				Ui.pop(scale)
			end
			shown = id
			arrange()
			cardFader:Set(true, FADE_SECONDS)
		end,
		Finish = function()
			if pictures[shown] then
				pictures[shown].Visible = false
			end
			check.Visible = true
			outline.Color = COLORS.Positive
		end,
		Hide = function()
			cardFader:Set(false, FADE_SECONDS)
		end,
		Remind = function(isShown: boolean)
			rowFader:Set(isShown, FADE_SECONDS)
		end,
		Place = function(center: number, width: number)
			card.Position = UDim2.new(0, center, 1, -ABOVE)
			card.Size = UDim2.fromOffset(width, HEIGHT)
			row.Position = UDim2.new(0.5, 0, 1, -ROW_ABOVE - ROW_HEIGHT)
		end,
	}
end

return GuideView
