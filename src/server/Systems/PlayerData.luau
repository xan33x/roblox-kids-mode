--!strict
-- Профили игроков: загрузка и починка, доход аквариума каждую секунду, офлайн-доход,
-- автосохранение и показатели для клиента (атрибуты игрока).
-- Другие системы меняют профиль через PlayerData.get(player) и сообщают PlayerData.changed(player).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Orders = require(ReplicatedStorage.Shared.Orders)
local TrainingStages = require(ReplicatedStorage.Shared.TrainingStages)
local Types = require(ReplicatedStorage.Shared.Types)
local GameFolder = script.Parent.Parent.Game
local Remotes = require(GameFolder.Remotes)
local Save = require(GameFolder.Save)

type Profile = Types.Profile

local PlayerData = {}

local VERSION = 1

type Entry = { profile: Profile, saveEnabled: boolean }
local entries: { [Player]: Entry } = {}

local changedEvent = Instance.new("BindableEvent")
-- Срабатывает с игроком, когда его профиль изменился (для табло и аквариума).
PlayerData.Changed = changedEvent.Event

function PlayerData.get(player: Player): Profile?
	local entry = entries[player]
	return if entry then entry.profile else nil
end

-- Прогресс загружен из хранилища, а не начат заново из-за сбоя. В Studio хранилища нет — верим всегда.
function PlayerData.trusted(player: Player): boolean
	local entry = entries[player]
	return entry ~= nil and (entry.saveEnabled or RunService:IsStudio())
end

function PlayerData.toast(player: Player, text: string, kind: string?)
	if player.Parent then
		Remotes.Toast:FireClient(player, text, kind or "info")
	end
end

function PlayerData.totalIncome(profile: Profile): number
	local total = 0
	for _, fish in profile.fish do
		total += fish.income
	end
	return total
end

-- Номер дня: лайки аквариумам обновляются в полночь по UTC.
function PlayerData.today(): number
	return math.floor(os.time() / 86400)
end

local function fresh(): Profile
	return {
		version = VERSION,
		money = Config.Economy.StartMoney,
		level = 1,
		xp = 0,
		trainLevel = 0,
		trainTier = 1,
		rod = 1,
		equipped = 1,
		fish = {},
		bag = {},
		bestDepth = 0,
		bestZone = 1,
		index = {},
		dex = {},
		lastOnline = os.time(),
		orders = {},
		charms = {},
		likes = 0,
		liked = {},
	}
end

local function num(value: any, default: number): number
	return if typeof(value) == "number" and value == value then value else default
end

-- Чинит загруженные данные: неизвестные рыбы выкидываются, числа проверяются.
-- Одна рыба из сохранения или nil, если запись испорчена.
local function readFish(fish: any): Types.CaughtFish?
	if typeof(fish) ~= "table" or typeof(fish.id) ~= "string" or not Config.FishById[fish.id] then
		return nil
	end
	local size = if typeof(fish.size) == "string" then fish.size else "normal"
	local mutation = if typeof(fish.mutation) == "string" then fish.mutation else nil
	return {
		uid = if typeof(fish.uid) == "string" then fish.uid else HttpService:GenerateGUID(false),
		id = fish.id,
		size = size,
		mutation = mutation,
		income = num(fish.income, 0),
	}
end

