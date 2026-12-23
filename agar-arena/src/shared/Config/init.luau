--!strict
--[[
	Config
	Single entry point for every tuning value in the game:

		local Config = require(ReplicatedStorage.Shared.Config)
		print(Config.Arena.Radius)

	Each child module is plain data for one topic. The whole tree is frozen here, so no
	system can change a value at runtime by accident. ConfigValidator checks it at boot.
]]

local Freeze = require(script.Parent.Util.Freeze)

return Freeze.deep({
	Game = require(script.Game),
	Modes = require(script.Modes),
	Arena = require(script.Arena),
	Cell = require(script.Cell),
	Food = require(script.Food),
	Hazards = require(script.Hazards),
	Contest = require(script.Contest),
	Bots = require(script.Bots),
	Party = require(script.Party),
	Net = require(script.Net),
	Camera = require(script.Camera),
	Input = require(script.Input),
	Guide = require(script.Guide),
	Quality = require(script.Quality),

	Rarities = require(script.Rarities),
	Skins = require(script.Skins),
	Paints = require(script.Paints),
	Hats = require(script.Hats),
	Trails = require(script.Trails),
	Bursts = require(script.Bursts),
	Glyphs = require(script.Glyphs),

	Economy = require(script.Economy),
	Shop = require(script.Shop),
	Pass = require(script.Pass),
	Missions = require(script.Missions),
	Cup = require(script.Cup),

	Settings = require(script.Settings),
	Progress = require(script.Progress),
	Sounds = require(script.Sounds),
	Theme = require(script.Theme),
	Text = require(script.Text),
})
