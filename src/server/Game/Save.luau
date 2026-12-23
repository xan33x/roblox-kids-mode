--!strict
-- Сохранение профиля игрока в DataStore с блокировкой сессии.
-- Профиль — обычная таблица (Types.Profile); проверку и починку полей делает PlayerData.
--
-- Блокировка сессии: пока игрок на сервере, в записи лежит lock = { job, time }.
-- Другой сервер при входе ждёт, пока старый сохранит и снимет блокировку,
-- чтобы не загрузить устаревшие данные; брошенная блокировка (сервер упал) забирается.
--
-- Если DataStore недоступен (Studio без доступа к API, неопубликованное место, сбой Roblox),
-- load возвращает ok = false: игра идёт без сохранения, и старые данные не затираются.

local DataStoreService = game:GetService("DataStoreService")

local Save = {}

Save.VERSION = 1
local STORE_NAME = "CastForSeaMonsters_v1"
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
function Save.load(userId: number): (boolean, { [string]: any }?)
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
			if typeof(loaded) ~= "table" then
				return true, nil
			end
			local data = table.clone(loaded)
			data.lock = nil
			return true, data
		end
		task.wait(LOCK_WAITS[attempt])
	end
	return false, nil
end

-- Игрок вышел, пока загружались данные: снять блокировку, не трогая сам профиль. Иначе следующий
-- сервер ждал бы её двадцать секунд.
function Save.unlock(userId: number)
	local ds = getStore()
	if not ds then
		return
	end
	withRetries("Снятие блокировки " .. userId, function(): any
		return ds:UpdateAsync(keyFor(userId), function(old: any): any
			if typeof(old) ~= "table" or lockedByOther(old, os.time()) then
				return nil
			end
			local record: { [string]: any } = table.clone(old)
			record.lock = nil
			return record
		end)
	end)
end

-- release = true при выходе игрока и закрытии сервера: блокировка снимается.
-- Второе значение — true, если игрока уже забрал другой сервер: эти данные устарели, поверх новых
-- их не пишут. Просто сбой записи (false, false) временный: в следующий раз попробуем снова.
function Save.save(userId: number, profile: { [string]: any }, release: boolean): (boolean, boolean)
	local ds = getStore()
	if not ds then
		return false, false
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
	return ok and not stolen, stolen
end

return Save