-- До 25.12.2026 хранилась сама сила, а глубину умножала удочка (×1,9 за тир). Даём уровень,
-- с которым крючок достаёт не мельче прежнего.
local function levelFromOld(raw: { [string]: any }): number
	local rod = math.clamp(math.floor(num(raw.rod, 1)), 1, #Config.Rods)
	local depth = math.max(num(raw.strength, 0) * 1.9 ^ (rod - 1), num(raw.bestDepth, 0))
	local level = 1
	while level < 200 and Fishing.depth(Fishing.power(level)) < depth do
		level += 1
	end
	return level
end

local function sanitize(raw: { [string]: any }?): Profile
	local profile = fresh()
	if not raw then
		return profile
	end
	profile.money = math.max(0, num(raw.money, 0))
	profile.trainLevel = math.max(0, math.floor(num(raw.trainLevel, 0)))
	profile.trainTier = math.clamp(
		math.floor(num(raw.trainTier, TrainingStages.fromLevel(profile.trainLevel))),
		1,
		TrainingStages.count
	)
	profile.rod = math.clamp(math.floor(num(raw.rod, 1)), 1, #Config.Rods)
	if typeof(raw.level) == "number" then
		profile.level = math.max(1, math.floor(num(raw.level, 1)))
		profile.xp = math.clamp(num(raw.xp, 0), 0, Fishing.xpFor(profile.level) - 1)
	else
		profile.level = levelFromOld(raw)
	end
	if typeof(raw.fish) == "table" then
		for _, fish in raw.fish do
			local parsed = readFish(fish)
			if parsed then
				table.insert(profile.fish, parsed)
			end
		end
	end
	if typeof(raw.bag) == "table" then
		for _, fish in raw.bag do
			local parsed = readFish(fish)
			if parsed then
				table.insert(profile.bag, parsed)
			end
		end
	end
	profile.carry = readFish(raw.carry)
	profile.equipped = math.clamp(math.floor(num(raw.equipped, profile.rod)), 1, profile.rod)
	-- До 22.12.2026 рекорд хранился как bestDistance (дальность заброса).
	-- Рекорд не глубже, чем достаёт сила: с новым биомом шкала глубины растянулась (31.12.2026).
	profile.bestDepth = math.clamp(
		num(raw.bestDepth, num(raw.bestDistance, 0)),
		0,
		Fishing.depth(Fishing.power(profile.level, profile.xp))
	)
	profile.bestZone = math.clamp(math.floor(num(raw.bestZone, 1)), 1, #Config.Zones)
	if typeof(raw.index) == "table" then
		for id, value in raw.index do
			if typeof(id) == "string" and value == true and Config.FishById[id] then
				profile.index[id] = true
			end
		end
	end
	-- Улов не досмотрели до конца: деньги за него всё равно игрока.
	profile.money += math.max(0, num(raw.due, 0))
	if raw.dueTwin == true and profile.carry and #profile.bag < Config.Economy.Bag then
		local twin = table.clone(profile.carry)
		twin.uid = HttpService:GenerateGUID(false)
		table.insert(profile.bag, twin)
	end
	if typeof(raw.dex) == "table" then
		for id, bits in raw.dex do
			if typeof(id) == "string" and Config.FishById[id] then
				-- Незнакомые биты бережём: их мог записать сервер новее этого.
				profile.dex[id] = math.clamp(math.floor(num(bits, 0)), 0, 0xFFFFFFFF)
			end
		end
	end
	-- До 22.12.2026 индекс помнил только вид. Облик берём у рыб игрока, а если такой рыбы уже
	-- нет — считаем, что ловил обычную.
	local function mark(fish: Types.CaughtFish)
		local look = Fishing.lookOf(fish.mutation)
		profile.dex[fish.id] = bit32.replace(profile.dex[fish.id] or 0, 1, look)
	end
	for _, list in { profile.fish, profile.bag } do
		for _, fish in list do
			mark(fish)
		end
	end
	if profile.carry then
		mark(profile.carry)
	end
	for id in profile.index do
		if profile.dex[id] == nil then
			profile.dex[id] = 1
		end
	end
	profile.lastOnline = num(raw.lastOnline, os.time())
	profile.orders = Orders.read(raw.orders)
	if typeof(raw.charms) == "table" then
		for _, kind in raw.charms do
			if
				typeof(kind) == "string"
				and Config.Dice.Kinds[kind]
				and #profile.charms < Config.Orders.CharmsMost
			then
				table.insert(profile.charms, kind)
			end
		end
	end
	profile.likes = math.max(0, math.floor(num(raw.likes, 0)))
	if typeof(raw.liked) == "table" then
		-- Чужие номера не храним дольше дня.
		for id, day in raw.liked do
			if typeof(id) == "string" and day == PlayerData.today() then
				profile.liked[id] = day
			end
		end
	end
	return profile
end

-- Сила и уровень, как их видит игрок (Fishing.rank).
local function publishLevel(player: Player, profile: Profile)
	local shown, got, full = Fishing.rank(profile.level, profile.xp)
	player:SetAttribute("Strength", Fishing.power(profile.level, profile.xp))
	player:SetAttribute("Level", shown)
	player:SetAttribute("Xp", got)
	player:SetAttribute("XpFull", full)
end

-- Показатели для интерфейса: числа атрибутами, список рыб — JSON.
local function publish(player: Player, profile: Profile)
	player:SetAttribute("Money", profile.money)
	publishLevel(player, profile)
	player:SetAttribute("TrainTier", profile.trainTier)
	player:SetAttribute("Rod", profile.rod)
	player:SetAttribute("RodEquipped", profile.equipped)
	player:SetAttribute("Income", PlayerData.totalIncome(profile))
	player:SetAttribute("BestDepth", profile.bestDepth)
	player:SetAttribute("BestZone", profile.bestZone)
	player:SetAttribute("Slots", Config.Economy.Slots)
	player:SetAttribute("Fish", HttpService:JSONEncode(profile.fish))
	player:SetAttribute("Bag", HttpService:JSONEncode(profile.bag))
	player:SetAttribute("Dex", HttpService:JSONEncode(profile.dex))
	player:SetAttribute("Orders", HttpService:JSONEncode(profile.orders))
	player:SetAttribute("Charms", HttpService:JSONEncode(profile.charms))
	player:SetAttribute("Likes", profile.likes)
	player:SetAttribute("Liked", HttpService:JSONEncode(profile.liked))
end

-- Начать с нуля (панель ADMIN).
function PlayerData.reset(player: Player)
	local entry = entries[player]
	if entry then
		entry.profile = fresh()
		PlayerData.changed(player)
	end
end

function PlayerData.changed(player: Player)
	local profile = PlayerData.get(player)
	if profile then
		publish(player, profile)
		changedEvent:Fire(player)
	end
end

-- Опыт за тренировку и бой: полная шкала — новый уровень и ещё силы. Возвращает прибавку уровней,
-- как их видит игрок.
function PlayerData.addXp(player: Player, gain: number): number
	local profile = PlayerData.get(player)
	if not profile then
		return 0
	end
	local before = Fishing.rank(profile.level, profile.xp)
	local was = Fishing.power(profile.level, profile.xp)
	profile.xp += gain
	while profile.xp >= Fishing.xpFor(profile.level) do
		profile.xp -= Fishing.xpFor(profile.level)
		profile.level += 1
	end
	publishLevel(player, profile)
	local after = Fishing.rank(profile.level, profile.xp)
	-- На тренировке уровень приходит каждые несколько секунд: его празднует сама шкала (Hud).
	if after > before and player:GetAttribute("Training") ~= true then
		local up = Fishing.power(profile.level, profile.xp) - was
		PlayerData.toast(player, "LEVEL " .. after .. "! +" .. up .. " POWER", "good")
	end
	return after - before
end

-- Деньги меняются каждую секунду: отдельно от полной публикации, без JSON рыб.
local function publishMoney(player: Player, profile: Profile)
	player:SetAttribute("Money", profile.money)
end

-- Сколько записей идёт прямо сейчас: сервер не закроется, пока они не кончатся.
local saving = 0

local function save(player: Player, entry: Entry, release: boolean)
	if not entry.saveEnabled then
		return
	end
	entry.profile.lastOnline = os.time()
	saving += 1
	local called, _, stolen = pcall(Save.save, player.UserId, entry.profile :: any, release)
	saving -= 1
	if called and stolen then
		-- Игрока забрал другой сервер: дальше отсюда не пишем.
		entry.saveEnabled = false
	end
end

local function onPlayerAdded(player: Player)
	local ok, raw = Save.load(player.UserId)
	if not player.Parent then
		-- Мог выйти и сразу вернуться сюда же: тогда блокировка уже нового захода, её не трогаем.
		if ok and not Players:GetPlayerByUserId(player.UserId) then
			Save.unlock(player.UserId)
		end
		return
	end
	local profile = sanitize(raw)
	entries[player] = { profile = profile, saveEnabled = ok }

	-- Офлайн-доход: до 8 часов, половина скорости.
	if raw then
		local away = math.clamp(os.time() - profile.lastOnline, 0, Config.Economy.OfflineMaxSeconds)
		local earned = away * PlayerData.totalIncome(profile) * Config.Economy.OfflineShare
		if earned >= 1 then
			profile.money += earned
			task.delay(
				3,
				PlayerData.toast,
				player,
				"While you were away: +$" .. Format.big(earned),
				"good"
			)
		end
	end
	PlayerData.changed(player)
	if not ok then
		task.delay(3, PlayerData.toast, player, "Saving is unavailable right now", "bad")
	end
end

local function onPlayerRemoving(player: Player)
	local entry = entries[player]
	entries[player] = nil
	if entry then
		task.spawn(save, player, entry, true)
	end
end

function PlayerData.start()
	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end

	-- Доход аквариума раз в секунду.
	task.spawn(function()
		while true do
			task.wait(1)
			for player, entry in entries do
				local income = PlayerData.totalIncome(entry.profile)
				if income > 0 then
					entry.profile.money += income
					publishMoney(player, entry.profile)
				end
			end
		end
	end)

	task.spawn(function()
		while true do
			task.wait(Config.AUTOSAVE_INTERVAL)
			for player, entry in entries do
				task.spawn(save, player, entry, false)
			end
		end
	end)

	game:BindToClose(function()
		for player, entry in entries do
			task.spawn(save, player, entry, true)
		end
		-- Ждём и тех, кто вышел только что: их запись уже идёт.
		local deadline = os.clock() + 25
		while saving > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return PlayerData
