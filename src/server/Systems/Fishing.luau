--!strict
-- Рыбалка: игрок зашёл за белую линию на пирсе → катсцена заброса → скилл-тест у воды →
-- погружение → икринка и вылупление. Саму катсцену рисует клиент (Controllers/Cast), персонаж
-- на это время закреплён там, где стоял. Клиент шлёт только «зашёл», «тап» (со своим временем),
-- «отмена» и «досмотрел»; тайминг, глубину, биом, удачу и рыбу считает сервер.
-- Разделы 3.1–3.4 дизайн-документа и решения раздела 11 от 22.12.2026.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Types = require(ReplicatedStorage.Shared.Types)
local Remotes = require(script.Parent.Parent.Game.Remotes)
local Harbor = require(script.Parent.Harbor)
local PlayerData = require(script.Parent.PlayerData)

local FishingSystem = {}

local C = Config.Cast
local P = Config.Harbor.Pier
local FINISH_GRACE = 25 -- клиент не ответил столько секунд после конца катсцены — вернуть самим

type CastState = {
	id: number,
	stage: string, -- aim / dive
	barAt: number, -- когда на сервере стартует полоса
	phase: number,
	doneAt: number, -- раньше этого катсцену не закончить
	character: Model,
	from: Vector3,
	taps: number, -- рывков при вытаскивании
	pullFrom: number?, -- когда пришёл первый рывок
	timing: string,
	streak: number, -- PERFECT подряд вместе с этим забросом
	income: number, -- доход пойманной рыбы
	haul: Types.HaulResult?, -- уже начисленный бонус
	timedOut: boolean, -- не тапнул вовремя, сервер решил сам
	shout: string?, -- объявление на весь сервер, показать после вылупления
}

local casts: { [Player]: CastState } = {}
local cooldownUntil: { [Player]: number } = {}
local streaks: { [Player]: number } = {} -- PERFECT подряд за эту сессию
local chosen: { [Player]: number } = {} -- биом, в котором игрок хочет ловить; нет — самый глубокий
local nextId = 0
local rng = Random.new()

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

-- За белой линией: у воды на перекладине пирса. Запас — на задержку сети.
local function pastLine(position: Vector3): boolean
	local front = P.StemLength + P.BarWidth
	return math.abs(position.X) <= P.BarLength / 2 + 3
		and position.Z >= front - P.LineInset - 3
		and position.Z <= front + 4
		and position.Y >= 1
		and position.Y <= 14
end

-- Место, где игрок появится после катсцены: на пирсе за линией, ближе к своему аквариуму.
local function returnFrame(player: Player, from: Vector3): CFrame
	local x = from.X
	local info = Harbor.aquariumOf(player)
	if info then
		local home = info.spawn.Position.X
		x += math.clamp(home - x, -C.ReturnShift, C.ReturnShift)
	end
	local edge = P.BarLength / 2 - 4
	local at = Vector3.new(math.clamp(x, -edge, edge), from.Y, P.StemLength + 4)
	return CFrame.lookAt(at, at - Vector3.zAxis) -- лицом к берегу: нести улов домой
end

-- Бонус за вытаскивание: один раз за заброс. Не дотянул или вышел — считаем, что есть.
local function pay(player: Player, state: CastState): Types.HaulResult?
	if state.stage ~= "dive" or state.haul then
		return state.haul
	end
	local profile = PlayerData.get(player)
	if not profile then
		return nil
	end
	local H = Config.Haul
	local timing = H.Timing[state.timing] or 1
	local streak = Fishing.streakMultiplier(state.streak)
	-- Быстрее человека не тапают. Ограничиваем итог, а не каждый тап: после заминки сети
	-- честные тапы приходят пачкой.
	local pull = Fishing.pullStep(math.min(state.taps, 2 + H.TapRate * H.PullTime))
	local total = timing * streak * pull
	local haul: Types.HaulResult = {
		timing = timing,
		streak = streak,
		pull = pull,
		total = total,
		cash = math.max(1, math.floor(state.income * H.CashSeconds * total + 0.5)),
	}
	state.haul = haul
	profile.money += haul.cash
	profile.due = nil
	PlayerData.changed(player)
	return haul
end

-- Secret и Monster: весь сервер узнаёт один раз, даже если герой уже вышел.
local function announce(state: CastState)
	local text = state.shout
	if text then
		state.shout = nil
		for _, other in Players:GetPlayers() do
			PlayerData.toast(other, text, "big")
		end
	end
end

-- Конец катсцены: отпустить персонажа и поставить его на пирс.
local function release(player: Player, state: CastState)
	if casts[player] ~= state then
		return
	end
	pay(player, state)
	casts[player] = nil
	cooldownUntil[player] = os.clock() + C.Cooldown
	player:SetAttribute("CastPose", nil)
	local root = rootOf(player)
	if root and player.Character == state.character then
		state.character:PivotTo(
			returnFrame(player, state.from) * root.CFrame:ToObjectSpace(state.character:GetPivot())
		)
		root.Anchored = false
	end
	player:SetAttribute("Casting", nil)
	announce(state)
