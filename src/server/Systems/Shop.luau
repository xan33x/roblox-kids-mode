--!strict
-- Магазин и продажа: следующая удочка, уровни её деталей, продажа рыбы из аквариума.
-- Цены и проверки только на сервере. Новая удочка сбрасывает уровни деталей
-- (решено 21.12.2026), но её база сильнее полностью прокачанной прежней.

local Players = game:GetService("Players")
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
	profile.equipped = profile.rod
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

-- Взять купленную удочку со стойки у аквариума.
local function equip(player: Player, tier: any)
	local profile = PlayerData.get(player)
	if not profile or typeof(tier) ~= "number" then
		return
	end
	tier = math.floor(tier)
	if tier < 1 or tier > profile.rod or tier == profile.equipped then
		return
	end
	profile.equipped = tier
	PlayerData.changed(player)
	PlayerData.toast(player, Config.Rods[tier].name .. " equipped!", "good")
end

-- Цвет удочки по тиру: от бамбука к радужной. Набросок, потом модели из Blender.
local function rodColor(tier: number): Color3
	if tier == 1 then
		return Color3.fromRGB(205, 175, 105)
	end
	return Color3.fromHSV(((tier - 2) / 11) * 0.85, 0.7, 0.95)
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
	local rod = Instance.new("Part")
	rod.Name = "HeldRod"
	rod.Size = Vector3.new(0.18, 0.18, 6)
	rod.Color = rodColor(tier)
	rod.Material = if tier == 1 then Enum.Material.Wood else Enum.Material.SmoothPlastic
	rod.CanCollide = false
	rod.CanQuery = false
	rod.CanTouch = false
	rod.Massless = true
	-- Рукоять в кулаке, удилище вперёд и чуть вверх.
	local grip = CFrame.new(0, -hand.Size.Y / 2, 0) * CFrame.Angles(math.rad(25), 0, 0)
	rod.CFrame = hand.CFrame * grip * CFrame.new(0, 0, -2.6)
	local reel = Instance.new("Part")
	reel.Name = "Reel"
	reel.Shape = Enum.PartType.Cylinder
	reel.Size = Vector3.new(0.3, 0.5, 0.5)
	reel.Color = Color3.fromRGB(190, 190, 200)
	reel.Material = Enum.Material.Metal
	reel.CanCollide = false
	reel.Massless = true
	reel.CFrame = rod.CFrame * CFrame.new(0, -0.3, 2)
	local tip = Instance.new("Attachment")
	tip.Name = "RodTip"
	tip.Position = Vector3.new(0, 0, -3)
	tip.Parent = rod
	for _, part in { rod, reel } do
		local weld = Instance.new("WeldConstraint")
		weld.Part0 = hand
		weld.Part1 = part
		weld.Parent = part
	end
	reel.Parent = rod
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
	for _, player in Players:GetPlayers() do
		watch(player)
	end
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
