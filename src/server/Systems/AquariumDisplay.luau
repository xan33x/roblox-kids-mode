--!strict
-- Аквариум игрока: доход на табличке над входом и рыбы за стеклом (раздел 3.5).
-- Плавают только лучшие рыбы: чем они крупнее, тем их меньше (до 12 мелких или 3 гиганта).
-- Рыбу строит Shared/FishModel. Плавание рисует клиент (Controllers/AquariumSwim): рыбы помечены тегом.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Types = require(ReplicatedStorage.Shared.Types)
local Harbor = require(script.Parent.Harbor)
local PlayerData = require(script.Parent.PlayerData)

local AquariumDisplay = {}

local TAG = "AquariumFish"
local BUDGET = 12 -- «места» для плавающих рыб: мелкая занимает 1, гигант — до 4

-- Видимый размер рыбы в студах: растёт с редкостью и размером.
local function displaySize(fish: Types.CaughtFish): number
	return Fishing.girth(fish.id, fish.size, 11)
end

local function swimmers(fishList: { Types.CaughtFish }): { Types.CaughtFish }
	local sorted: { Types.CaughtFish } = table.clone(fishList)
	table.sort(sorted, function(a: Types.CaughtFish, b: Types.CaughtFish)
		return a.income > b.income
	end)
	local chosen: { Types.CaughtFish } = {}
	local used = 0
	for _, fish in sorted do
		local cost = math.clamp(math.floor(displaySize(fish) / 3), 1, 4)
		if used + cost > BUDGET then
			break
		end
		used += cost
		table.insert(chosen, fish)
	end
	return chosen
end

local function makeFish(fish: Types.CaughtFish, inside: BasePart, folder: Instance)
	local size = displaySize(fish)
	local model = FishModel.create(fish.id, size, fish.mutation)
	local half = inside.Size / 2 - Vector3.new(size, size, size) / 2
	local offset = inside.CFrame:VectorToWorldSpace(
		Vector3.new(
			(math.random() * 2 - 1) * half.X * 0.15,
			(math.random() * 2 - 1) * math.max(0, half.Y) * 0.7,
			(math.random() * 2 - 1) * half.Z * 0.15
		)
	)
	model:PivotTo(CFrame.new(inside.Position + offset))
	-- Плавает овалом вдоль широкой стороны: полуоси и поворот аквариума.
	model:SetAttribute("SwimX", math.max(3, half.X * (0.45 + 0.4 * math.random())))
	model:SetAttribute("SwimZ", math.max(2, half.Z * (0.35 + 0.4 * math.random())))
	local _, turn = inside.CFrame:ToOrientation()
	model:SetAttribute("SwimTurn", turn)
	CollectionService:AddTag(model, TAG)
	model.Parent = folder
end

local shown: { [Player]: string } = {} -- какие рыбы уже плавают: те же — не пересоздаём

local function refresh(player: Player)
	local info = Harbor.aquariumOf(player)
	local profile = PlayerData.get(player)
	if not info or not profile then
		return
	end
	local folder = info.model:FindFirstChild("Fish")
	local swims = swimmers(profile.fish)
	local ids = {}
	for _, fish in swims do
		table.insert(ids, fish.uid)
	end
	local key = table.concat(ids, " ")
	if not folder or shown[player] ~= key then
		shown[player] = key
		if folder then
			folder:Destroy()
		end
		local newFolder = Instance.new("Folder")
		newFolder.Name = "Fish"
		newFolder.Parent = info.model
		for _, fish in swims do
			makeFish(fish, info.inside, newFolder)
		end
	end

	info.sign.Text = "+$" .. Format.big(PlayerData.totalIncome(profile)) .. "/s"
end

local function clear(player: Player)
	shown[player] = nil
	local info = Harbor.aquariumOf(player)
	if not info then
		return
	end
	local folder = info.model:FindFirstChild("Fish")
	if folder then
		folder:Destroy()
	end
end

function AquariumDisplay.start()
	PlayerData.Changed:Connect(refresh)
	-- Harbor освобождает аквариум при выходе; чистим раньше него.
	Players.PlayerRemoving:Connect(clear)
end

return AquariumDisplay
