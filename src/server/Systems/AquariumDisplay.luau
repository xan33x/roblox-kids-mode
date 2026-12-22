--!strict
-- Аквариум игрока: табло у входа и рыбы за стеклом (раздел 3.5).
-- Плавают только лучшие рыбы: чем они крупнее, тем их меньше (до 8 мелких или 1–2 гиганта).
-- Рыбу строит Shared/FishModel. Плавание рисует клиент (Controllers/AquariumSwim): рыбы помечены тегом.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Types = require(ReplicatedStorage.Shared.Types)
local Harbor = require(script.Parent.Harbor)
local PlayerData = require(script.Parent.PlayerData)

local AquariumDisplay = {}

local TAG = "AquariumFish"
local BUDGET = 8 -- «места» для плавающих рыб: мелкая занимает 1, гигант — до 4

-- Видимый размер рыбы в студах: растёт с редкостью и размером.
local function displaySize(fish: Types.CaughtFish): number
	return Fishing.girth(fish.id, fish.size, 14)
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
	-- Гиганты держатся в центре, мелкие ближе к стенкам.
	local half = inside.Size / 2 - Vector3.new(size, size, size) / 2
	local spread = math.clamp(1 - size / 12, 0.15, 1)
	local offset = Vector3.new(
		(math.random() * 2 - 1) * half.X * spread,
		(math.random() * 2 - 1) * half.Y * 0.6,
		(math.random() * 2 - 1) * half.Z * spread
	)
	model:PivotTo(CFrame.new(inside.Position + offset))
	model:SetAttribute("SwimRadius", math.max(2, math.min(half.X, half.Z) * spread))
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

	local best: Types.CaughtFish? = nil
	for _, fish in profile.fish do
		if not best or fish.income > best.income then
			best = fish
		end
	end
	local gui = info.board:FindFirstChildOfClass("SurfaceGui")
	local label = if gui then gui:FindFirstChildOfClass("TextLabel") else nil
	if label then
		local lines = {
			string.upper(player.DisplayName) .. "'S AQUARIUM",
			"$" .. Format.big(PlayerData.totalIncome(profile)) .. "/s",
			string.format("%d/%d fish", #profile.fish, Config.Economy.Slots),
		}
		if best then
			table.insert(lines, "Best: " .. Config.FishById[best.id].name)
		end
		label.Text = table.concat(lines, "\n")
	end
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
	local gui = info.board:FindFirstChildOfClass("SurfaceGui")
	local label = if gui then gui:FindFirstChildOfClass("TextLabel") else nil
	if label then
		label.Text = "AQUARIUM\n$0/s"
	end
end

function AquariumDisplay.start()
	PlayerData.Changed:Connect(refresh)
	-- Harbor освобождает аквариум при выходе; чистим раньше него.
	Players.PlayerRemoving:Connect(clear)
end

return AquariumDisplay
