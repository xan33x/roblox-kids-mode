--!strict
-- Магазин и продажа: следующая удочка, уровни её деталей, продажа рыбы из аквариума.
-- Цены и проверки только на сервере. Новая удочка сбрасывает уровни деталей
-- (решено 21.12.2026), но её база сильнее полностью прокачанной прежней.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Remotes = require(script.Parent.Parent.Game.Remotes)
local PlayerData = require(script.Parent.PlayerData)

local Shop = {}

local function buyRod(player: Player)
	local profile = PlayerData.get(player)
	if not profile or profile.rod >= #Config.Rods then
		return
	end
	local nextRod = Config.Rods[profile.rod + 1]
	if profile.money < nextRod.price then
		PlayerData.toast(player, "Not enough money", "info")
		return
	end
	profile.money -= nextRod.price
	profile.rod += 1
	profile.parts = {}
	PlayerData.changed(player)
	PlayerData.toast(player, "NEW ROD: " .. nextRod.name .. "!", "big")
end

local function buyPart(player: Player, partId: string)
	local profile = PlayerData.get(player)
	if not profile then
		return
	end
	local known = false
	for _, part in Config.Parts.List do
		if part.id == partId then
			known = true
		end
	end
	local level = profile.parts[partId] or 0
	if not known or level >= Config.Parts.MaxLevel then
		return
	end
	local cost = Fishing.partCost(profile.rod, level)
	if profile.money < cost then
		PlayerData.toast(player, "Not enough money", "info")
		return
	end
	profile.money -= cost
	profile.parts[partId] = level + 1
	PlayerData.changed(player)
end

local function sell(player: Player, uid: any)
	local profile = PlayerData.get(player)
	if not profile or typeof(uid) ~= "string" then
		return
	end
	for i, fish in profile.fish do
		if fish.uid == uid then
			table.remove(profile.fish, i)
			local price = fish.income * Config.Economy.SellSeconds
			profile.money += price
			PlayerData.changed(player)
			PlayerData.toast(player, "Sold for $" .. Format.big(price), "good")
			return
		end
	end
end

function Shop.start()
	Remotes.Buy.OnServerEvent:Connect(function(player: Player, kind: any, id: any)
		if kind == "rod" then
			buyRod(player)
		elseif kind == "part" and typeof(id) == "string" then
			buyPart(player, id)
		end
	end)
	Remotes.Sell.OnServerEvent:Connect(sell)
end

return Shop
