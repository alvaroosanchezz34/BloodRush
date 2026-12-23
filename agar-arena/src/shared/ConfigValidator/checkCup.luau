--!strict
--[[
	checkCup
	The part of ConfigValidator about the weekly cup.
]]

local checkNumber = require(script.Parent.checkNumber)

type Check = checkNumber.Check

-- What can be given apart from the cosmetics, which say on their own that they come from here.
local function checkGoods(config: any, name: string, goods: { any }, check: Check)
	local kinds: { [string]: boolean } = { Sparks = true, Ticket = true }
	for _, chest in config.Shop.Chests do
		kinds[chest.Id] = true
	end
	for _, good in goods do
		check(kinds[good.Kind] == true, `{name} gives something that does not exist: {good.Kind}`)
		checkNumber(check, `what {name} gives`, good.Count, 1, 1e6, true)
	end
end

return function(config: any, check: Check)
	local cup = config.Cup
	local places: { [number]: boolean } = {}
	local before = 0
	for index, prize in cup.Prizes do
		checkNumber(check, `Cup.Prizes[{index}].Place`, prize.Place, before + 1, cup.Places, true)
		checkGoods(config, `Cup.Prizes[{index}]`, prize.Goods, check)
		places[prize.Place], before = true, prize.Place
	end
	check(before == cup.Places, "the last one of Cup.Prizes must be for the last one of Cup.Places")
	before = 0
	for index, goal in cup.Goals do
		checkNumber(check, `Cup.Goals[{index}].Points`, goal.Points, before + 1, 1e6, true)
		checkGoods(config, `Cup.Goals[{index}]`, { goal.Good }, check)
		before = goal.Points
	end
	for _, list in { config.Skins, config.Paints, config.Hats, config.Trails, config.Bursts } do
		for _, item in list do
			check(
				item.Unlock.Kind ~= "Cup" or places[item.Unlock.Value] == true,
				`{item.Id} is for a place of the cup that has no prize: {item.Unlock.Value}`
			)
		end
	end
	-- The marks that are still arriving when a week ends have to be in the list by then.
	check(cup.SettleSeconds >= 2 * cup.SubmitSeconds, "Cup.SettleSeconds does not wait for the last marks")
end
