--!strict
--[[
	Config.Net
	Simulation clock and network behaviour. One tick is 1 / TickRate seconds.
]]

return {
	-- Fixed simulation steps per second, identical on server and clients.
	TickRate = 30,

	-- Most ticks the server processes in one frame after a hitch; the rest are dropped.
	MaxTicksPerFrame = 8,

	-- The server sends a snapshot every N ticks (30 Hz / 2 = 15 snapshots per second).
	SnapshotInterval = 2,

	-- Documented payload limit of UnreliableRemoteEvent, in bytes.
	MaxPacketBytes = 900,

	-- Every client only receives the cells that are on its screen or closer to it than this
	-- many studs. It covers the moments in which the camera is catching up with the cell.
	SightMargin = 70,

	-- Client -> server input.
	InputRedundancy = 4, -- recent inputs repeated in every packet, to survive packet loss
	MaxInputLead = 30, -- ticks ahead of the server an input may be

	-- The client runs slightly ahead of the server so that inputs arrive just in time.
	TargetInputLead = 2, -- ticks
	LeadTolerance = 0.5, -- ticks of error ignored
	LeadGain = 0.02, -- clock speed change per tick of error
	MaxClockAdjust = 0.08, -- clock speed is always within 1 +- this
	ResyncTicks = 6, -- error that restarts the clock instead of nudging it

	-- Prediction of the player's own cells.
	CorrectionTolerance = 0.05, -- studs of disagreement ignored
	CorrectionRate = 10, -- how quickly a visual correction fades (1 / seconds)
	SnapDistance = 40, -- corrections larger than this are not smoothed (studs)

	-- Other cells are drawn slightly in the past, between two snapshots.
	InterpolationDelay = 3.5, -- ticks
	MaxExtrapolation = 4, -- ticks a cell keeps gliding when snapshots stop

	-- Requests per second (Rate) and burst size allowed per player.
	RateLimits = {
		PlayerInput = { Rate = 45, Burst = 45 },
		RequestSpawn = { Rate = 1, Burst = 3 },
		ChooseMode = { Rate = 0.5, Burst = 4 },
		SaveChoice = { Rate = 4, Burst = 12 },
		Trade = { Rate = 2, Burst = 8 },
		Party = { Rate = 1, Burst = 8 },
		DevCommand = { Rate = 10, Burst = 10 },
	},
}
