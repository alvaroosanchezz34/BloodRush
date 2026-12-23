--!strict
--[[
	Icons
	The drawings of the interface that are not things of the arena, made with the same discs
	and boxes as everything else (see Config.Figure). The unit is the width of the picture
	and (0, 0) its centre. Pictures draws them.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Figure = require(ReplicatedStorage.Shared.Config.Figure)

local THEME = Config.Theme
local WHITE = Color3.new(1, 1, 1)
local INK = THEME.Ui.Panel
local LIGHT = Color3.fromRGB(214, 226, 248)
local GOLD = THEME.Ui.Gold

local disc, box = Figure.disc, Figure.box
local around, join, mirror = Figure.around, Figure.join, Figure.mirror

local LIST: { [string]: { Figure.Shape } } = {
	Sparks = {
		box(0, 0, 0.17, 0.96, 0, THEME.Sparks),
		box(0, 0, 0.17, 0.96, 90, THEME.Sparks),
		box(0, 0, 0.42, 0.42, 45, THEME.Sparks),
		box(0, 0, 0.2, 0.2, 45, WHITE, 2),
	},
	Ticket = {
		box(0, 0, 0.94, 0.56, -14, THEME.Tickets),
		box(0, 0, 0.62, 0.38, -14, 0.55, 2),
		box(0, 0, 0.21, 0.21, -14, THEME.Tickets, 3),
		box(0, 0, 0.21, 0.21, 31, THEME.Tickets, 3),
	},
	Gift = join(mirror(disc(0.14, -0.33, 0.13, THEME.Tickets)), mirror(disc(0.14, -0.33, 0.06, 0.7, 2)), {
		box(0, 0.16, 0.74, 0.52, 0, THEME.Ui.AccentStart, 2),
		box(0, -0.14, 0.86, 0.18, 0, 0.35, 3),
		box(0, 0.05, 0.15, 0.74, 0, THEME.Tickets, 4),
	}),
	-- A stall with an awning.
	Shop = join({ box(0, 0.2, 0.7, 0.46, 0, LIGHT), box(-0.13, 0.27, 0.22, 0.32, 0, INK, 2) }, {
		box(0.17, 0.2, 0.2, 0.18, 0, THEME.Ui.AccentStart, 2),
		box(-0.32, -0.2, 0.17, 0.32, 0, THEME.Ui.Danger, 3),
		box(-0.16, -0.2, 0.17, 0.32, 0, WHITE, 3),
		box(0, -0.2, 0.17, 0.32, 0, THEME.Ui.Danger, 3),
		box(0.16, -0.2, 0.17, 0.32, 0, WHITE, 3),
		box(0.32, -0.2, 0.17, 0.32, 0, THEME.Ui.Danger, 3),
		disc(-0.32, -0.04, 0.085, THEME.Ui.Danger, 3),
		disc(-0.16, -0.04, 0.085, WHITE, 3),
		disc(0, -0.04, 0.085, THEME.Ui.Danger, 3),
		disc(0.16, -0.04, 0.085, WHITE, 3),
		disc(0.32, -0.04, 0.085, THEME.Ui.Danger, 3),
	}),
	-- The machine of the capsules.
	Gacha = {
		disc(0, -0.17, 0.33, LIGHT),
		disc(0, -0.17, 0.29, Color3.fromRGB(52, 74, 140), 2),
		disc(-0.13, -0.04, 0.09, THEME.Ui.Gold, 3),
		disc(0.06, -0.02, 0.09, THEME.Ui.Danger, 3),
		disc(0.18, -0.13, 0.08, THEME.Ui.Positive, 3),
		disc(-0.04, -0.2, 0.09, THEME.Tickets, 4),
		disc(-0.12, -0.33, 0.045, WHITE, 4),
		box(0, 0.3, 0.6, 0.34, 0, THEME.Tickets, 4),
		box(0, 0.14, 0.66, 0.08, 0, LIGHT, 5),
		disc(0, 0.32, 0.11, WHITE, 5),
		box(0, 0.32, 0.18, 0.05, 30, THEME.Tickets, 6),
	},
	-- A medal with its ribbon.
	Pass = join(
		mirror(box(0.13, -0.26, 0.2, 0.5, 16, THEME.Ui.AccentEnd)),
		{ disc(0, 0.16, 0.32, GOLD, 2), disc(0, 0.16, 0.25, Color3.fromRGB(255, 232, 150), 3) },
		{ box(0, 0.16, 0.22, 0.22, 0, GOLD, 4), box(0, 0.16, 0.22, 0.22, 45, GOLD, 4) }
	),
	Missions = {
		box(0, 0.03, 0.7, 0.84, 0, LIGHT),
		box(0, -0.38, 0.3, 0.13, 0, THEME.Ui.AccentEnd, 2),
		box(-0.21, -0.17, 0.12, 0.12, 0, THEME.Ui.Positive, 2),
		box(0.08, -0.17, 0.34, 0.07, 0, THEME.Ui.Outline, 2),
		box(-0.21, 0.05, 0.12, 0.12, 0, THEME.Ui.Positive, 2),
		box(0.08, 0.05, 0.34, 0.07, 0, THEME.Ui.Outline, 2),
		box(-0.21, 0.27, 0.12, 0.12, 0, THEME.Ui.Outline, 2),
		box(0.08, 0.27, 0.34, 0.07, 0, THEME.Ui.Outline, 2),
	},
	-- A podium.
	Records = {
		box(-0.29, 0.22, 0.26, 0.36, 0, LIGHT),
		box(0, 0.12, 0.26, 0.56, 0, GOLD),
		box(0.29, 0.28, 0.26, 0.24, 0, Color3.fromRGB(240, 176, 120)),
		box(0, -0.3, 0.17, 0.17, 0, GOLD),
		box(0, -0.3, 0.17, 0.17, 45, GOLD),
	},
	-- A cup with its handles.
	Cup = join(mirror(disc(0.29, -0.2, 0.15, GOLD)), mirror(disc(0.29, -0.2, 0.08, INK, 2)), {
		box(0, -0.25, 0.54, 0.36, 0, GOLD, 3),
		disc(0, -0.09, 0.27, GOLD, 3),
		box(0, 0.24, 0.13, 0.26, 0, GOLD, 3),
		box(0, 0.4, 0.46, 0.14, 0, LIGHT, 4),
		box(0, -0.17, 0.18, 0.18, 0, WHITE, 4),
		box(0, -0.17, 0.18, 0.18, 45, WHITE, 4),
	}),
	-- Two cells that go together.
	Friends = {
		disc(-0.16, 0.07, 0.34, THEME.Ui.AccentStart:Lerp(INK, 0.4)),
		disc(-0.16, 0.07, 0.29, THEME.Ui.AccentStart, 2),
		disc(-0.16, 0.07, 0.11, THEME.Ui.AccentStart:Lerp(WHITE, 0.55), 3),
		disc(0.25, -0.18, 0.24, THEME.Ui.AccentEnd:Lerp(INK, 0.4), 4),
		disc(0.25, -0.18, 0.2, THEME.Ui.AccentEnd, 5),
		disc(0.25, -0.18, 0.08, THEME.Ui.AccentEnd:Lerp(WHITE, 0.55), 6),
		box(0.29, 0.29, 0.32, 0.1, 0, WHITE, 6),
		box(0.29, 0.29, 0.1, 0.32, 0, WHITE, 6),
	},
	Settings = join(around(8, 0.33, box(0, 0, 0.15, 0.2, 0, LIGHT)), {
		disc(0, 0, 0.31, LIGHT),
		disc(0, 0, 0.13, INK, 2),
	}),
	Lock = {
		disc(0, -0.14, 0.25, LIGHT),
		disc(0, -0.14, 0.15, INK, 2),
		box(0, 0.17, 0.62, 0.46, 0, LIGHT, 3),
		disc(0, 0.13, 0.075, INK, 4),
		box(0, 0.23, 0.07, 0.16, 0, INK, 4),
	},
	Check = { box(-0.2, 0.12, 0.15, 0.42, -45, 0), box(0.12, 0, 0.15, 0.72, 40, 0) },
}

for name, shapes in LIST do
	LIST[name] = Figure.stack(shapes)
end

local Icons = {
	List = LIST,
}

-- The two halves of a chest: what opens and what does not.
function Icons.chest(wood: Color3, metal: Color3): ({ Figure.Shape }, { Figure.Shape })
	local dark = wood:Lerp(INK, 0.3)
	local lid = join({ box(0, -0.17, 0.66, 0.3, 0, wood), box(0, -0.12, 0.86, 0.2, 0, wood) }, {
		disc(-0.33, -0.22, 0.1, wood),
		disc(0.33, -0.22, 0.1, wood),
	}, mirror(box(0.27, -0.17, 0.1, 0.31, 0, metal, 2)), { box(0, -0.04, 0.9, 0.07, 0, metal, 3) })
	local base = join({ box(0, 0.19, 0.86, 0.42, 0, dark) }, mirror(box(0.27, 0.19, 0.1, 0.42, 0, metal, 2)), {
		box(0, 0.385, 0.9, 0.05, 0, metal, 3),
		box(0, 0.06, 0.2, 0.22, 0, metal, 4),
		disc(0, 0.04, 0.045, INK, 5),
		box(0, 0.09, 0.035, 0.09, 0, INK, 5),
	})
	return Figure.stack(lid), Figure.stack(base)
end

return Icons
