--!strict
-- Гости и лайки: у входа в каждый аквариум стоит сердце. Подошёл к чужому, нажал — хозяину лайк,
-- гостю немного денег. Один игрок одному аквариуму — раз в день. Аквариум, у которого лайков
-- больше всех на сервере, носит корону. Вид рисует клиент (Controllers/LikesFx) по атрибутам
-- модели аквариума: Owner — UserId хозяина (0 — свободен), Likes, Crown.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Remotes = require(script.Parent.Parent.Game.Remotes)
local Harbor = require(script.Parent.Harbor)
local PlayerData = require(script.Parent.PlayerData)

local Likes = {}

local L = Config.Likes

-- Кто хозяин, сколько лайков и у кого корона: атрибуты меняются, только если есть что менять.
local function refresh()
	local best, crown = 0, 0
	for _, info in Harbor.all() do
		local owner = Harbor.ownerOf(info.index)
		local profile = if owner then PlayerData.get(owner) else nil
		local likes = if profile then profile.likes else 0
		info.model:SetAttribute("Owner", if owner then owner.UserId else 0)
		info.model:SetAttribute("Likes", likes)
		-- При равенстве корона остаётся у того, кто уже в ней.
		if likes > best or (likes == best and likes > 0 and info.model:GetAttribute("Crown")) then
			best, crown = likes, info.index
		end
	end
	for _, info in Harbor.all() do
		info.model:SetAttribute("Crown", info.index == crown)
	end
end

local function like(player: Player, index: number, stand: BasePart)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not (root and root:IsA("BasePart")) or player:GetAttribute("Casting") then
		return
	end
	if (root.Position - stand.Position).Magnitude > L.Range + 5 then
		return
	end
	local owner = Harbor.ownerOf(index)
	local mine = PlayerData.get(player)
	local theirs = if owner then PlayerData.get(owner) else nil
	if not mine then
		return
	end
	if not owner or not theirs then
		PlayerData.toast(player, "Nobody lives here yet", "info")
		return
	end
	if owner == player then
		PlayerData.toast(player, "Your likes: " .. Format.big(mine.likes), "info")
		return
	end
	local key, today = tostring(owner.UserId), PlayerData.today()
	if mine.liked[key] == today then
		PlayerData.toast(player, "Liked! Come back tomorrow", "info")
		return
	end
	-- Вчерашние записи больше не нужны.
	for id, day in mine.liked do
		if day ~= today then
			mine.liked[id] = nil
		end
	end
	mine.liked[key] = today
	theirs.likes += 1
	local reward = math.max(L.RewardMin, math.floor(PlayerData.totalIncome(mine) * L.RewardSeconds))
	mine.money += reward
	PlayerData.changed(player)
	PlayerData.changed(owner)
	refresh()
	Remotes.LikeFx:FireAllClients(index)
	PlayerData.toast(player, "LIKED! +$" .. Format.big(reward), "good")
	PlayerData.toast(owner, player.DisplayName .. " likes your aquarium!", "big")
end

function Likes.start()
	for _, info in Harbor.all() do
		local stand = info.model:FindFirstChild("LikeSpot")
		if stand and stand:IsA("BasePart") then
			local prompt = Instance.new("ProximityPrompt")
			prompt.Name = "LikePrompt"
			prompt.ActionText = "Like"
			prompt.ObjectText = "Aquarium"
			prompt.HoldDuration = 0
			prompt.MaxActivationDistance = L.Range
			prompt.RequiresLineOfSight = false
			prompt.Parent = stand
			prompt.Triggered:Connect(function(player: Player)
				like(player, info.index, stand)
			end)
		end
	end
	PlayerData.Changed:Connect(refresh)
	Players.PlayerRemoving:Connect(function()
		task.defer(refresh)
	end)
	refresh()
end

return Likes
