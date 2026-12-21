--!strict
-- Аквариум игрока: табло у входа и рыбы за стеклом (раздел 3.5).
-- Плавают только лучшие рыбы: чем они крупнее, тем их меньше (до 8 мелких или 1–2 гиганта).
-- Если в ReplicatedStorage.Shared.FishModels (src/shared/FishModels/<id>.rbxm) есть модель вида — ставится она, иначе цветной шар
-- по редкости. Плавание рисует клиент (Controllers/AquariumSwim): рыбы помечены тегом.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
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
	local info = Config.FishById[fish.id]
	local rarityIndex = 1
	for i, rarity in Config.Rarities do
		if rarity.id == info.rarity then
			rarityIndex = i
		end
	end
	local sizeIncome = Fishing.sizeById(fish.size).income
	return 1.6 + rarityIndex * 0.7 + math.log(sizeIncome, 2) * 0.8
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

local MUTATION_MATERIAL: { [string]: Enum.Material } = {
	gold = Enum.Material.Foil,
	diamond = Enum.Material.Glass,
	rainbow = Enum.Material.Neon,
	abyssal = Enum.Material.Neon,
}
local MUTATION_COLOR: { [string]: Color3 } = {
	gold = Color3.fromRGB(255, 205, 60),
	diamond = Color3.fromRGB(190, 240, 255),
	rainbow = Color3.fromRGB(255, 120, 220),
	abyssal = Color3.fromRGB(70, 40, 160),
}

local function makeFish(fish: Types.CaughtFish, inside: BasePart, folder: Instance)
	local info = Config.FishById[fish.id]
	local size = displaySize(fish)
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local models = if shared then shared:FindFirstChild("FishModels") else nil
	local template = if models then models:FindFirstChild(fish.id) else nil
	local root: BasePart
	if template and template:IsA("Model") then
		local model = template:Clone()
		model:ScaleTo(size / math.max(model:GetExtentsSize().X, 0.1))
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				part.Anchored = true
				part.CanCollide = false
			end
		end
		model.Parent = folder
		root = model.PrimaryPart or (model:FindFirstChildWhichIsA("BasePart") :: BasePart)
	else
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.new(size, size * 0.7, size)
		ball.Color = Config.RarityById[info.rarity].color
		ball.Material = Enum.Material.SmoothPlastic
		ball.Anchored = true
		ball.CanCollide = false
		ball.Parent = folder
		root = ball
	end
	local mutation = fish.mutation
	if mutation and root:IsA("Part") then
		root.Material = MUTATION_MATERIAL[mutation] or root.Material
		root.Color = MUTATION_COLOR[mutation] or root.Color
	end
	root.Name = info.name
	-- Гиганты держатся в центре, мелкие ближе к стенкам.
	local half = inside.Size / 2 - Vector3.new(size, size, size) / 2
	local spread = math.clamp(1 - size / 12, 0.15, 1)
	local offset = Vector3.new(
		(math.random() * 2 - 1) * half.X * spread,
		(math.random() * 2 - 1) * half.Y * 0.6,
		(math.random() * 2 - 1) * half.Z * spread
	)
	local target = if root.Parent and root.Parent:IsA("Model") then root.Parent :: Model else nil
	if target then
		target:PivotTo(CFrame.new(inside.Position + offset))
	else
		root.CFrame = CFrame.new(inside.Position + offset)
	end
	root:SetAttribute("Swim", true)
	root:SetAttribute("SwimRadius", math.max(2, math.min(half.X, half.Z) * spread))
	CollectionService:AddTag(root, TAG)
end

local function refresh(player: Player)
	local info = Harbor.aquariumOf(player)
	local profile = PlayerData.get(player)
	if not info or not profile then
		return
	end
	local folder = info.model:FindFirstChild("Fish")
	if folder then
		folder:Destroy()
	end
	local newFolder = Instance.new("Folder")
	newFolder.Name = "Fish"
	newFolder.Parent = info.model
	for _, fish in swimmers(profile.fish) do
		makeFish(fish, info.inside, newFolder)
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
