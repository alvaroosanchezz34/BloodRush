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
local WorldController = require(script.Parent.WorldController)

local function nothing(): RankingCodec.Ranking
	return {
		Place = 0,
		Total = 0,
		King = 0,
		KingX = 0,
		KingZ = 0,
		Teams = {},
		Allies = {},
		Companions = {},
		Top = {},
	}
end

local RankingController = {
	Priority = 23,
	Ranking = nothing(),
	Changed = Signal.new(),
	KingChanged = Signal.new(), -- (owner, before) 0 when nobody wears the crown
	_isFirst = true, -- the next one will be the first of this arena
}

function RankingController.Init(_self: any)
	WorldController.Entered:Connect(function()
		RankingController.Ranking = nothing()
		RankingController._isFirst = true
		RankingController.Changed:Fire()
	end)
	onWorldEvent("Ranking", function(packet: buffer)
		local before, isFirst = RankingController.Ranking.King, RankingController._isFirst
		RankingController.Ranking = RankingCodec.decode(packet)
		RankingController._isFirst = false
		RankingController.Changed:Fire()
		local king = RankingController.Ranking.King
		if king ~= before and not isFirst then
			RankingController.KingChanged:Fire(king, before)
		end
	end)
end

return RankingController
