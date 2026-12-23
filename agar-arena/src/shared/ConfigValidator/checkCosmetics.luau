--!strict
--[[
	checkCosmetics
	The part of ConfigValidator about how cells can look: that everything can be drawn and
	that everything can be obtained.
]]

local Items = require(script.Parent.Parent.Progress.Items)

local checkNumber = require(script.Parent.checkNumber)

type Check = checkNumber.Check

-- How far a shape gets from the centre: the edge of a disc or the farthest corner of a box.
local function reachOf(shape: any): number
	if shape.Round then
		return math.sqrt(shape.X ^ 2 + shape.Z ^ 2) + shape.Width / 2
	end
	local sin, cos = math.sin(math.rad(shape.Angle)), math.cos(math.rad(shape.Angle))
	local x, z = math.abs(shape.X * cos + shape.Z * sin), math.abs(shape.Z * cos - shape.X * sin)
	return math.sqrt((x + shape.Width / 2) ^ 2 + (z + shape.Length / 2) ^ 2)
end

-- Each layer takes some height, and there is one stack for all the cells. Layer 0 would be
-- neither over the cell nor under it.
local function checkLayers(name: string, shapes: { any }, low: number, high: number, check: Check)
	for _, shape in shapes do
		check(
			shape.Layer ~= 0 and shape.Layer >= low and shape.Layer <= high,
			`a shape of {name} is in a layer that is not drawn: {shape.Layer}`
		)
	end
end

local function checkUnlock(config: any, item: any, check: Check)
	local kind, value = item.Unlock.Kind, item.Unlock.Value
	local lists = {
		Gacha = config.Shop.Gacha.Collections,
		Pass = config.Pass.Seasons,
		Pack = config.Shop.Packs,
	}
	if kind == "Level" then
		checkNumber(check, `the level of {item.Id}`, value, 1, config.Contest.Levels.Max, true)
	elseif Items.FEATS[kind] then
		check(value > 0, `{item.Id} needs something above 0 of {kind}`)
	elseif lists[kind] then
		check(lists[kind][value] ~= nil, `{item.Id} comes from a {kind} that does not exist: {value}`)
	else
		-- The places of the cup are in checkCup.
		check(kind == "Chest" or kind == "Cup", `{item.Id} is unlocked by something unknown: {kind}`)
	end
end

-- Whoever arrives has to find something to wear.
local function isForEverybody(item: any): boolean
	return item.Unlock.Kind == "Level" and item.Unlock.Value <= 1
end

local function checkSkins(config: any, check: Check)
	check(isForEverybody(config.Skins[1]), "the first skin must be available for everybody")
	for _, skin in config.Skins do
		checkLayers(skin.Id, skin.Shapes, 1, 6, check)
		for _, shape in skin.Shapes do
			-- Those that look where the cell is heading move that much at full speed.
			check(reachOf(shape) + math.abs(shape.Look) <= 1, `a shape of the skin {skin.Id} comes out of the cell`)
		end
	end
end

local function checkPaints(config: any, check: Check)
	check(isForEverybody(config.Paints[1]), "the first paint must be available for everybody")
	for _, paint in config.Paints do
		if paint.Cycle then
			check(#paint.Cycle >= 2, `the paint {paint.Id} needs two colours to change between them`)
			checkNumber(check, `the CycleSeconds of {paint.Id}`, paint.CycleSeconds, 1, 60)
		end
	end
end

local function checkMarks(config: any, check: Check)
	for name, shapes in config.Glyphs do
		checkLayers(name, shapes, 1, 3, check)
	end
	for _, trail in config.Trails do
		check(config.Glyphs[trail.Glyph] ~= nil, `{trail.Id} uses a glyph that does not exist: {trail.Glyph}`)
		checkNumber(check, `the Size of {trail.Id}`, trail.Size, 0.05, 1)
		checkNumber(check, `the Gap of {trail.Id}`, trail.Gap, 0.2, 5) -- closer ones would be too many
		checkNumber(check, `the Seconds of {trail.Id}`, trail.Seconds, 0.1, 2)
		checkNumber(check, `the Spread of {trail.Id}`, trail.Spread, 0, 1)
	end
	for _, burst in config.Bursts do
		check(config.Glyphs[burst.Glyph] ~= nil, `{burst.Id} uses a glyph that does not exist: {burst.Glyph}`)
		checkNumber(check, `the Count of {burst.Id}`, burst.Count, 1, 40, true)
		checkNumber(check, `the Size of {burst.Id}`, burst.Size, 0.05, 1)
		checkNumber(check, `the Reach of {burst.Id}`, burst.Reach, 0, 5)
		checkNumber(check, `the Seconds of {burst.Id}`, burst.Seconds, 0.1, 2)
		check(#burst.Rings <= 3, `{burst.Id} has too many rings (3 at most)`)
	end
end

return function(config: any, check: Check)
	local known: { [string]: boolean } = {}
	for _, list in { config.Skins, config.Paints, config.Hats, config.Trails, config.Bursts } do
		check(#list >= 1 and #list <= 255, "every kind of cosmetic must have between 1 and 255")
		for _, item in list do
			check(not known[item.Id], `there are two cosmetics called {item.Id}`)
			known[item.Id] = true
			checkNumber(check, `the Rarity of {item.Id}`, item.Rarity, 1, #config.Rarities, true)
			checkUnlock(config, item, check)
		end
	end
	checkSkins(config, check)
	checkPaints(config, check)
	checkMarks(config, check)
	for _, hat in config.Hats do
		checkNumber(check, `the Width of {hat.Id}`, hat.Width, 0.1, 2)
		checkLayers(hat.Id, hat.Shapes, -4, 6, check)
	end
end
