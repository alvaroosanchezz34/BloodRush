--!strict
--[[
	Items
	The catalogue: every cosmetic of every kind, and who has it. Each kind has its own list
	in the configuration; their Ids are different even between kinds.
]]

local Config = require(script.Parent.Parent.Config)
local Unlock = require(script.Parent.Parent.Config.Unlock)
local Levels = require(script.Parent.Levels)

export type Item = {
	Id: string,
	Kind: string,
	Index: number, -- in the list of its kind
	Rarity: number,
	Unlock: Unlock.Unlock,
}

-- What is needed to know who has an item (see Choices.Profile).
type Owner = { Experience: number, Owned: { [string]: boolean } }

-- Where an item can come from without having to be given. The Value of its Unlock is how
-- much is needed of that statistic.
local FEATS: { [string]: boolean } =
	{ Absorbed = true, BestMass = true, KingSeconds = true, Wins = true, TeamWins = true }

local LISTS: { [string]: { any } } = {
	Skin = Config.Skins :: any,
	Paint = Config.Paints :: any,
	Hat = Config.Hats :: any,
	Trail = Config.Trails :: any,
	Burst = Config.Bursts :: any,
}

local all: { Item } = {}
local byId: { [string]: Item } = {}

local Items = {
	KINDS = table.freeze({ "Skin", "Paint", "Hat", "Trail", "Burst" }),
	FEATS = table.freeze(FEATS),
	All = all,
}

for _, kind in Items.KINDS do
	for index, data in LISTS[kind] do
		local item: Item = {
			Id = data.Id,
			Kind = kind,
			Index = index,
			Rarity = data.Rarity,
			Unlock = data.Unlock,
		}
		table.insert(all, item)
		byId[item.Id] = item
	end
end

function Items.find(id: string): Item?
	return byId[id]
end

-- The item in a position of the list of its kind, or nil.
function Items.at(kind: string, index: number): Item?
	local data = LISTS[kind][index]
	return if data then byId[data.Id] else nil
end

-- Those that come from somewhere: "Chest", "Gacha", "Pass", "Pack"... Always in the same
-- order.
function Items.from(source: string, value: number?): { Item }
	local found: { Item } = {}
	for _, item in all do
		if item.Unlock.Kind == source and (value == nil or item.Unlock.Value == value) then
			table.insert(found, item)
		end
	end
	return found
end

function Items.isOwned(item: Item, owner: Owner): boolean
	local kind = item.Unlock.Kind
	if kind == "Level" then
		return Levels.of(owner.Experience) >= item.Unlock.Value or owner.Owned[item.Id] == true
	elseif FEATS[kind] then
		return (owner :: any)[kind] >= item.Unlock.Value or owner.Owned[item.Id] == true
	end
	return owner.Owned[item.Id] == true
end

return Items
