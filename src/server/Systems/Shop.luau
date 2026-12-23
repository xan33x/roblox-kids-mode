--!strict
-- Магазин удочек и рыбы игрока: купить и взять удочку, продать рыбу, переложить её между
-- аквариумом и запасом. Цены и проверки только на сервере.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local RodModel = require(ReplicatedStorage.Shared.RodModel)
local Format = require(ReplicatedStorage.Shared.Format)
local Types = require(ReplicatedStorage.Shared.Types)
local Remotes = require(script.Parent.Parent.Game.Remotes)
local PlayerData = require(script.Parent.PlayerData)

local Shop = {}

local EQUIP_COOLDOWN = 0.3 -- чаще удочку руками не меняют, а каждая смена видна всем
local equippedAt: { [Player]: number } = {}

-- Удочки можно покупать через одну: дешёвые, что остались позади, становятся своими даром.
local function buyRod(player: Player, tier: any)
	local profile = PlayerData.get(player)
	if not profile or typeof(tier) ~= "number" or tier % 1 ~= 0 then
		return
	end
	local rod = Config.Rods[tier]
	if not rod or tier <= profile.rod then
		return
	end
	if profile.money < rod.price then
		PlayerData.toast(player, "Not enough money", "info")
		return
	end
	profile.money -= rod.price
	profile.rod = tier
	profile.equipped = tier
	PlayerData.changed(player)
	PlayerData.toast(player, "NEW ROD: " .. rod.name .. "!", "big")
end

local function indexOf(list: { Types.CaughtFish }, uid: string): number?
	for i, fish in list do
		if fish.uid == uid then
			return i
		end
	end
	return nil
end

local function sell(player: Player, uid: any)
	local profile = PlayerData.get(player)
	if not profile or typeof(uid) ~= "string" then
		return
	end
	for _, list in { profile.fish, profile.bag } do
		local i = indexOf(list, uid)
		if i then
			local price = list[i].income * Config.Economy.SellSeconds
			table.remove(list, i)
			profile.money += price
			PlayerData.changed(player)
			PlayerData.toast(player, "Sold for $" .. Format.big(price), "good")
			return
		end
	end
end

-- Каждая перестановка пересобирает рыб в аквариуме у всех на сервере: не чаще шести в секунду.
local actedAt: { [Player]: number } = {}
local function tooSoon(player: Player): boolean
	local t = os.clock()
	if t - (actedAt[player] or 0) < 0.15 then
		return true
	end
	actedAt[player] = t
	return false
end

-- Рыба из запаса в аквариум или обратно (кнопка FISHES).
local function move(player: Player, uid: any)
	local profile = PlayerData.get(player)
	if not profile or typeof(uid) ~= "string" or tooSoon(player) then
		return
	end
	local inBag, inTank = indexOf(profile.bag, uid), indexOf(profile.fish, uid)
	if inBag then
		if #profile.fish >= Config.Economy.Slots then
			PlayerData.toast(player, "Aquarium is full: take one out first", "info")
			return
		end
		table.insert(profile.fish, table.remove(profile.bag, inBag) :: Types.CaughtFish)
	elseif inTank then
		if #profile.bag >= Config.Economy.Bag then
			PlayerData.toast(player, "No room: sell some fish first", "info")
			return
		end
		table.insert(profile.bag, table.remove(profile.fish, inTank) :: Types.CaughtFish)
	else
		return
	end
	PlayerData.changed(player)
end

local function best(player: Player)
	local profile = PlayerData.get(player)
	if not profile or tooSoon(player) then
		return
	end
	local all: { Types.CaughtFish } = {}
	for _, list in { profile.fish, profile.bag } do
		for _, fish in list do
			table.insert(all, fish)
		end
	end
	table.sort(all, function(a: Types.CaughtFish, b: Types.CaughtFish)
		return a.income > b.income
	end)
	local fish, bag = {}, {}
	for i, one in all do
		table.insert(if i <= Config.Economy.Slots then fish else bag, one)
	end
	profile.fish, profile.bag = fish, bag
	PlayerData.changed(player)
end

-- Взять купленную удочку.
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
	-- Рукоять в кулаке. Рука поднята вперёд (client/Poses, поза rod), удилище смотрит от игрока
	-- вперёд и вверх.
	rod:PivotTo(
		hand.CFrame * CFrame.new(0, -hand.Size.Y / 2, 0) * CFrame.Angles(math.rad(-14), 0, 0)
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
		actedAt[player] = nil
	end)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Remotes.Buy.OnServerEvent:Connect(function(player: Player, kind: any, tier: any)
		if kind == "rod" then
			buyRod(player, tier)
		end
	end)
	Remotes.FishMove.OnServerEvent:Connect(move)
	Remotes.FishBest.OnServerEvent:Connect(best)
	Remotes.Sell.OnServerEvent:Connect(sell)
end

return Shop