end

-- Первый в жизни заброс: всегда PERFECT и гарантированный Rare (раздел 5, первая сессия).
local function isFirstCatch(profile: Types.Profile): boolean
	return #profile.fish == 0 and next(profile.index) == nil
end

-- Скилл-тест пройден (или время вышло): считаем глубину и улов.
local function resolve(player: Player, state: CastState, t: number?)
	local profile = PlayerData.get(player)
	if casts[player] ~= state or state.stage ~= "aim" then
		return
	end
	if not profile then
		release(player, state)
		return
	end
	state.stage = "dive"
	state.timedOut = t == nil
	player:SetAttribute("CastPose", "reel")

	local first = isFirstCatch(profile)
	local timing = if t then Fishing.timing(Fishing.barPhase(state.phase + t)) else "normal"
	if first and (timing == "normal" or timing == "good") then
		timing = "perfect"
	end
	local streak = if timing == "perfect" or timing == "frame"
		then (streaks[player] or 0) + 1
		else 0
	streaks[player] = streak
	player:SetAttribute("Streak", streak)
	state.timing, state.streak = timing, streak
	local depth, zone =
		Fishing.dive(Fishing.depth(profile.strength, profile.equipped, timing), chosen[player] or 0)
	local luck = Fishing.rod(profile.equipped).luck
		* C.Luck[timing]
		* Fishing.dexLuck(Fishing.dexCount(profile.dex))

	local rarityIndex, probability
	if first then
		rarityIndex, probability = 3, Config.Rarities[3].weight / 100
	else
		rarityIndex, probability = Fishing.rollRarity(rng, luck)
	end
	local fishInfo = Fishing.fishFor(zone, rarityIndex, rng, FishModel.has)
	local sizeId = Config.Sizes[Fishing.rollSize(rng, luck)].id
	local mutationId = Fishing.rollMutation(rng, zone)
	local caught: Types.CaughtFish = {
		uid = HttpService:GenerateGUID(false),
		id = fishInfo.id,
		size = sizeId,
		mutation = mutationId,
		income = Fishing.income(fishInfo.id, sizeId, mutationId),
	}

	state.income = caught.income

	-- Новая клетка индекса — новый вид или знакомый вид в новом облике.
	local bits = profile.dex[fishInfo.id] or 0
	local look = Fishing.lookOf(mutationId)
	local isNew = bit32.extract(bits, look) == 0
	profile.dex[fishInfo.id] = bit32.replace(bits, 1, look)
	local newZone = zone > profile.bestZone
	profile.index[fishInfo.id] = true
	profile.bestDepth = math.max(profile.bestDepth, depth)
	profile.bestZone = math.max(profile.bestZone, zone)
	-- Улов сразу в профиле: выйдет из игры посреди катсцены — не потеряет.
	-- Над головой он появится, когда катсцена кончится (Systems/Carry ждёт атрибут Casting).
	profile.carry = caught
	-- И деньги за него, без икса рывка: заплатит pay() или следующий вход (PlayerData).
	profile.due = math.floor(
		caught.income
			* Config.Haul.CashSeconds
			* (Config.Haul.Timing[timing] or 1)
			* Fishing.streakMultiplier(streak)
	)
	PlayerData.changed(player)

	-- Secret и Monster — объявление на весь сервер (раздел 3.4).
	if rarityIndex >= 7 then
		state.shout = string.format(
			"%s hatched a %s %s!",
			player.DisplayName,
			string.upper(Config.Rarities[rarityIndex].name),
			fishInfo.name
		)
	end

	local diveTime = Fishing.diveTime(zone)
	state.doneAt = os.clock() + diveTime
	local result: Types.CatchResult = {
		fish = caught,
		zone = zone,
		timing = timing,
		depth = depth,
		oneIn = math.max(1, math.floor(1 / probability + 0.5)),
	}
	Remotes.CastResult:FireClient(player, state.id, result, {
		isNew = isNew,
		newZone = newZone,
		luck = luck,
		streak = streak,
		diveTime = diveTime,
	})
	task.delay(diveTime + Config.Dive.HatchTime + FINISH_GRACE, release, player, state)
end

