--[[
	The arena of each mode, as the list of pieces that form it.
]]

local Engine = require("../harness/Engine")
local check = require("../harness/check")

return function(test)
	local sandbox = Engine.new():Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local ArenaBlueprint = sandbox:Require("Client/View/ArenaBlueprint")

	local BORDER = Config.Arena.Border

	-- The same test for the arena of every mode.
	local function testAll(name: string, run: (pieces: { any }, rules: any) -> ())
		test(name, function()
			for _, rules in Config.Modes do
				run(ArenaBlueprint.build(rules), rules)
			end
		end)
	end

	local function named(pieces: { any }, name: string): { any }
		local found = {}
		for _, piece in pieces do
			if piece.Name == name then
				table.insert(found, piece)
			end
		end
		return found
	end

	testAll("the arena needs few parts and each one is valid", function(pieces, rules)
		local parts = 0
		for _, piece in pieces do
			parts += if piece.Round then 3 else 1
			check.between(piece.SizeX, 0.05, 2048, `{piece.Name} size in {rules.Id}`)
			check.between(piece.SizeZ, 0.05, 2048, `{piece.Name} size in {rules.Id}`)
		end
		check.that(parts < 450, `{parts} parts in {rules.Id}`)
	end)

	testAll("grid lines end under the ring", function(pieces, rules)
		local lines = named(pieces, "Line")
		for _, piece in named(pieces, "MajorLine") do
			table.insert(lines, piece)
		end
		check.that(#lines > 20, "there is no grid")
		local ring = named(pieces, "Border")[1]
		for _, piece in lines do
			local offset, half = math.max(math.abs(piece.X), math.abs(piece.Z)), math.max(piece.SizeX, piece.SizeZ) / 2
			local reach = math.sqrt(offset ^ 2 + half ^ 2)
			check.between(reach, rules.Radius + 0.1, rules.Radius + BORDER.Width - 0.1)
			check.that(piece.Level < ring.Level, "the lines are drawn over the ring")
		end
	end)

	testAll("the ring starts where cells stop and has no gaps", function(pieces, rules)
		local border = named(pieces, "Border")
		check.equal(#border, BORDER.Segments)
		local step = 2 * math.pi / #border
		for index, piece in border do
			local distance = math.sqrt(piece.X ^ 2 + piece.Z ^ 2)
			check.near(distance - piece.SizeX / 2, rules.Radius, 1e-6, "inner face")
			-- Neighbours meet at the outer corners.
			local half = math.atan2(piece.SizeZ / 2, distance + piece.SizeX / 2)
			check.near(half, step / 2, 1e-9, "half of the angle covered")
			local neighbour = border[index % #border + 1]
			check.that(neighbour.Level ~= piece.Level, "overlapping neighbours share their height")
			-- The narrow side points to the centre.
			check.near(math.cos(piece.Angle) * piece.X - math.sin(piece.Angle) * piece.Z, distance, 1e-6, "rotation")
		end
	end)

	testAll("pieces of different colours that overlap never share their height", function(pieces)
		local levels: { [number]: string } = {}
		for _, piece in pieces do
			local kind = if piece.Name == "Glow" or piece.Name == "Floor"
				then `{piece.Name} {piece.Level} {piece.SizeX}`
				else piece.Name
			local known = levels[piece.Level]
			local apart = piece.Name == "Border" or known == "Border" -- the ring is outside the floor
			check.that(known == nil or known == kind or apart, `{kind} and {known} share the level {piece.Level}`)
			levels[piece.Level] = kind
			check.that(piece.Level < 0, `{kind} is over the playing surface`)
		end
	end)

	testAll("the backdrop fills any view", function(pieces, rules)
		local tiles = named(pieces, "Void")
		local reach = math.huge
		for _, tile in tiles do
			reach = math.min(reach, math.abs(tile.X) + tile.SizeX / 2, math.abs(tile.Z) + tile.SizeZ / 2)
		end
		check.equal(#tiles, 4)
		local widest = Config.Camera.MaxViewHeight * Config.Camera.ReferenceAspect / 2
		check.that(reach > rules.Radius + widest, `the backdrop only reaches {reach} studs`)
	end)

	test("each mode has an arena that is easy to tell from the others", function()
		local floors: { any } = {}
		for _, rules in Config.Modes do
			local pieces = ArenaBlueprint.build(rules)
			local floor = named(pieces, "Floor")
			table.insert(floors, { Id = rules.Id, Color = floor[#floor].Color })
		end
		for index, one in floors do
			for other = index + 1, #floors do
				local a, b = one.Color, floors[other].Color
				local difference = math.abs(a.R - b.R) + math.abs(a.G - b.G) + math.abs(a.B - b.B)
				check.that(difference > 0.05, `the floors of {one.Id} and {floors[other].Id} look the same`)
			end
		end
	end)

	test("a border that closes in keeps its segments together", function()
		for _, rules in Config.Modes do
			local closing = rules.Round and rules.Round.Closing
			if closing then
				for _, radius in { rules.Radius, (rules.Radius + closing.Radius) / 2, closing.Radius } do
					-- With fewer segments as it gets smaller, each one with the same length.
					local length = 2 * (rules.Radius + BORDER.Width) * math.tan(math.pi / BORDER.Segments)
					local x, z = ArenaBlueprint.segment(1, 1, radius)
					local nextX, nextZ = ArenaBlueprint.segment(2, 2, radius)
					local gap = math.sqrt((nextX - x) ^ 2 + (nextZ - z) ^ 2)
					check.that(gap <= length, `segments {gap} studs apart, {length} long`)
					local _, _, level = ArenaBlueprint.segment(1, 1, radius)
					local _, _, other = ArenaBlueprint.segment(2, 2, radius)
					check.that(level ~= other, "neighbours share their height")
				end
			end
		end
	end)
end
