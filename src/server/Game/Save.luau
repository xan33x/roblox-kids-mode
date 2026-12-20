--!strict
-- Сохранение прогресса между заходами: монеты, уровень скорости и плюши на полках
-- вместе с цветом глазури. Тени, щит, резерв полок и плюш в руках не сохраняются.
--
-- Блокировка сессии защищает от отката при быстром переходе на другой сервер (см. ниже).
--
-- Если DataStore недоступен (Studio без доступа к API, неопубликованное место, сбой Roblox),
-- load возвращает ok = false: игра идёт без сохранения, и старые данные игрока
-- не перезаписываются пустыми.

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Types = require(ReplicatedStorage.Shared.Types)

type PlayerProfile = Types.PlayerProfile

local Save = {}

Save.VERSION = 1
local STORE_NAME = "PlushThieves_v1"
local ATTEMPTS = 3

local store: DataStore? = nil
local storeChecked = false

local function getStore(): DataStore?
	if not storeChecked then
		storeChecked = true
		local ok, result = pcall(function()
			return DataStoreService:GetDataStore(STORE_NAME)
		end)
		if ok then
			store = result
		else
			warn(
				"Сохранение выключено: DataStore недоступен ("
					.. tostring(result)
					.. ")"
			)
		end
	end
	return store
end

local function keyFor(userId: number): string
	return "player_" .. tostring(userId)
end

-- Повторяет вызов DataStore с паузой 1, 2 секунды; возвращает успех и результат.
local function withRetries<T>(what: string, call: () -> T): (boolean, T?)
	local lastError: any = nil
	for attempt = 1, ATTEMPTS do
		local ok, result = pcall(call)
		if ok then
			return true, result
		end
		lastError = result
		if attempt < ATTEMPTS then
			task.wait(attempt)
		end
	end
	warn(
		string.format(
			"%s: не удалось после %d попыток (%s)",
			what,
			ATTEMPTS,
			tostring(lastError)
		)
	)
	return false, nil
end

local function sanitizeQuests(raw: any): Types.QuestState?
	if typeof(raw) ~= "table" or typeof(raw.day) ~= "number" then
		return nil
	end
	local progress: { [string]: number } = {}
	local done: { [string]: boolean } = {}
	if typeof(raw.progress) == "table" then
		for id, value in raw.progress do
			if typeof(id) == "string" and typeof(value) == "number" then
				progress[id] = value
			end
		end
	end
	if typeof(raw.done) == "table" then
		for id, value in raw.done do
			if typeof(id) == "string" and value == true then
				done[id] = true
			end
		end
	end
	return { day = raw.day, progress = progress, done = done }
end

local function sanitize(raw: any): PlayerProfile?
	if typeof(raw) ~= "table" then
		return nil
	end
	local shelves: { [string]: { id: string, variant: number } } = {}
	if typeof(raw.shelves) == "table" then
		for slot, entry in raw.shelves do
			if
				typeof(slot) == "string"
				and typeof(entry) == "table"
				and typeof(entry.id) == "string"
				and typeof(entry.variant) == "number"
			then
				shelves[slot] = { id = entry.id, variant = entry.variant }
			end
		end
	end
	return {
		version = if typeof(raw.version) == "number" then raw.version else Save.VERSION,
		coins = if typeof(raw.coins) == "number" then math.max(0, math.floor(raw.coins)) else 0,
		speedLevel = if typeof(raw.speedLevel) == "number"
			then math.max(0, math.floor(raw.speedLevel))
			else 0,
		shelves = shelves,
		quests = sanitizeQuests(raw.quests),
	}
end

-- Блокировка сессии. Пока игрок на сервере, в записи лежит lock = { job, time }:
-- id сервера и время последней записи. Другой сервер при входе ждёт, пока старый
-- сервер сохранит и снимет блокировку, чтобы не загрузить устаревшие данные.
-- Блокировка старше LOCK_STALE_SECONDS считается брошенной (сервер упал).
-- Автосохранение раз в минуту обновляет time, так что живая блокировка всегда свежая.
local LOCK_STALE_SECONDS = 300
local LOCK_WAITS = { 2, 4, 6, 8 }

local function jobId(): string
	return if game.JobId ~= "" then game.JobId else "studio"
end

local function lockedByOther(old: any, now: number): boolean
	if typeof(old) ~= "table" or typeof(old.lock) ~= "table" then
		return false
	end
	local lock = old.lock
	return lock.job ~= jobId()
		and typeof(lock.time) == "number"
		and now - lock.time < LOCK_STALE_SECONDS
end

-- ok = false: данные получить не удалось, сохранять этому игроку нельзя.
-- ok = true и profile = nil: игрок заходит впервые.
function Save.load(userId: number): (boolean, PlayerProfile?)
	local ds = getStore()
	if not ds then
		return false, nil
	end
	for attempt = 1, #LOCK_WAITS + 1 do
		-- После всех ожиданий забираем блокировку: прежний сервер, скорее всего, упал.
		local force = attempt > #LOCK_WAITS
		local busy = false
		local loaded: any = nil
		local ok = withRetries("Загрузка прогресса " .. userId, function(): any
			return ds:UpdateAsync(keyFor(userId), function(old: any): any
				busy = false
				loaded = old
				if not force and lockedByOther(old, os.time()) then
					busy = true
					return nil -- ничего не пишем, ждём
				end
				local record: { [string]: any } = if typeof(old) == "table"
					then table.clone(old)
					else {}
				record.lock = { job = jobId(), time = os.time() }
				return record
			end)
		end)
		if not ok then
			return false, nil
		end
		if not busy then
			return true, sanitize(loaded)
		end
		task.wait(LOCK_WAITS[attempt])
	end
	return false, nil
end

-- release = true при выходе игрока и закрытии сервера: блокировка снимается.
-- Возвращает false, если записать не удалось или игрока уже забрал другой сервер:
-- тогда эти данные устарели и не пишутся поверх новых.
function Save.save(userId: number, profile: PlayerProfile, release: boolean): boolean
	local ds = getStore()
	if not ds then
		return false
	end
	local stolen = false
	local ok = withRetries("Сохранение прогресса " .. userId, function(): any
		return ds:UpdateAsync(keyFor(userId), function(old: any): any
			stolen = false
			if lockedByOther(old, os.time()) then
				stolen = true
				return nil
			end
			local record: { [string]: any } = table.clone(profile :: any)
			record.lock = if release then nil else { job = jobId(), time = os.time() }
			return record
		end)
	end)
	if stolen then
		warn(
			"Прогресс "
				.. userId
				.. " не записан: игрок уже на другом сервере"
		)
	end
	return ok and not stolen
end

return Save
