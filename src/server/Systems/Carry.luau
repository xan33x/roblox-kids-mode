--!strict
-- Пойманную рыбу игрок держит над головой и несёт к своему аквариуму.
-- У двери аквариума сервер сам кладёт рыбу внутрь. Если мест нет — клиенту открывается
-- меню замены (Controllers/AquariumUi): продать одну из рыб и положить новую или продать новую.
-- Рыба в руках хранится в профиле (profile.carry), поэтому не пропадает при выходе.
-- Пока игрок несёт рыбу, забрасывать нельзя (Systems/Fishing).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Types = require(ReplicatedStorage.Shared.Types)
local Remotes = require(script.Parent.Parent.Game.Remotes)
local Harbor = require(script.Parent.Harbor)
local PlayerData = require(script.Parent.PlayerData)

local Carry = {}

local DROP_DISTANCE = 9 -- от двери аквариума, где рыба кладётся сама
local SWAP_DISTANCE = 30 -- в каком радиусе от двери принимается выбор в меню замены
local ASK_AGAIN = 6 -- через сколько секунд снова показать меню, если игрок стоит у двери

local models: { [Player]: Model } = {}
local askedAt: { [Player]: number } = {}

local function sellValue(fish: Types.CaughtFish): number
	return fish.income * Config.Economy.SellSeconds
end

-- Модель рыбы над головой: своя модель вида, если есть, иначе цветной шар.
local function buildFish(fish: Types.CaughtFish): Model
	local info = Config.FishById[fish.id]
	local size = math.clamp(2 + math.log(math.max(fish.income, 1), 10), 2.5, 5)
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local folder = if shared then shared:FindFirstChild("FishModels") else nil
	local template = if folder then folder:FindFirstChild(fish.id) else nil
	local model: Model
	if template and template:IsA("Model") then
		model = template:Clone()
		model:ScaleTo(size / math.max(model:GetExtentsSize().X, 0.1))
	else
		model = Instance.new("Model")
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.new(size, size * 0.7, size)
		ball.Color = Config.RarityById[info.rarity].color
		ball.Material = Enum.Material.SmoothPlastic
		ball.Parent = model
		model.PrimaryPart = ball
	end
	model.Name = "CarriedFish"
	return model
end

local function drop(player: Player)
	local model = models[player]
	if model then
		model:Destroy()
		models[player] = nil
	end
	player:SetAttribute("Carrying", nil)
end

-- Прикрепить рыбу над головой персонажа.
local function attach(player: Player, fish: Types.CaughtFish)
	drop(player)
	player:SetAttribute("Carrying", fish.id)
	local character = player.Character
	local head = if character then character:FindFirstChild("Head") else nil
	if not (character and head and head:IsA("BasePart")) then
		return
	end
	local model = buildFish(fish)
	local extents = model:GetExtentsSize()
	model:PivotTo(head.CFrame * CFrame.new(0, head.Size.Y / 2 + extents.Y / 2 + 1.4, 0))
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = false
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.Massless = true
			local weld = Instance.new("WeldConstraint")
			weld.Part0 = head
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

local function deposit(player: Player, profile: Types.Profile, fish: Types.CaughtFish)
	if #profile.fish < Config.Economy.Slots then
		table.insert(profile.fish, fish)
		finish(player, profile)
		PlayerData.toast(player, "Added to your aquarium!", "good")
	elseif os.clock() >= (askedAt[player] or 0) then
		askedAt[player] = os.clock() + ASK_AGAIN
		Remotes.AquariumFull:FireClient(player, fish)
	end
end

local function onSwap(player: Player, uid: any)
	local profile = PlayerData.get(player)
	local fish = if profile then profile.carry else nil
	if not profile or not fish or typeof(uid) ~= "string" then
		return
	end
	if distanceToDoor(player) > SWAP_DISTANCE then
		return
	end
	if uid == "new" then
		profile.money += sellValue(fish)
		finish(player, profile)
		PlayerData.toast(player, "Sold for $" .. Format.big(sellValue(fish)), "good")
		return
	end
	for i, old in profile.fish do
		if old.uid == uid then
			profile.money += sellValue(old)
			profile.fish[i] = fish
			finish(player, profile)
			PlayerData.toast(player, "Swapped! +$" .. Format.big(sellValue(old)), "good")
			return
		end
	end
end

function Carry.start()
	Remotes.Swap.OnServerEvent:Connect(onSwap)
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
				if not profile or not fish then
					continue
				end
				-- После возрождения или входа в игру вернуть рыбу над голову.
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
