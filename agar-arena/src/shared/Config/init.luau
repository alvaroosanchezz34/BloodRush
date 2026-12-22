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
	Arena = require(script.Arena),
	Cell = require(script.Cell),
	Food = require(script.Food),
	Net = require(script.Net),
	Camera = require(script.Camera),
	Input = require(script.Input),
	Theme = require(script.Theme),
	Text = require(script.Text),
})
