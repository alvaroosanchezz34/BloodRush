--!strict
--[[
	Config.Party
	Groups of players who want to play together. In which modes they see each other on the
	map is in Config.Modes (ShowsParty), and how much more experience they earn in
	Config.Economy (Bonus).
]]

return {
	MaxMembers = 6, -- as many as a party of Roblox
	InviteSeconds = 30, -- that an invitation waits for an answer
	QuietSeconds = 180, -- without more invitations from somebody who has been told no
}
