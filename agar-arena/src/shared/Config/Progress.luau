--!strict
--[[
	Config.Progress
	How the progress of the players is saved (Roblox data stores).

	To start over with everybody, change the names of the stores. In Roblox Studio nothing
	is saved unless "Enable Studio Access to API Services" is on; the game works the same.
	And what is saved there is kept apart from the published game (see Stores).
]]

return {
	StoreName = "Progress1",
	RecordsName = "BestMass1",

	AutosaveSeconds = 150,
	SoonSeconds = 8, -- after buying or claiming something
	Attempts = 5, -- of each request before giving up
	RetrySeconds = 2, -- before the second attempt; it doubles every time

	Records = {
		Places = 10,
		RefreshSeconds = 90,
		MinMass = 100, -- smaller marks are not sent
	},
}
