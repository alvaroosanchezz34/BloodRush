--!strict
--[[
	CollectionWindow
	Every cosmetic, by kind: the ones that the player has can be worn at once, and the
	others say how to get them. There are too many to draw them all, so the grid only has
	tiles for the ones that are in view.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local Goods = require(Shared.Config.Goods)
local Choices = require(Shared.Progress.Choices)
local Items = require(Shared.Progress.Items)

local Action = require(script.Parent.Action)
local Pictures = require(script.Parent.Pictures)
local Purse = require(script.Parent.Purse)
local Scroll = require(script.Parent.Scroll)
local Showcase = require(script.Parent.Showcase)
local Tabs = require(script.Parent.Tabs)
local Ui = require(script.Parent.Ui)
local WindowView = require(script.Parent.WindowView)
local create = require(script.Parent.create)
local howToGet = require(script.Parent.howToGet)
local say = require(script.Parent.say)

local THEME = Config.Theme
local COLORS = THEME.Ui
local FONTS = THEME.Fonts
local KINDS: { string } = Items.KINDS :: any

local WIDTH, INNER = 790, 740
local LEFT_WIDTH = 206
local RIGHT_LEFT = LEFT_WIDTH + 14
local RIGHT_WIDTH = INNER - RIGHT_LEFT
local TABS_HEIGHT = 42
local GRID_TOP = TABS_HEIGHT + 12
local COLUMNS, TILE_GAP = 5, 8
local TILE_WIDTH = math.floor((RIGHT_WIDTH - 12 - (COLUMNS - 1) * TILE_GAP) / COLUMNS)
local TILE_HEIGHT = 102
local ROW_HEIGHT = TILE_HEIGHT + TILE_GAP
local PICTURE = 60
local LEAST_PREVIEW, MOST_PREVIEW = 150, 190
local DETAILS_HEIGHT = 150 -- what there is under the preview
local LEAST_HEIGHT, MOST_HEIGHT = 336, 520
local SPARE_HEIGHT = 118 -- between the height of the screen and that of the content

export type Actions = {
	Wear: (kind: string, id: string) -> (), -- "" is to wear none
	Buy: (id: string) -> (),
	LookAt: (ids: { string }) -> (),
}

export type State = {
	Profile: Choices.Profile,
	Fresh: Choices.Names,
	Paint: number, -- the one that the player has without choosing any
}

export type CollectionWindow = {
	Window: WindowView.WindowView,
	Show: (state: State) -> (),
	Fit: (screen: Vector2) -> (),
}

type Tile = {
	Frame: TextButton,
	Outline: UIStroke,
	Showcase: Showcase.Showcase,
	None: TextLabel, -- instead of a picture, for "wear none"
	Name: TextLabel,
	Shade: Frame,
	Dot: Frame,
	Check: Frame,
	Id: string?,
}

type Place = { Id: string, Weight: number } -- the lightest ones go first

local CollectionWindow = {}

local function newTile(press: (tile: Tile) -> ()): Tile
	local outline = Ui.outline()
	local showcase = Showcase.new({
		Position = UDim2.fromOffset((TILE_WIDTH - PICTURE) / 2, 7),
		Size = UDim2.fromOffset(PICTURE, PICTURE),
	})
	local none = Ui.text({
		Name = "None",
		Position = UDim2.fromOffset(0, 7),
		Size = UDim2.new(1, 0, 0, PICTURE),
		Font = FONTS.Display,
		TextSize = 26,
		TextColor3 = COLORS.MutedText,
		Text = "-",
	})
	local name = Ui.text({
		Name = "Name",
		Position = UDim2.new(0, 2, 1, -34),
		Size = UDim2.new(1, -4, 0, 30), -- two lines
		TextSize = 12,
		TextWrapped = true,
	})
	local shade = Ui.panel({
		Name = "Shade",
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = COLORS.Shade,
		BackgroundTransparency = 0.5,
		ZIndex = 40,
	}, { Ui.corner(12) })
	local dot = Ui.dot({ ZIndex = 42 })
	local check = Ui.group({
		Name = "Check",
		Position = UDim2.fromOffset(4, 4),
		Size = UDim2.fromOffset(18, 18),
		ZIndex = 41,
	})
	Pictures.icon(check, "Check", COLORS.AccentStart)
	local button = Ui.plainButton({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Size = UDim2.fromOffset(TILE_WIDTH, TILE_HEIGHT),
		BackgroundColor3 = COLORS.Outline,
		BackgroundTransparency = 0.84,
	}, { Ui.corner(12), outline, showcase.Frame, none, name, shade, dot, check })
	local tile: Tile = {
		Frame = button,
		Outline = outline,
		Showcase = showcase,
		None = none,
		Name = name,
		Shade = shade,
		Dot = dot,
		Check = check,
		Id = nil,
	}
	Ui.onPress(button, function()
		press(tile)
	end)
	return tile
end

function CollectionWindow.new(parent: Instance, actions: Actions): CollectionWindow
	local window = WindowView.new(parent, "Collection", WIDTH, LEAST_HEIGHT)
	local showPurse = Purse.inTitle(window.Frame)
	local content = window.Content
	local state: State? = nil
	local kind = 1 -- position in KINDS
	local selected = "" -- Id of the one in the preview
	local order: { string } = {} -- the Ids of this kind, as they are in the grid
	local gridHeight = LEAST_HEIGHT - GRID_TOP
	local above = 0 -- pixels of the grid that are over the view
	local tiles: { Tile } = {}

	-- On the left, how the player would look and what can be done with the selected one.
	local preview = Ui.group({ Name = "Preview", AnchorPoint = Vector2.new(0.5, 0) })
	local previewed = "" -- what is drawn in it
	local name = Ui.text({
		Name = "Name",
		Position = UDim2.fromOffset(8, 0),
		Size = UDim2.new(1, -16, 0, 22),
		Font = FONTS.Strong,
		TextSize = 15,
	})
	local rarity = Ui.text({
		Name = "Rarity",
		Position = UDim2.fromOffset(8, 23),
		Size = UDim2.new(1, -16, 0, 18),
		TextSize = 14,
	})
	local how = Ui.text({
		Name = "How",
		Position = UDim2.fromOffset(10, 43),
		Size = UDim2.new(1, -20, 0, 36),
		TextSize = 14,
		TextColor3 = COLORS.MutedText,
		TextWrapped = true,
	})
	local worn = false -- the selected one
	local action = Action.new({
		Name = "Act",
		Position = UDim2.new(0.5, 0, 0, 106),
		Size = UDim2.fromOffset(LEFT_WIDTH - 36, 44),
	}, function()
		local item = Items.find(selected)
		if state == nil then
			return
		elseif item and not Items.isOwned(item, state.Profile) then
			actions.Buy(selected)
		else
			actions.Wear(KINDS[kind], if worn then "" else selected)
		end
	end)
	local details = Ui.group(
		{ Name = "Details", Size = UDim2.new(1, 0, 0, DETAILS_HEIGHT) },
		{ name, rarity, how, action.Button } :: { any }
	)
	Ui.panel({
		Name = "Selected",
		Position = UDim2.fromOffset(1, 1),
		Size = UDim2.new(0, LEFT_WIDTH, 1, -2),
		BackgroundColor3 = COLORS.Outline,
		BackgroundTransparency = 0.84,
		Parent = content,
	}, { Ui.corner(14), Ui.outline(0.6), preview, details })

	-- On the right, the grid.
	local grid: ScrollingFrame = create("ScrollingFrame", {
		Name = "Grid",
		Position = UDim2.fromOffset(RIGHT_LEFT, GRID_TOP),
		Size = UDim2.fromOffset(RIGHT_WIDTH + 2, gridHeight),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 5,
		ScrollBarImageColor3 = COLORS.Outline,
		ScrollingDirection = Enum.ScrollingDirection.Y,
		Parent = content,
	})

	local function paintOf(current: State): number
		local item = Items.find(current.Profile.Look.Paint)
		return if item then item.Index else current.Paint
	end

	local function showSelected(current: State)
		local profile = current.Profile
		local item = Items.find(selected)
		local look = table.clone(profile.Look) :: any
		look[KINDS[kind]] = selected
		local outfit = Choices.outfit(look, current.Paint)
		local moves = item ~= nil and (item.Kind == "Trail" or item.Kind == "Burst")
		local key = `{outfit.Skin}/{outfit.Paint}/{outfit.Hat}/{moves and selected}`
		if key ~= previewed then
			previewed = key
			preview:ClearAllChildren()
			if item and moves then
				Pictures.item(preview, item, outfit.Paint)
			else
				Pictures.cell(preview, outfit, 0)
			end
		end
		worn = (profile.Look :: any)[KINDS[kind]] == selected
		if item == nil then
			name.Text = say(if KINDS[kind] == "Paint" then "Automatic" else "None")
			rarity.Text, how.Text = "", ""
			action.Show(if worn then "Off" else "Accent", say(if worn then "Worn" else "Wear"), worn and "Check" or nil)
			return
		end
		name.Text = say("Item" .. item.Id)
		rarity.Text = Showcase.describe(item)
		rarity.TextColor3 = THEME.Rarities[item.Rarity]
		how.Text = howToGet(item)
		local price = Config.Rarities[item.Rarity].Price
		if Items.isOwned(item, profile) then
			if worn and item.Kind == "Skin" then
				action.Show("Off", say("Worn"), "Check")
			elseif worn then
				action.Show("Quiet", say("TakeOff"))
			else
				action.Show("Accent", say("Wear"))
			end
		elseif item.Unlock.Kind == "Chest" then
			-- The same button puts things on: nobody should buy one by accident.
			action.ShowPrice(price, profile.Sparks, true)
		else
			action.Show("Off", say("Locked"), "Lock")
		end
	end

	local function showTile(tile: Tile, id: string?, current: State)
		tile.Id = id
		tile.Frame.Visible = id ~= nil
		if id == nil then
			return
		end
		local item = Items.find(id)
		tile.Frame.Name = if id == "" then "None" else id
		tile.None.Visible, tile.Showcase.Frame.Visible = item == nil, item ~= nil
		local color = COLORS.Outline
		if item then
			tile.Showcase.Draw({ Goods.item(id) }, paintOf(current))
			tile.Name.Text = say("Item" .. id)
			color = THEME.Rarities[item.Rarity]
		else
			tile.Name.Text = say(if KINDS[kind] == "Paint" then "Automatic" else "None")
		end
		local isSelected = id == selected
		tile.Outline.Color = if isSelected then COLORS.AccentStart else color
		tile.Outline.Thickness = if isSelected then 3 else 1.5
		tile.Outline.Transparency = if isSelected then 0 else 0.45
		tile.Shade.Visible = item ~= nil and not Items.isOwned(item, current.Profile)
		tile.Dot.Visible = current.Fresh[id] == true
		tile.Check.Visible = (current.Profile.Look :: any)[KINDS[kind]] == id
	end

	-- Each row of tiles goes to a row of the grid that is in view, and there is one more on
	-- each side, so that there is always something to see and to choose with a gamepad.
	local function showGrid()
		local current = state
		if current == nil then
			return
		end
		local rows = #tiles / COLUMNS
		local first = math.max(math.floor(above / ROW_HEIGHT) - 1, 0)
		for row = first, first + rows - 1 do
			for column = 0, COLUMNS - 1 do
				local tile = tiles[row % rows * COLUMNS + column + 1]
				tile.Frame.Position = UDim2.fromOffset(
					2 + column * (TILE_WIDTH + TILE_GAP) + TILE_WIDTH / 2,
					2 + row * ROW_HEIGHT + TILE_HEIGHT / 2
				)
				showTile(tile, order[row * COLUMNS + column + 1], current)
			end
		end
	end

	local tabs: Tabs.Tabs
	local function show()
		local current = state
		if current == nil then
			return
		end
		for index, each in KINDS do
			local owned, all, fresh = 0, 0, false
			for _, item in Items.All do
				if item.Kind == each then
					all += 1
					owned += if Items.isOwned(item, current.Profile) then 1 else 0
					fresh = fresh or current.Fresh[item.Id] == true
				end
			end
			tabs.Notes[index].Text = `{owned} / {all}`
			tabs.Dots[index].Visible = fresh
		end
		showSelected(current)
		showGrid()
	end

	-- What the player has goes first, and what is new before that.
	local function sort()
		local current = state
		if current == nil then
			return
		end
		local list: { Place } = {}
		for _, item in Items.All do
			if item.Kind == KINDS[kind] then
				local weight = item.Rarity * 1000 + item.Index
				if current.Fresh[item.Id] then
					weight -= 200000
				elseif Items.isOwned(item, current.Profile) then
					weight -= 100000
				end
				table.insert(list, { Id = item.Id, Weight = weight })
			end
		end
		table.sort(list, function(a: Place, b: Place)
			return a.Weight < b.Weight
		end)
		table.clear(order)
		if KINDS[kind] ~= "Skin" then
			table.insert(order, "") -- to wear none
		end
		for _, each in list do
			table.insert(order, each.Id)
		end
		grid.CanvasSize = UDim2.fromOffset(0, math.ceil(#order / COLUMNS) * ROW_HEIGHT)
		grid.CanvasPosition = Vector2.zero
		above = 0
	end

	local function choose(index: number)
		kind = index
		tabs.Set(index)
		if state then
			selected = (state.Profile.Look :: any)[KINDS[kind]]
			sort()
			show()
		end
	end

	local function press(tile: Tile)
		local id, current = tile.Id, state
		if id == nil or current == nil then
			return
		end
		local item = Items.find(id)
		if id == selected and not worn and (item == nil or Items.isOwned(item, current.Profile)) then
			actions.Wear(KINDS[kind], id) -- the second time, it is to wear it
			return
		end
		selected = id
		actions.LookAt({ id })
		show()
	end

	local function arrange(height: number)
		gridHeight = height - GRID_TOP
		grid.Size = UDim2.fromOffset(RIGHT_WIDTH + 2, gridHeight)
		-- What is left over goes to the preview and, after that, to the space around it.
		local side = math.clamp(height - DETAILS_HEIGHT - 36, LEAST_PREVIEW, MOST_PREVIEW)
		local top = math.round((height - DETAILS_HEIGHT - side) / 2.6)
		preview.Position = UDim2.new(0.5, 0, 0, top)
		preview.Size = UDim2.fromOffset(side, side)
		details.Position = UDim2.fromOffset(0, top + side + 10)
		-- The ones that fit, one more for when two are only seen in part, and the other two.
		for _ = #tiles + 1, (math.ceil(gridHeight / ROW_HEIGHT) + 3) * COLUMNS do
			local tile = newTile(press)
			tile.Frame.Parent = grid
			table.insert(tiles, tile)
		end
		showGrid()
	end

	local names: { string } = {}
	for index, each in KINDS do
		names[index] = say("Tab" .. each)
	end
	tabs = Tabs.new(content, KINDS, names, RIGHT_LEFT, RIGHT_WIDTH, TABS_HEIGHT, choose)
	for _, button in tabs.Buttons do
		(button:FindFirstChild("Label") :: TextLabel).Position = UDim2.fromOffset(0, -5)
	end
	tabs.Set(kind)
	arrange(LEAST_HEIGHT)
	Scroll.watch(grid, function(place: Vector2)
		above = place.Y
		showGrid()
	end)

	local open = window.Open
	window.Open = function()
		open()
		choose(kind)
	end

	return {
		Window = window,
		Show = function(newState: State)
			state = newState
			showPurse(newState.Profile)
			show()
		end,
		Fit = function(screen: Vector2)
			local height = math.clamp(screen.Y - SPARE_HEIGHT, LEAST_HEIGHT, MOST_HEIGHT)
			window.SetHeight(height)
			window.Fit(screen)
			arrange(height)
		end,
	}
end

return CollectionWindow
