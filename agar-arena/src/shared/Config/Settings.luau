--!strict
--[[
	Config.Settings
	What a player can adjust, in the order in which it is shown. Every value is a whole
	number, so the server can check and save all of them in the same way.
]]

return {
	{ Name = "Music", Default = 50, Min = 0, Max = 100, Step = 10 }, -- percent
	{ Name = "Effects", Default = 80, Min = 0, Max = 100, Step = 10 }, -- percent
	{ Name = "Names", Default = 1, Min = 0, Max = 1, Step = 1 }, -- over the other cells
	{ Name = "Masses", Default = 1, Min = 0, Max = 1, Step = 1 }, -- the number under the name
	{ Name = "Quality", Default = 0, Min = 0, Max = 3, Step = 1 }, -- 0: automatic; see Config.Quality
	-- Who can invite this player to a group. 0: nobody, 1: their friends, 2: anybody.
	{ Name = "Invites", Default = 2, Min = 0, Max = 2, Step = 1 },
}
