--!strict
--[[
	Config.Unlock
	Where each cosmetic comes from.

	"Level" and the statistics of the player (Absorbed, BestMass, KingSeconds, Wins,
	TeamWins) are reached by playing: Value is how much is needed. The others say who gives
	it: "Chest" (also sold on its own and in the offers), "Gacha" (Value is the collection),
	"Pass" (Value is the season), "Pack" (Value is its position in Config.Shop.Packs) or
	"Cup" (Value is the last place of the weekly cup that wins it).
]]

export type Unlock = {
	Kind: string,
	Value: number,
}

local function of(kind: string): (value: number) -> Unlock
	return function(value: number): Unlock
		return { Kind = kind, Value = value }
	end
end

return {
	level = of("Level"),
	absorbed = of("Absorbed"),
	bestMass = of("BestMass"),
	kingSeconds = of("KingSeconds"),
	wins = of("Wins"),
	teamWins = of("TeamWins"),
	gacha = of("Gacha"),
	pass = of("Pass"),
	pack = of("Pack"),
	cup = of("Cup"),
	CHEST = of("Chest")(0),
}
