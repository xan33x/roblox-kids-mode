--!strict
-- Мировая таблица лидеров: аквариумы, которые приносят больше всего денег в секунду. Одна на все
-- серверы игры. Доход считает сервер (PlayerData.totalIncome), клиент только показывает
-- (Controllers/Leaderboard) — берёт готовые строки из атрибута Leaderboard у workspace.
--
-- Надолго числа лежат в OrderedDataStore. Чтобы таблица была живой, серверы ещё и пишут друг другу
-- (MessagingService): новый рекорд виден на других серверах через несколько секунд, а свои игроки —
-- сразу. Нет доступа к DataStore (Studio) — в таблице те, кто сейчас на сервере.

local DataStoreService = game:GetService("DataStoreService")
local HttpService = game:GetService("HttpService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserService = game:GetService("UserService")

local Config = require(ReplicatedStorage.Shared.Config)
local PlayerData = require(script.Parent.PlayerData)

local Leaderboard = {}

local L = Config.Leaderboard
local TOPIC = "LeaderboardIncome"
local FRESH = 120 -- секунд верим сообщению другого сервера; потом число уже есть в хранилище

local store: OrderedDataStore? = nil

local world: { [number]: number } = {} -- лучшие из хранилища: UserId → доход
local heard: { [number]: { value: number, at: number } } = {} -- что сказали другие серверы
local here: { [number]: number } = {} -- игроки этого сервера
local sent: { [number]: number } = {} -- что уже разослали
local written: { [number]: number } = {} -- что уже записали
local names: { [number]: string } = {}
local asking: { [number]: boolean } = {}
local writing = 0

-- OrderedDataStore хранит только целые до 2^63, а доход растёт без предела: пишем его логарифм.
local SCALE = 1e13
local function pack(value: number): number
	return math.floor(math.log10(1 + math.max(0, value)) * SCALE + 0.5)
end
local function unpack(key: number): number
	return 10 ^ (key / SCALE) - 1
end

local function learnNames(ids: { number })
	local unknown: { number } = {}
	for _, id in ids do
		local player = Players:GetPlayerByUserId(id)
		if player then
			names[id] = player.DisplayName
		elseif not names[id] and not asking[id] then
			asking[id] = true
			table.insert(unknown, id)
		end
	end
	if #unknown == 0 then
		return
	end
	task.spawn(function()
		local ok, infos = pcall(function()
			return UserService:GetUserInfosByUserIdsAsync(unknown)
		end)
		if ok then
			for _, info in infos :: any do
				names[info.Id] = info.DisplayName
			end
		end
		-- Не ответили — спросим ещё раз, но не сразу.
		task.wait(10)
		for _, id in unknown do
			asking[id] = nil
		end
	end)
end

-- Все, кого знаем, по убыванию: свой игрок важнее сообщения, сообщение важнее хранилища.
type Place = { id: number, value: number }
local function standings(): { Place }
	local all = table.clone(world)
	local now = os.clock()
	for id, word in heard do
		if now - word.at > FRESH then
			heard[id] = nil
		else
			all[id] = word.value
		end
	end
	for id, value in here do
		all[id] = value
	end
	local list: { Place } = {}
	for id, value in all do
		if value > 0 then
			table.insert(list, { id = id, value = value })
		end
	end
	table.sort(list, function(a: Place, b: Place)
		return if a.value == b.value then a.id < b.id else a.value > b.value
	end)
	return list
end

local function show()
	local list = standings()
	local rows, ids = {}, {}
	for i = 1, math.min(L.Rows, #list) do
		table.insert(ids, list[i].id)
	end
	learnNames(ids)
	for i, id in ids do
		rows[i] = { id = id, name = names[id] or "...", value = list[i].value }
	end
	workspace:SetAttribute("Leaderboard", HttpService:JSONEncode(rows))
	-- Место игрока; 0 — ещё ниже, чем хранилище нам отдало.
	local place: { [number]: number } = {}
	for i, row in list do
		place[row.id] = i
	end
	for _, player in Players:GetPlayers() do
		local at = place[player.UserId] or 0
		player:SetAttribute("TopPlace", if at <= L.Depth then at else 0)
	end
end

local function measure()
	for _, player in Players:GetPlayers() do
		-- Прогресс не загрузился: у игрока временный пустой аквариум, рекорд им не портим.
		local profile = if PlayerData.trusted(player) then PlayerData.get(player) else nil
		here[player.UserId] = if profile then PlayerData.totalIncome(profile) else nil
	end
end

-- Другим серверам — только те числа, что изменились.
local function tell()
	local news: { [string]: number } = {}
	local any = false
	for id, value in here do
		if sent[id] ~= value then
			sent[id] = value
			news[tostring(id)] = value
			any = true
		end
	end
	if any then
		pcall(function()
			MessagingService:PublishAsync(TOPIC, news)
		end)
	end
end

local function write(id: number, value: number)
	local ds = store
	if not ds or id <= 0 or written[id] == value then
		return
	end
	writing += 1
	local ok = pcall(function()
		ds:SetAsync(tostring(id), pack(value))
	end)
	writing -= 1
	if ok then
		written[id] = value
		if world[id] then
			world[id] = value
		end
	end
end

local function readWorld()
	local ds = store
	if not ds then
		return
	end
	local ok, page = pcall(function()
		return ds:GetSortedAsync(false, L.Depth):GetCurrentPage()
	end)
	if not ok then
		return
	end
	local new: { [number]: number } = {}
	for _, entry in page :: any do
		local id = tonumber(entry.key)
		if id and typeof(entry.value) == "number" then
			new[id] = unpack(entry.value)
		end
	end
	world = new
end

function Leaderboard.start()
	local ok, result = pcall(function()
		return DataStoreService:GetOrderedDataStore(L.Store)
	end)
	store = if ok then result else nil

	Players.PlayerRemoving:Connect(function(player: Player)
		local id = player.UserId
		local value = here[id]
		here[id], sent[id] = nil, nil
		if value then
			heard[id] = { value = value, at = os.clock() }
			task.spawn(function()
				write(id, value)
				written[id] = nil
			end)
		end
	end)
	task.spawn(function()
		pcall(function()
			MessagingService:SubscribeAsync(TOPIC, function(message: any)
				if typeof(message.Data) ~= "table" then
					return
				end
				for key, value in message.Data do
					local id = tonumber(key)
					if id and typeof(value) == "number" and value == value then
						heard[id] = { value = value, at = os.clock() }
					end
				end
			end)
		end)
	end)

	task.spawn(function()
		while true do
			measure()
			show()
			task.wait(L.Tick)
		end
	end)
	task.spawn(function()
		while true do
			task.wait(L.Tell)
			tell()
		end
	end)
	task.spawn(function()
		while true do
			readWorld()
			task.wait(L.Refresh)
			for id, value in table.clone(here) do
				task.spawn(write, id, value)
			end
		end
	end)
	game:BindToClose(function()
		for id, value in table.clone(here) do
			task.spawn(write, id, value)
		end
		local deadline = os.clock() + 10
		while writing > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)
end

return Leaderboard
