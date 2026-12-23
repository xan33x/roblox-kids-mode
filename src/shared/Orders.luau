--!strict
-- Заказы торговца: какой придумать, подходит ли рыба и какую из подходящих отдать.
-- Сервер (Systems/Orders) по этим правилам проверяет, клиент (Controllers/OrdersUi) показывает.

local HttpService = game:GetService("HttpService")

local Config = require(script.Parent.Config)
local FishModel = require(script.Parent.FishModel)
local Types = require(script.Parent.Types)

local Orders = {}

local O = Config.Orders

local function sizeRank(id: string?): number
	for i, size in Config.Sizes do
		if size.id == id then
			return i
		end
	end
	return 1
end

function Orders.matches(order: Types.Order, fish: Types.CaughtFish): boolean
	return fish.id == order.fish
		and (order.size == nil or sizeRank(fish.size) >= sizeRank(order.size))
		and (not order.mutant or fish.mutation ~= nil)
end

-- Самая дешёвая из подходящих; при равном доходе — из запаса, а не из аквариума.
-- Рыба в руках (held) — вне очереди. Второе значение — она сейчас в аквариуме.
function Orders.pick(
	order: Types.Order,
	bag: { Types.CaughtFish },
	tank: { Types.CaughtFish },
	held: Types.CaughtFish?
): (Types.CaughtFish?, boolean)
	if held and Orders.matches(order, held) then
		return held, false
	end
	local best: Types.CaughtFish? = nil
	local inside = false
	for i, list in { bag, tank } do
		for _, fish in list do
			if Orders.matches(order, fish) and (not best or fish.income < best.income) then
				best, inside = fish, i == 2
			end
		end
	end
	return best, inside
end

local function weighted(rng: Random, weights: { number }): number
	local total = 0
	for _, w in weights do
		total += w
	end
	local x = rng:NextNumber() * total
	for i, w in weights do
		x -= w
		if x <= 0 then
			return i
		end
	end
	return #weights
end

-- Новый заказ: рыба из открытых биомов, чаще из самого глубокого. taken — виды, которые уже
-- заказаны; cash — множитель денег удочки игрока, чтобы награда не отставала от уловов.
function Orders.make(
	rng: Random,
	bestZone: number,
	cash: number,
	taken: { [string]: boolean }
): Types.Order?
	for _ = 1, 24 do
		local zone = bestZone
		if bestZone > 1 and rng:NextNumber() < O.OldZoneChance then
			zone = rng:NextInteger(1, bestZone - 1)
		end
		local rank = weighted(rng, O.Weights)
		local found: { Types.Fish } = {}
		for _, fish in Config.Fish do
			if
				fish.zone == Config.Zones[zone].id
				and fish.rarity == Config.Rarities[rank].id
				and not taken[fish.id]
				and FishModel.has(fish.id)
			then
				table.insert(found, fish)
			end
		end
		if #found == 0 then
			continue
		end
		local order: Types.Order = {
			id = HttpService:GenerateGUID(false),
			fish = found[rng:NextInteger(1, #found)].id,
		}
		local worth = O.Worth[rank]
		if rank <= 2 and rng:NextNumber() < O.MutantChance then
			order.mutant = true
			worth *= O.MutantWorth
		elseif rank <= 3 and rng:NextNumber() < O.BigChance then
			order.size = "big"
			worth *= O.BigWorth
		end
		if rng:NextNumber() < O.DieChance then
			order.die = if rank >= 3 or order.mutant then "rainbow" else "gold"
		else
			order.cash = math.floor(Config.Zones[zone].income * O.CatchWorth * worth * cash)
		end
		return order
	end
	return nil
end

-- Рыба лучше, чем просят: крупнее, с непрошеной мутацией или с очень дорогой.
function Orders.tooGood(order: Types.Order, fish: Types.CaughtFish): boolean
	local mutation = 1
	for _, one in Config.Mutations do
		if one.id == fish.mutation then
			mutation = one.income
		end
	end
	return sizeRank(fish.size) > math.max(2, sizeRank(order.size))
		or (fish.mutation ~= nil and (not order.mutant or mutation >= 8))
end

-- Заказы из сохранения: испорченные и с неизвестной рыбой выбрасываются.
function Orders.read(raw: any): { Types.OrderSlot }
	local slots: { Types.OrderSlot } = {}
	if typeof(raw) ~= "table" then
		return slots
	end
	for _, slot in raw do
		if typeof(slot) ~= "table" or #slots >= O.Slots then
			continue
		end
		local order = slot.order
		if
			typeof(order) == "table"
			and typeof(order.id) == "string"
			and typeof(order.fish) == "string"
			and Config.FishById[order.fish]
		then
			local cash = if typeof(order.cash) == "number" and order.cash == order.cash
				then math.max(1, order.cash)
				else nil
			local die = if typeof(order.die) == "string" and Config.Dice.Kinds[order.die]
				then order.die
				else nil
			if cash or die then
				table.insert(slots, {
					order = {
						id = order.id,
						fish = order.fish,
						size = if order.size == "big" then "big" else nil,
						mutant = if order.mutant == true then true else nil,
						cash = cash,
						die = if cash then nil else die,
					},
				})
				continue
			end
		end
		table.insert(slots, {
			readyAt = if typeof(slot.readyAt) == "number"
				then math.min(slot.readyAt, os.time() + O.Refill)
				else 0,
		})
	end
	return slots
end

return Orders
