--!strict
-- Тренировка «Вытащи со дна» (раздел 3.6, решено 21.12.2026): у своего аквариума
-- игрок тянет со дна груз. Тап — рывок и +сила; пока стоишь на мостках, катушка
-- тянет сама, но реже. Прибавка зависит от самой дальней достигнутой зоны.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(script.Parent.Parent.Game.Remotes)
local Harbor = require(script.Parent.Harbor)
local PlayerData = require(script.Parent.PlayerData)

local Training = {}

local RANGE = 9 -- студов от мостков

local lastPull: { [Player]: number } = {}

local function nearSpot(player: Player): boolean
	local info = Harbor.aquariumOf(player)
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not info or not root or not root:IsA("BasePart") then
		return false
	end
	return (root.Position - info.training.Position).Magnitude <= RANGE
end

local function pull(player: Player)
	local profile = PlayerData.get(player)
	if not profile then
		return
	end
	local gain = Config.Training.Gain[math.clamp(profile.bestZone, 1, #Config.Training.Gain)]
	profile.strength += gain
	player:SetAttribute("Strength", profile.strength)
	player:SetAttribute(
		"TrainLoad",
		Config.Training.Loads[math.clamp(profile.bestZone, 1, #Config.Training.Loads)]
	)
end

function Training.start()
	Remotes.TrainPull.OnServerEvent:Connect(function(player: Player)
		local now = os.clock()
		if now - (lastPull[player] or 0) < Config.Training.TapCooldown or not nearSpot(player) then
			return
		end
		lastPull[player] = now
		pull(player)
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		lastPull[player] = nil
	end)
	-- Бесплатная катушка: сама тянет, пока игрок стоит на мостках.
	task.spawn(function()
		while true do
			task.wait(Config.Training.AutoInterval)
			for _, player in Players:GetPlayers() do
				if nearSpot(player) then
					pull(player)
				end
			end
		end
	end)
end

return Training
