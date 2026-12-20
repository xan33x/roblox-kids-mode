--!strict
-- Ежедневные задания. Каждый день игроку достаются Config.Quests.PerDay заданий из пула;
-- выбор зависит только от игрока и дня по UTC, поэтому одинаков на всех серверах.
-- Прогресс считает только сервер: клиент получает готовую строку JSON в атрибуте Quests.
-- Награда выдаётся сразу при выполнении, кнопки «забрать» нет: так проще младшим детям.

local HttpService = game:GetService("HttpService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

type QuestState = Types.QuestState
type QuestTemplate = Types.QuestTemplate

local Quests = {}

local byId: { [string]: QuestTemplate } = {}
for _, template in Config.Quests.Pool do
	byId[template.id] = template
end

function Quests.today(): number
	return os.time() // 86400
end

-- Задания игрока на день: перемешивание пула генератором с зерном из id игрока и дня.
function Quests.pick(userId: number, day: number): { QuestTemplate }
	local ids: { string } = {}
	for _, template in Config.Quests.Pool do
		table.insert(ids, template.id)
	end
	table.sort(ids)
	local random = Random.new((userId % 1000003) * 100000 + day)
	for i = #ids, 2, -1 do
		local j = random:NextInteger(1, i)
		ids[i], ids[j] = ids[j], ids[i]
	end
	local picked: { QuestTemplate } = {}
	for i = 1, math.min(Config.Quests.PerDay, #ids) do
		table.insert(picked, byId[ids[i]])
	end
	return picked
end

function Quests.fresh(): QuestState
	return { day = Quests.today(), progress = {}, done = {} }
end

-- Сохранённое состояние за прошлый день заменяется новым.
function Quests.restore(saved: QuestState?): QuestState
	if saved and saved.day == Quests.today() then
		return saved
	end
	return Quests.fresh()
end

-- Возвращает true, если день сменился и задания обновились.
function Quests.rollover(state: QuestState): boolean
	local today = Quests.today()
	if state.day == today then
		return false
	end
	state.day = today
	state.progress = {}
	state.done = {}
	return true
end

-- Засчитывает событие kind (id задания) на amount. Возвращает выполненное этим событием
-- задание (или nil) и признак, изменился ли видимый прогресс.
function Quests.add(
	state: QuestState,
	userId: number,
	kind: string,
	amount: number
): (QuestTemplate?, boolean)
	for _, template in Quests.pick(userId, state.day) do
		if template.id == kind and not state.done[kind] then
			local before = math.floor(state.progress[kind] or 0)
			local now = math.min(template.goal, (state.progress[kind] or 0) + amount)
			state.progress[kind] = now
			if now >= template.goal then
				state.done[kind] = true
				return template, true
			end
			return nil, math.floor(now) ~= before
		end
	end
	return nil, false
end

-- Строка для клиента: список заданий дня с прогрессом.
function Quests.encode(state: QuestState, userId: number): string
	local list = {}
	for _, template in Quests.pick(userId, state.day) do
		table.insert(list, {
			icon = template.icon,
			text = template.text,
			goal = template.goal,
			progress = math.floor(state.progress[template.id] or 0),
			done = state.done[template.id] == true,
			reward = template.reward,
		})
	end
	return HttpService:JSONEncode(list)
end

return Quests
