--!strict
--[[
	Config.Paints
	The colours of the players. The first ones are for everybody: the server gives one of
	them to whoever has not chosen, so that no arena is full of the same colour. The others
	are earned, and some paint the membrane too or change with time.

	Add new ones at the end of their group: the first ones are saved by position in the
	oldest profiles.
]]

local Unlock = require(script.Parent.Unlock)

export type Paint = {
	Id: string, -- saved with the progress of the player: never change it
	Rarity: number, -- in Config.Rarities
	Unlock: Unlock.Unlock,
	Color: Color3,
	Rim: Color3?, -- of the membrane; without it, a darker tone of the same colour
	Core: Color3?, -- of the nucleus; without it, a lighter tone
	Cycle: { Color3 }?, -- colours through which the body goes, instead of Color
	CycleSeconds: number, -- that it takes to go through all of them
}

type Extras = { Rim: Color3?, Core: Color3?, Cycle: { Color3 }?, CycleSeconds: number? }

local rgb = Color3.fromRGB
local level, pass, pack, cup, CHEST = Unlock.level, Unlock.pass, Unlock.pack, Unlock.cup, Unlock.CHEST

local function paint(id: string, rarity: number, unlock: Unlock.Unlock, color: Color3, extras: Extras?): Paint
	local more: Extras = extras or {}
	return {
		Id = id,
		Rarity = rarity,
		Unlock = unlock,
		Color = color,
		Rim = more.Rim,
		Core = more.Core,
		Cycle = more.Cycle,
		CycleSeconds = more.CycleSeconds or 0,
	}
end

local LIST: { Paint } = {
	-- For everybody --------------------------------------------------------------
	paint("Coral", 1, level(1), rgb(255, 86, 104)),
	paint("Cyan", 1, level(1), rgb(43, 200, 245)),
	paint("Amber", 1, level(1), rgb(255, 196, 57)),
	paint("Violet", 1, level(1), rgb(157, 98, 255)),
	paint("Emerald", 1, level(1), rgb(61, 220, 132)),
	paint("Mandarin", 1, level(1), rgb(255, 133, 56)),
	paint("Azure", 1, level(1), rgb(74, 138, 255)),
	paint("Magenta", 1, level(1), rgb(242, 88, 206)),
	paint("Lime", 1, level(1), rgb(182, 227, 59)),
	paint("Teal", 1, level(1), rgb(31, 214, 184)),
	paint("Blush", 1, level(1), rgb(255, 122, 168)),
	paint("Indigo", 1, level(1), rgb(122, 107, 255)),

	-- Chests, and the offers of the shop -----------------------------------------
	paint("Peach", 1, CHEST, rgb(255, 190, 158)),
	paint("Sky", 1, CHEST, rgb(158, 214, 255)),
	paint("Lavender", 1, CHEST, rgb(206, 180, 255)),
	paint("Graphite", 2, CHEST, rgb(92, 98, 124), { Rim = rgb(168, 178, 210) }),
	paint("Snow", 2, CHEST, rgb(242, 246, 255), { Rim = rgb(160, 176, 216), Core = rgb(196, 210, 242) }),
	paint("Crimson", 2, CHEST, rgb(204, 28, 56), { Rim = rgb(110, 10, 34) }),
	paint("Reef", 3, CHEST, rgb(36, 128, 230), { Rim = rgb(92, 246, 226), Core = rgb(150, 250, 236) }),
	paint("Sunset", 3, CHEST, rgb(255, 140, 58), { Rim = rgb(226, 48, 132), Core = rgb(255, 214, 120) }),
	paint("Toxic", 3, CHEST, rgb(154, 240, 46), { Rim = rgb(112, 48, 196), Core = rgb(226, 255, 150) }),
	paint("Midnight", 4, CHEST, rgb(24, 28, 74), { Rim = rgb(108, 132, 255), Core = rgb(128, 226, 255) }),
	paint("Silver", 4, CHEST, rgb(200, 210, 230), { Rim = rgb(246, 250, 255), Core = rgb(255, 255, 255) }),
	paint("Prism", 5, CHEST, rgb(255, 96, 96), {
		Rim = rgb(255, 255, 255),
		Core = rgb(255, 255, 255),
		Cycle = {
			rgb(255, 92, 110),
			rgb(255, 178, 62),
			rgb(206, 232, 70),
			rgb(66, 224, 148),
			rgb(54, 196, 250),
			rgb(128, 112, 255),
			rgb(240, 96, 214),
		},
		CycleSeconds = 7,
	}),

	-- Pass -----------------------------------------------------------------------
	paint("Lagoon", 2, pass(1), rgb(70, 214, 206), { Rim = rgb(18, 94, 148) }),
	paint("Trench", 3, pass(1), rgb(20, 62, 122), { Rim = rgb(44, 226, 216), Core = rgb(126, 255, 226) }),
	paint("Pearl", 4, pass(1), rgb(250, 236, 244), {
		Rim = rgb(255, 178, 214),
		Core = rgb(255, 255, 255),
		Cycle = { rgb(252, 234, 244), rgb(232, 244, 255), rgb(240, 236, 255) },
		CycleSeconds = 5,
	}),
	paint("Nebula", 2, pass(2), rgb(142, 84, 226), { Rim = rgb(52, 30, 122) }),
	paint("Stellar", 3, pass(2), rgb(44, 54, 150), { Rim = rgb(255, 214, 110), Core = rgb(255, 240, 184) }),
	paint("Void", 4, pass(2), rgb(12, 10, 28), { Rim = rgb(158, 74, 255), Core = rgb(206, 140, 255) }),
	paint("Bubblegum", 2, pass(3), rgb(255, 146, 196), { Rim = rgb(214, 70, 142) }),
	paint("Caramel", 3, pass(3), rgb(216, 140, 66), { Rim = rgb(255, 236, 198), Core = rgb(255, 222, 156) }),
	paint("Cotton", 4, pass(3), rgb(255, 182, 220), {
		Rim = rgb(255, 255, 255),
		Core = rgb(255, 255, 255),
		Cycle = { rgb(255, 178, 218), rgb(176, 214, 255) },
		CycleSeconds = 6,
	}),

	-- Packs ----------------------------------------------------------------------
	paint("Electric", 4, pack(1), rgb(20, 18, 48), {
		Rim = rgb(60, 255, 226),
		Core = rgb(255, 56, 196),
		Cycle = { rgb(24, 20, 58), rgb(58, 16, 78), rgb(14, 44, 74) },
		CycleSeconds = 4,
	}),
	paint("Gold", 4, pack(2), rgb(255, 204, 72), { Rim = rgb(255, 240, 176), Core = rgb(255, 250, 220) }),
	paint("Shadow", 4, pack(3), rgb(40, 42, 62), { Rim = rgb(214, 44, 66), Core = rgb(255, 110, 120) }),

	-- The weekly cup -------------------------------------------------------------
	paint("Medalist", 3, cup(50), rgb(255, 205, 76), {
		Rim = rgb(255, 250, 232),
		Core = rgb(255, 255, 255),
		Cycle = { rgb(255, 205, 76), rgb(206, 218, 242), rgb(232, 156, 96) },
		CycleSeconds = 6,
	}),
}

return LIST
