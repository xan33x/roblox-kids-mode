--!strict
-- Заказы торговца: у каждого игрока свои три. Отдал подходящую рыбу — получил деньги или кубик
-- удачи на один заброс, а на место заказа через пару минут придёт новый. Правила — Shared/Orders.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Rules = require(ReplicatedStorage.Shared.Orders)
local Types = require(ReplicatedStorage.Shared.Types)
local Remotes = require(script.Parent.Parent.Game.Remotes)
local Carry = require(script.Parent.Carry)
local PlayerData = require(script.Parent.PlayerData)

local Orders = {}

local O = Config.Orders
local rng = Random.new()

-- Пустые места, где время вышло, получают новый заказ. true — что-то изменилось.
local function refill(profile: Types.Profile): boolean
	local taken: { [string]: boolean } = {}
	for _, slot in profile.orders do
		if slot.order then
			taken[slot.order.fish] = true
		end
	end
	local changed = false
	for i = 1, O.Slots do
		local slot = profile.orders[i]
		if slot and (slot.order or (slot.readyAt or 0) > os.time()) then
			continue
		end
		local order = Rules.make(rng, profile.bestZone, Fishing.rod(profile.equipped).cash, taken)
		if order then
			taken[order.fish] = true
			profile.orders[i] = { order = order }
		else
			profile.orders[i] = { readyAt = os.time() + O.Refill }
		end
		changed = true
	end
	return changed
end

local function find(profile: Types.Profile, id: any): (number?, Types.Order?)
	for i, slot in profile.orders do
		if slot.order and slot.order.id == id then
			return i, slot.order
		end
	end
	return nil, nil
end

local function give(player: Player, id: any, uid: any)
	local profile = PlayerData.get(player)
	if not profile or typeof(id) ~= "string" or typeof(uid) ~= "string" then
		return
	end
	local i, order = find(profile, id)
	if not i or not order then
		return
	end
	-- Место под кубик проверяем до того, как забрать рыбу.
	if order.die and #profile.charms >= O.CharmsMost then
		PlayerData.toast(player, "Too many dice: cast a few times first", "info")
		return
	end
	local function pay()
		profile.orders[i] = { readyAt = os.time() + O.Refill }
		local text
		if order.die then
			table.insert(profile.charms, order.die)
			text = "+1 "
				.. string.upper(Config.Dice.Kinds[order.die].name)
				.. " DIE FOR YOUR NEXT CAST!"
		else
			profile.money += order.cash or 0
			text = "ORDER DONE! +$" .. Format.big(order.cash or 0)
		end
		PlayerData.changed(player)
		PlayerData.toast(player, text, "big")
	end
	-- Рыба может быть прямо в руках: нести её сначала в аквариум не нужно.
	local held = profile.carry
	if held and held.uid == uid then
		if Rules.matches(order, held) and not player:GetAttribute("Casting") then
			Carry.clear(player, profile)
			pay()
		end
		return
	end
	for _, list in { profile.bag, profile.fish } do
		for k, fish in list do
			if fish.uid == uid then
				if Rules.matches(order, fish) then
					table.remove(list, k)
					pay()
				end
				return
			end
		end
	end
end

local function skip(player: Player, id: any)
	local profile = PlayerData.get(player)
	local i = if profile then find(profile, id) else nil
	if profile and i then
		profile.orders[i] = { readyAt = os.time() + O.Refill }
		PlayerData.changed(player)
	end
end

function Orders.start()
	Remotes.OrderGive.OnServerEvent:Connect(give)
	Remotes.OrderSkip.OnServerEvent:Connect(skip)
	while true do
		for _, player in Players:GetPlayers() do
			local profile = PlayerData.get(player)
			if profile and refill(profile) then
				PlayerData.changed(player)
			end
		end
		task.wait(1)
	end
end

return Orders
