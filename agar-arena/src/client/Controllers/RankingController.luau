--!strict
--[[
	RankingController
	The ranking and the crown, as the server sends them once per second.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local RankingCodec = require(Shared.Net.RankingCodec)
local Signal = require(Shared.Util.Signal)

local onWorldEvent = require(script.Parent.Parent.Netcode.onWorldEvent)

local RankingController = {
	Priority = 23,
	Ranking = { Place = 0, Total = 0, King = 0, KingX = 0, KingZ = 0, Top = {} } :: RankingCodec.Ranking,
	Changed = Signal.new(),
	KingChanged = Signal.new(), -- (owner, before) 0 when nobody wears the crown
}

function RankingController.Init(_self: any)
	onWorldEvent("Ranking", function(packet: buffer)
		local before = RankingController.Ranking.King
		RankingController.Ranking = RankingCodec.decode(packet)
		RankingController.Changed:Fire()
		local king = RankingController.Ranking.King
		if king ~= before then
			RankingController.KingChanged:Fire(king, before)
		end
	end)
end

return RankingController
