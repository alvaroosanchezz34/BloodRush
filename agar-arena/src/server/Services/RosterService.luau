--!strict
--[[
	RosterService
	Everybody who can be in the arena: one contender for each player in the server and one
	for each wild cell. It gives them the number that identifies their cells, and tells
	the rest of the server when somebody arrives, changes or leaves.
]]

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage.Shared
local Config = require(Shared.Config)
local CellId = require(Shared.Simulation.CellId)
local Signal = require(Shared.Util.Signal)

export type Contender = {
	Owner: number, -- see CellId
	UserId: number, -- 0 for the wild cells
	Name: string,
	ColorIndex: number, -- in Theme.Cells
	Skin: number, -- in Config.Skins
}

local contenders: { [number]: Contender } = {}
local lastOwner = 0

local RosterService = {
	Priority = 5,
	Contenders = contenders, -- by owner
	Changed = Signal.new(), -- (contender) it is new or looks different
	Removed = Signal.new(), -- (contender)
}

-- The colour of the palette used by the fewest contenders.
local function freeColor(): number
	local uses = table.create(#Config.Theme.Cells, 0)
	for _, contender in contenders do
		uses[contender.ColorIndex] += 1
	end
	local best = 1
	for index, count in uses do
		if count < uses[best] then
			best = index
		end
	end
	return best
end

function RosterService.Add(self: any, name: string, userId: number, skin: number): Contender
	repeat
		lastOwner = lastOwner % CellId.MAX_OWNER + 1
	until contenders[lastOwner] == nil
	local contender: Contender = {
		Owner = lastOwner,
		UserId = userId,
		Name = name,
		ColorIndex = freeColor(),
		Skin = skin,
	}
	contenders[lastOwner] = contender
	self.Changed:Fire(contender)
	return contender
end

function RosterService.SetLook(self: any, contender: Contender, colorIndex: number, skin: number)
	if contender.ColorIndex ~= colorIndex or contender.Skin ~= skin then
		contender.ColorIndex, contender.Skin = colorIndex, skin
		self.Changed:Fire(contender)
	end
end

function RosterService.Remove(self: any, contender: Contender)
	if contenders[contender.Owner] == contender then
		contenders[contender.Owner] = nil
		self.Removed:Fire(contender)
	end
end

return RosterService
