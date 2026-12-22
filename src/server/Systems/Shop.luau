--!strict
-- Магазин и продажа: следующая удочка и продажа рыбы из аквариума. Цены и проверки только
-- на сервере. Прокачки деталей нет (решено 22.12.2026): все статы даёт новая удочка.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local RodModel = require(ReplicatedStorage.Shared.RodModel)
local Format = require(ReplicatedStorage.Shared.Format)
local Remotes = require(script.Parent.Parent.Game.Remotes)
local PlayerData = require(script.Parent.PlayerData)

local Shop = {}

local EQUIP_COOLDOWN = 0.3 -- чаще удочку руками не меняют, а каждая смена видна всем
local equippedAt: { [Player]: number } = {}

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
	profile.equipped = profile.rod
	PlayerData.changed(player)
	PlayerData.toast(player, "NEW ROD: " .. nextRod.name .. "!", "big")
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

-- Взять купленную удочку со стойки у аквариума.
local function equip(player: Player, tier: any)
	local profile = PlayerData.get(player)
	if not profile or typeof(tier) ~= "number" then
		return
	end
	tier = math.floor(tier)
	-- Условие через not: NaN от читера не проходит ни одно сравнение и отсеивается здесь.
	if not (tier >= 1 and tier <= profile.rod) or tier == profile.equipped then
		return
	end
	local now = os.clock()
	if now - (equippedAt[player] or 0) < EQUIP_COOLDOWN then
		return
	end
	equippedAt[player] = now
	profile.equipped = tier
	PlayerData.changed(player)
	PlayerData.toast(player, Config.Rods[tier].name .. " equipped!", "good")
end

-- Удочка в правой руке персонажа; на кончике — Attachment «RodTip» для лески (Controllers/Cast).
local function giveRod(player: Player)
	local character = player.Character
	local hand = if character
		then character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
		else nil
	if not (character and hand and hand:IsA("BasePart")) then
		return
	end
	local old = character:FindFirstChild("HeldRod")
	if old then
		old:Destroy()
	end
	local tier = player:GetAttribute("RodEquipped")
	tier = if typeof(tier) == "number" then tier else 1
	local rod = RodModel.build(tier)
	rod.Name = "HeldRod"
	-- Рукоять в кулаке, удилище вперёд и чуть вверх.
	rod:PivotTo(
		hand.CFrame * CFrame.new(0, -hand.Size.Y / 2, 0) * CFrame.Angles(math.rad(25), 0, 0)
	)
	for _, part in rod:GetChildren() do
		if part:IsA("BasePart") then
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = hand
			weld.Part1 = part
			weld.Parent = part
		end
	end
	rod.Parent = character
end

function Shop.start()
	Remotes.EquipRod.OnServerEvent:Connect(equip)
	local function watch(player: Player)
		player.CharacterAdded:Connect(function(character: Model)
			character:WaitForChild("RightHand", 5)
			giveRod(player)
		end)
		player:GetAttributeChangedSignal("RodEquipped"):Connect(function()
			giveRod(player)
		end)
		if player.Character then
			giveRod(player)
		end
	end
	Players.PlayerAdded:Connect(watch)
	Players.PlayerRemoving:Connect(function(player: Player)
		equippedAt[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Remotes.Buy.OnServerEvent:Connect(function(player: Player, kind: any)
		if kind == "rod" then
			buyRod(player)
		end
	end)
	Remotes.Sell.OnServerEvent:Connect(sell)
end

return Shop