local function onStart(player: Player)
	local now = os.clock()
	local root = rootOf(player)
	local character = player.Character
	if casts[player] or not root or not character or now < (cooldownUntil[player] or 0) then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local profile = PlayerData.get(player)
	if not profile or not humanoid or humanoid.Health <= 0 then
		return
	end
	if profile.carry then
		Remotes.CastCancel:FireClient(player, "carry")
		return
	end
	if not pastLine(root.Position) then
		Remotes.CastCancel:FireClient(player, "line")
		return
	end
	nextId += 1
	local state: CastState = {
		id = nextId,
		stage = "aim",
		barAt = now + C.WindUp + C.Flight,
		phase = rng:NextNumber(0, C.BarPeriod * 0.25), -- маркер стартует в нижней половине
		doneAt = 0,
		character = character,
		from = root.Position,
		taps = 0,
		pullFrom = nil,
		timing = "normal",
		streak = 0,
		income = 0,
		haul = nil,
		timedOut = false,
		shout = nil,
	}
	casts[player] = state
	player:SetAttribute("Casting", true)
	player:SetAttribute("CastPose", "hold")
	root.Anchored = true
	root.CFrame = CFrame.lookAt(root.Position, root.Position + Vector3.zAxis)
	Remotes.CastBegin:FireClient(player, state.id, state.phase)
	task.delay(C.WindUp + C.Flight + C.TapLimit, resolve, player, state, nil)
end

local function onTap(player: Player, castId: any, clientT: any)
	local state = casts[player]
	if not state or state.id ~= castId or state.stage ~= "aim" then
		return
	end
	local t = os.clock() - state.barAt
	if t < -C.TapTolerance then
		return -- полоса ещё не появилась
	end
	-- Время клиента точнее (без задержки сети), но только если оно правдоподобно. Полоса
	-- у клиента стартует позже на путь туда, тап приходит позже на путь обратно.
	if typeof(clientT) == "number" and clientT >= 0 then
		local late = t - clientT
		local ping = math.min(player:GetNetworkPing(), C.MaxPing)
		if late >= -C.TapTolerance and late <= C.TapTolerance + ping then
			t = clientT
		end
	end
	resolve(player, state, math.max(0, t))
end

-- Рывок: считаем тапы, пока идёт время на них. Сколько из них засчитать, решает pay().
local function onPull(player: Player, castId: any)
	local state = casts[player]
	local now = os.clock()
	if not state or state.id ~= castId or state.stage ~= "dive" or state.haul then
		return
	end
	if now < state.doneAt then
		return -- рыба ещё в глубине
	end
	local from = state.pullFrom or now
	state.pullFrom = from
	if now - from <= Config.Haul.PullTime + Config.Haul.Grace then
		state.taps += 1
	end
end

local function onHaul(player: Player, castId: any)
	local state = casts[player]
	if not state or state.id ~= castId or state.stage ~= "dive" or os.clock() < state.doneAt then
		return
	end
	local first = state.haul == nil
	local haul = pay(player, state)
	if haul and first then
		Remotes.CastHaul:FireClient(player, state.id, haul)
	end
end

local function onFinish(player: Player, castId: any)
	local state = casts[player]
	if not state or state.id ~= castId or state.stage ~= "dive" then
		return
	end
	task.delay(math.max(0, state.doneAt - os.clock()), release, player, state)
end

local function onCancel(player: Player, castId: any)
	local state = casts[player]
	if not state or state.id ~= castId then
		return
	end
	-- timedOut: CANCEL разминулся с концом времени на тап. Клиент катсцену уже закрыл и
	-- «досмотрел» не пришлёт, поэтому отпускаем сразу; улов остаётся у игрока.
	if state.stage == "aim" or state.timedOut then
		release(player, state)
	end
end

-- FISH HERE в индексе: ловить в уже открытом биоме помельче, чтобы добрать его страницу.
local function onChoose(player: Player, zone: any)
	local profile = PlayerData.get(player)
	if not profile or typeof(zone) ~= "number" or zone % 1 ~= 0 then
		return
	end
	if zone >= 1 and zone < profile.bestZone then
		chosen[player] = zone
	else
		chosen[player] = nil
	end
	player:SetAttribute("FishZone", chosen[player] or 0)
end

function FishingSystem.start()
	Remotes.ChooseZone.OnServerEvent:Connect(onChoose)
	Remotes.CastStart.OnServerEvent:Connect(onStart)
	Remotes.CastTap.OnServerEvent:Connect(onTap)
	Remotes.CastPull.OnServerEvent:Connect(onPull)
	Remotes.CastHaul.OnServerEvent:Connect(onHaul)
	Remotes.CastFinish.OnServerEvent:Connect(onFinish)
	Remotes.CastCancel.OnServerEvent:Connect(onCancel)
	local function watch(player: Player)
		-- Новый персонаж посреди катсцены: улов уже в профиле, просто забываем заброс.
		player.CharacterAdded:Connect(function()
			local state = casts[player]
			if state then
				pay(player, state)
				announce(state)
			end
			casts[player] = nil
			player:SetAttribute("Casting", nil)
			player:SetAttribute("CastPose", nil)
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		local state = casts[player]
		if state then
			announce(state)
		end
		casts[player] = nil
		chosen[player] = nil
		cooldownUntil[player] = nil
		streaks[player] = nil
	end)
end

return FishingSystem
