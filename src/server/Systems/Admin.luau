--!strict
-- Панель ADMIN для проверок (Controllers/AdminUi): Кракен сейчас, время суток, деньги, уровни, рыбы.
-- Клиент шлёт только имя кнопки; кому можно и что она делает, решает сервер. Обычный игрок кнопки не
-- видит, а его запросы сервер не слушает.
-- Админ — кто запустил игру в Studio, её создатель и все, кто зашёл в закрытое место для проверок.
-- Место из Config.Admin.TestPlaces нельзя открывать всем: там админ каждый.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterPlayer = game:GetService("StarterPlayer")

local Config = require(ReplicatedStorage.Shared.Config)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Types = require(ReplicatedStorage.Shared.Types)
local Remotes = require(script.Parent.Parent.Game.Remotes)
local Carry = require(script.Parent.Carry)
local Harbor = require(script.Parent.Harbor)
local Kraken = require(script.Parent.Kraken)
local PlayerData = require(script.Parent.PlayerData)
local Training = require(script.Parent.Training)

local Admin = {}

local rng = Random.new()
local K = Config.Harbor.Kraken
local LAND = Config.Harbor.LandHeight + 4

local function isAdmin(player: Player): boolean
	return RunService:IsStudio()
		or table.find(Config.Admin.TestPlaces, game.PlaceId) ~= nil
		or (game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId)
end

local function busy(player: Player): boolean
	return player:GetAttribute("Casting") == true or player:GetAttribute("Fighting") == true
end

local function teleport(player: Player, at: Vector3, look: Vector3): boolean
	local character = player.Character
	if not character or busy(player) then
		return false
	end
	Training.stop(player) -- на тренировке персонаж закреплён
	character:PivotTo(CFrame.lookAt(at, Vector3.new(look.X, at.Y, look.Z)))
	return true
end

local function catch(id: string): Types.CaughtFish
	local size = Config.Sizes[Fishing.rollSize(rng:NextNumber(), 1, 1)].id
	local mutation = if rng:NextNumber() < 0.4
		then Fishing.rollMutation(rng, #Config.Zones)
		else nil
	return {
		uid = HttpService:GenerateGUID(false),
		id = id,
		size = size,
		mutation = mutation,
		income = Fishing.income(id, size, mutation),
	}
end

-- Каждая команда возвращает, что показать на экране; nil — не вышло.
type Command = (player: Player, profile: Types.Profile) -> string?
local COMMANDS: { [string]: Command } = {
	kraken = function()
		return if Kraken.call() then "Kraken in 3 seconds!" else nil
	end,
	krakenWin = function()
		return if Kraken.defeat() then "Kraken defeated" else nil
	end,
	krakenGo = function()
		return if Kraken.dismiss() then "Kraken leaves" else nil
	end,
	day = function()
		workspace:SetAttribute("DayPhase", 0.28)
		return "Day"
	end,
	sunset = function()
		workspace:SetAttribute("DayPhase", 0.62)
		return "Sunset"
	end,
	night = function()
		workspace:SetAttribute("DayPhase", 0.8)
		return "Night"
	end,
	clock = function()
		workspace:SetAttribute("DayPhase", nil)
		return "Time runs again"
	end,
	money = function(player, profile)
		profile.money = math.max(profile.money * 10, 1e6)
		PlayerData.changed(player)
		return "Money!"
	end,
	level = function(player, profile)
		-- Игрок видит мелкие уровни (Fishing.rank): десять мелких — это два крупных.
		local part = profile.xp / Fishing.xpFor(profile.level)
		profile.level += math.ceil(10 / Config.Power.Steps)
		profile.xp = math.min(
			math.ceil(part * Fishing.xpFor(profile.level)),
			Fishing.xpFor(profile.level) - 1
		)
		PlayerData.changed(player)
		return "Level " .. Fishing.rank(profile.level, profile.xp)
	end,
	rods = function(player, profile)
		profile.rod = #Config.Rods
		PlayerData.changed(player)
		return "All rods unlocked"
	end,
	-- Аквариум доверху: осьминог и случайные виды, у которых есть модель.
	fish = function(player, profile)
		local kinds: { string } = {}
		for _, fish in Config.Fish do
			if FishModel.has(fish.id) then
				table.insert(kinds, fish.id)
				if fish.name == "Octopus" and #profile.fish < Config.Economy.Slots then
					table.insert(profile.fish, catch(fish.id))
				end
			end
		end
		while #profile.fish < Config.Economy.Slots do
			table.insert(profile.fish, catch(kinds[rng:NextInteger(1, #kinds)]))
		end
		PlayerData.changed(player)
		return "Aquarium is full"
	end,
	empty = function(player, profile)
		table.clear(profile.fish)
		PlayerData.changed(player)
		return "Aquarium is empty"
	end,
	hatch = function(player)
		local at = Vector3.new(K.X, LAND, K.Z + K.Radius + 12)
		return if teleport(player, at, Vector3.new(K.X, 0, K.Z)) then "Hatch" else nil
	end,
	pier = function(player)
		local at = Vector3.new(0, LAND + 2, -4)
		return if teleport(player, at, Vector3.new(0, 0, 60)) then "Pier" else nil
	end,
	tank = function(player)
		local info = Harbor.aquariumOf(player)
		if not info then
			return nil
		end
		local at = info.spawn.Position
		return if teleport(player, at, at + info.spawn.LookVector * 10) then "My aquarium" else nil
	end,
	speed = function(player)
		local character = player.Character
		local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
		if not humanoid then
			return nil
		end
		humanoid.WalkSpeed = if humanoid.WalkSpeed > 30
			then StarterPlayer.CharacterWalkSpeed
			else 60
		return "Speed " .. humanoid.WalkSpeed
	end,
	reset = function(player, profile)
		if busy(player) then
			return nil
		end
		Training.stop(player)
		Carry.clear(player, profile) -- иначе рыба останется над головой
		PlayerData.reset(player)
		return "Progress reset"
	end,
}

function Admin.start()
	local function mark(player: Player)
		if isAdmin(player) then
			player:SetAttribute("Admin", true)
		end
	end
	Players.PlayerAdded:Connect(mark)
	for _, player in Players:GetPlayers() do
		mark(player)
	end
	Remotes.Admin.OnServerEvent:Connect(function(player: Player, name: any)
		local profile = PlayerData.get(player)
		local command = if typeof(name) == "string" then COMMANDS[name] else nil
		if not (isAdmin(player) and profile and command) then
			return
		end
		local said = command(player, profile)
		PlayerData.toast(player, said or "Not now", if said then "good" else "bad")
	end)
end

return Admin
