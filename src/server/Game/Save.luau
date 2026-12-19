--!strict
-- Сохранение прогресса между заходами: монеты, уровень скорости и плюши на полках
-- вместе с цветом глазури. Тени, щит, резерв полок и плюш в руках не сохраняются.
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
	}
end

-- ok = false: данные получить не удалось, сохранять этому игроку нельзя.
-- ok = true и profile = nil: игрок заходит впервые.
function Save.load(userId: number): (boolean, PlayerProfile?)
	local ds = getStore()
	if not ds then
		return false, nil
	end
	local ok, raw = withRetries("Загрузка прогресса " .. userId, function(): any
		return ds:GetAsync(keyFor(userId))
	end)
	if not ok then
		return false, nil
	end
	return true, sanitize(raw)
end

function Save.save(userId: number, profile: PlayerProfile): boolean
	local ds = getStore()
	if not ds then
		return false
	end
	local ok = withRetries("Сохранение прогресса " .. userId, function(): any
		return ds:UpdateAsync(keyFor(userId), function()
			return profile
		end)
	end)
	return ok
end

return Save
