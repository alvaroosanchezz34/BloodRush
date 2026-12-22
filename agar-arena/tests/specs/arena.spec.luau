local Engine = require("../harness/Engine")
local check = require("../harness/check")

return function(test)
	local sandbox = Engine.new():Sandbox()
	local Config = sandbox:Require("Shared/Config")
	local ArenaBlueprint = sandbox:Require("Client/View/ArenaBlueprint")

	local pieces = ArenaBlueprint.build()
	local RADIUS = Config.Arena.Radius

	local function named(name: string): { any }
		local found = {}
		for _, piece in pieces do
			if piece.Name == name then
				table.insert(found, piece)
			end
		end
		return found
	end

	test("the arena needs few parts and each one is valid", function()
		local parts = 0
		for _, piece in pieces do
			parts += if piece.Round then 3 else 1
			check.between(piece.SizeX, 0.05, 2048, `{piece.Name} size`)
			check.between(piece.SizeZ, 0.05, 2048, `{piece.Name} size`)
		end
		check.that(parts < 450, `{parts} parts`)
	end)

	test("grid lines end under the ring", function()
		local lines = named("Line")
		for _, piece in named("MajorLine") do
			table.insert(lines, piece)
		end
		check.that(#lines > 20, "there is no grid")
		for _, piece in lines do
			local offset, half = math.max(math.abs(piece.X), math.abs(piece.Z)), math.max(piece.SizeX, piece.SizeZ) / 2
			local reach = math.sqrt(offset ^ 2 + half ^ 2)
			check.between(reach, RADIUS + 0.1, RADIUS + Config.Arena.Border.Width - 0.1)
			check.that(piece.Level < named("Border")[1].Level, "the lines are drawn over the ring")
		end
	end)

	test("the ring starts where cells stop and has no gaps", function()
		local border = named("Border")
		check.equal(#border, Config.Arena.Border.Segments)
		local step = 2 * math.pi / #border
		for index, piece in border do
			local distance = math.sqrt(piece.X ^ 2 + piece.Z ^ 2)
			check.near(distance - piece.SizeX / 2, RADIUS, 1e-6, "inner face")
			-- Neighbours meet at the outer corners.
			local half = math.atan2(piece.SizeZ / 2, distance + piece.SizeX / 2)
			check.near(half, step / 2, 1e-9, "half of the angle covered")
			local neighbour = border[index % #border + 1]
			check.that(neighbour.Level ~= piece.Level, "overlapping neighbours share their height")
			-- The narrow side points to the centre.
			check.near(math.cos(piece.Angle) * piece.X - math.sin(piece.Angle) * piece.Z, distance, 1e-6, "rotation")
		end
	end)

	test("pieces of different colours that overlap never share their height", function()
		local levels: { [number]: string } = {}
		for _, piece in pieces do
			local kind = if piece.Name == "Glow" or piece.Name == "Band"
				then `{piece.Name} {piece.Level}`
				else piece.Name
			local known = levels[piece.Level]
			local apart = piece.Name == "Border" or known == "Border" -- the ring is outside the bands
			check.that(known == nil or known == kind or apart, `{kind} and {known} share the level {piece.Level}`)
			levels[piece.Level] = kind
			check.that(piece.Level < 0, `{kind} is over the playing surface`)
		end
	end)

	test("the backdrop fills any view", function()
		local tiles = named("Void")
		local reach = math.huge
		for _, tile in tiles do
			reach = math.min(reach, math.abs(tile.X) + tile.SizeX / 2, math.abs(tile.Z) + tile.SizeZ / 2)
		end
		check.equal(#tiles, 4)
		local widest = Config.Camera.MaxViewHeight * Config.Camera.ReferenceAspect / 2
		check.that(reach > RADIUS + widest, `the backdrop only reaches {reach} studs`)
	end)
end
