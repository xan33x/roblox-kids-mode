--!strict
-- Пойманную рыбу игрок держит в двух руках (shared/FishHold) и несёт к своему аквариуму: небольшую
-- перед собой, крупную на поднятых ладонях. Руки к ней тянет клиент (Controllers/Poses).
-- У двери аквариума сервер сам кладёт рыбу внутрь; мест нет — меняет её на самую слабую (deposit).
-- Рыба в руках хранится в профиле (profile.carry), поэтому не пропадает при выходе.
-- Кнопкой или шагом за линию заброса рыба убирается в рюкзак (profile.bag). Удочки в руках
-- в это время нет (Systems/Shop): руки заняты.

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local FishHold = require(ReplicatedStorage.Shared.FishHold)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Format = require(ReplicatedStorage.Shared.Format)
local Types = require(ReplicatedStorage.Shared.Types)
local Remotes = require(script.Parent.Parent.Game.Remotes)
local Harbor = require(script.Parent.Harbor)
local PlayerData = require(script.Parent.PlayerData)

local Carry = {}

local DROP_DISTANCE = 9 -- от двери аквариума, где рыба кладётся сама
local ASK_AGAIN = 6 -- через сколько секунд снова напомнить, что места нет

local models: { [Player]: Model } = {}
local askedAt: { [Player]: number } = {}

-- Рыба в руках: редкая и огромная видна всей гавани. Хвостом машет клиент
-- (Controllers/AquariumSwim).
local function buildFish(fish: Types.CaughtFish): Model
	local model = FishModel.held(fish)
	model.Name = "CarriedFish"
	CollectionService:AddTag(model, "CarriedFish")
	return model
end

local function drop(player: Player)
	local model = models[player]
	if model then
		model:Destroy()
		models[player] = nil
	end
	player:SetAttribute("Carrying", nil)
	player:SetAttribute("CarryFish", nil)
end

-- Дать рыбу в руки персонажу. У старого R6 рук из двух костей нет: у него она над головой.
local function attach(player: Player, fish: Types.CaughtFish)
	drop(player)
	player:SetAttribute("Carrying", fish.id)
	player:SetAttribute("CarryFish", HttpService:JSONEncode(fish)) -- для заказов торговца
	local character = player.Character
	local head = if character then character:FindFirstChild("Head") else nil
	if not (character and head and head:IsA("BasePart")) then
		return
	end
	local model = buildFish(fish)
	local hold = FishHold.of(model, character)
	local torso = character:FindFirstChild("UpperTorso")
	local base = head
	if hold and torso and torso:IsA("BasePart") then
		base = torso
		model:PivotTo(torso.CFrame * hold.at)
		model:SetAttribute("PalmLeft", hold.left)
		model:SetAttribute("PalmRight", hold.right)
		model:SetAttribute("Over", hold.over)
	else
		local extents = model:GetExtentsSize()
		model:PivotTo(head.CFrame * CFrame.new(0, head.Size.Y / 2 + extents.Y / 2 + 1.4, 0))
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = base
			weld.Part1 = part
			weld.Parent = part
		end
	end
	model.Parent = character
	models[player] = model
end

function Carry.give(player: Player, profile: Types.Profile, fish: Types.CaughtFish)
	profile.carry = fish
	askedAt[player] = nil
	attach(player, fish)
end

local function doorOf(player: Player): BasePart?
	local info = Harbor.aquariumOf(player)
	local door = if info then info.model:FindFirstChild("DoorField", true) else nil
	return if door and door:IsA("BasePart") then door else nil
end

local function distanceToDoor(player: Player): number
	local door = doorOf(player)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not door or not root or not root:IsA("BasePart") then
		return math.huge
	end
	local d = root.Position - door.Position
	return Vector3.new(d.X, 0, d.Z).Magnitude
end

local function finish(player: Player, profile: Types.Profile)
	profile.carry = nil
	askedAt[player] = nil
	drop(player)
	PlayerData.changed(player)
end

-- Рыбу из рук забрали: отдал торговцу.
Carry.clear = finish

-- Убрать рыбу в рюкзак, чтобы ловить дальше. false — рюкзак полон.
function Carry.stow(player: Player): boolean
	local profile = PlayerData.get(player)
	local fish = if profile then profile.carry else nil
	if not profile or not fish then
		return true
	end
	if player:GetAttribute("Casting") then
		return false
	end
	if #profile.bag >= Config.Economy.Bag then
		PlayerData.toast(player, "Backpack is full! Sell some fish", "bad")
		return false
	end
	table.insert(profile.bag, fish)
	finish(player, profile)
	PlayerData.toast(player, "In your backpack!", "good")
	return true
end

-- Рыба, которая приносит меньше всех в аквариуме.
local function weakest(list: { Types.CaughtFish }): number
	local at = 1
	for i, fish in list do
		if fish.income < list[at].income then
			at = i
		end
	end
	return at
end

-- Донёс: в аквариум. Полон — новая встаёт на место самой слабой, если приносит больше неё, а та
-- уходит в рюкзак. Новая не лучше — в рюкзак идёт она сама.
local function deposit(player: Player, profile: Types.Profile, fish: Types.CaughtFish)
	if #profile.fish < Config.Economy.Slots then
		table.insert(profile.fish, fish)
		finish(player, profile)
		PlayerData.toast(player, "Added to your aquarium!", "good")
	elseif #profile.bag < Config.Economy.Bag then
		local at = weakest(profile.fish)
		local old = profile.fish[at]
		if fish.income > old.income then
			profile.fish[at] = fish
			table.insert(profile.bag, old)
			finish(player, profile)
			local more = Format.big(fish.income - old.income)
			PlayerData.toast(
				player,
				`UPGRADE! +${more}/s. {Config.FishById[old.id].name} is in your backpack`,
				"good"
			)
		else
			table.insert(profile.bag, fish)
			finish(player, profile)
			PlayerData.toast(player, "Your aquarium fish are better: it's in your backpack", "info")
		end
	elseif os.clock() >= (askedAt[player] or 0) then
		askedAt[player] = os.clock() + ASK_AGAIN
		PlayerData.toast(player, "No room! Sell some fish in FISHES", "bad")
	end
end

function Carry.start()
	Remotes.FishStow.OnServerEvent:Connect(function(player: Player)
		Carry.stow(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		models[player] = nil
		askedAt[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(0.2)
			for _, player in Players:GetPlayers() do
				local profile = PlayerData.get(player)
				local fish = if profile then profile.carry else nil
				-- Во время катсцены заброса улов ещё не показан (Systems/Fishing).
				if not profile or not fish or player:GetAttribute("Casting") then
					continue
				end
				-- После возрождения или входа в игру вернуть рыбу в руки.
				local model = models[player]
				if not model or not model.Parent or model.Parent ~= player.Character then
					attach(player, fish)
				end
				if distanceToDoor(player) <= DROP_DISTANCE then
					deposit(player, profile, fish)
				end
			end
		end
	end)
end

return Carry
