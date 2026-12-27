--!strict
-- Рыбалка: игрок зашёл за белую линию на пирсе → полоса, ждём тапа сколько угодно → бросок →
-- погружение → яйцо, иксы и вылупление. Саму катсцену рисует клиент (Controllers/Cast), персонаж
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
local Carry = require(script.Parent.Carry)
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
	hookAt: number, -- раньше этого яйцо не зацепить: крючок ещё летит
	doneAt: number, -- раньше этого катсцену не закончить
	character: Model,
	from: Vector3,
	timing: string,
	streak: number, -- PERFECT подряд вместе с этим забросом
	cash: number, -- множитель денег удочки, которой забросил
	fish: Types.CaughtFish?, -- кого поймал
	haul: Types.HaulResult?, -- уже начисленный бонус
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

-- Место, где игрок появится после катсцены: у своего аквариума, лицом ко входу. Рыбу над
-- головой остаётся занести внутрь.
local function returnFrame(player: Player, from: Vector3): CFrame
	local info = Harbor.aquariumOf(player)
	if not info then
		return CFrame.lookAt(from, from - Vector3.zAxis)
	end
	-- Высота над землёй та же, что была над настилом пирса.
	local tall = from.Y - P.DeckHeight
	local spot = info.spawn.Position
	local at = Vector3.new(spot.X, Config.Harbor.LandHeight + tall, spot.Z)
	return CFrame.lookAt(at, at + info.spawn.LookVector * Vector3.new(1, 0, 1))
end

-- Перед белой линией, спиной к морю: зашёл случайно и нажал CANCEL.
local function backFrame(from: Vector3): CFrame
	local line = P.StemLength + P.BarWidth - P.LineInset
	-- Не у самых перил: там фонари и тумбы ворот.
	local wide = P.StemWidth / 2 - 6
	local at = Vector3.new(math.clamp(from.X, -wide, wide), from.Y, line - 5)
	return CFrame.lookAt(at, at - Vector3.zAxis)
end

-- Деньги за улов: один раз за заброс. Все иксы уже известны, рывков и тапов тут нет.
local function pay(player: Player, state: CastState): Types.HaulResult?
	if state.stage ~= "dive" or state.haul then
		return state.haul
	end
	local profile, fish = PlayerData.get(player), state.fish
	if not profile or not fish then
		return nil
	end
	local H = Config.Haul
	local rod = state.cash
	local streak = Fishing.streakMultiplier(state.streak)
	local mutation = Fishing.mutationById(fish.mutation)
	local rarity = Config.RarityById[Config.FishById[fish.id].rarity].income
	local size = Fishing.sizeById(fish.size).income
	local look = if mutation then mutation.income else 1
	local haul: Types.HaulResult = {
		rarity = rarity,
		size = size,
		mutation = look,
		rod = rod,
		streak = streak,
		total = rarity * size * look * rod * streak,
		-- Редкость, размер и мутация уже внутри дохода рыбы.
		cash = math.max(1, math.floor(fish.income * H.CashSeconds * rod * streak + 0.5)),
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

-- Конец катсцены: отпустить персонажа. После улова он у своего аквариума, а если передумал
-- (cancelled) — на пирсе перед линией, лицом к берегу.
local function release(player: Player, state: CastState, cancelled: boolean?)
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
			(if cancelled then backFrame(state.from) else returnFrame(player, state.from))
				* root.CFrame:ToObjectSpace(state.character:GetPivot())
		)
		root.Anchored = false
	end
	player:SetAttribute("Casting", nil)
	announce(state)
end

local function fromSea(id: string): boolean
	local info = Config.FishById[id]
	return info == nil or info.zone ~= Config.KrakenZone.id
end

-- Первый в жизни заброс: всегда PERFECT и гарантированный Rare (раздел 5, первая сессия). Монстр,
-- отбитый у Кракена до первой рыбалки, не считается.
local function isFirstCatch(profile: Types.Profile): boolean
	for id in profile.index do
		if fromSea(id) then
			return false
		end
	end
	for _, fish in profile.fish do
		if fromSea(fish.id) then
			return false
		end
	end
	return true
end

-- Игрок тапнул: считаем глубину и улов.
local function resolve(player: Player, state: CastState, t: number)
	local profile = PlayerData.get(player)
	if casts[player] ~= state or state.stage ~= "aim" then
		return
	end
	if not profile then
		release(player, state)
		return
	end
	state.stage = "dive"
	player:SetAttribute("CastPose", "reel")

	local first = isFirstCatch(profile)
	local timing = Fishing.timing(Fishing.barPhase(state.phase + t))
	if first then
		timing = "perfect"
	end
	local streak = if timing == "perfect" then (streaks[player] or 0) + 1 else 0
	streaks[player] = streak
	player:SetAttribute("Streak", streak)
	local rod = Fishing.rod(profile.equipped)
	state.timing, state.streak, state.cash = timing, streak, rod.cash
	local depth, zone =
		Fishing.dive(Fishing.depth(Fishing.power(profile.level, profile.xp)), chosen[player] or 0)
	-- Удачу решают кубики: свои у удочки и ещё один за точный тап.
	local kinds = Fishing.diceFor(profile.equipped, timing)
	-- Кубик за заказ торговца: встаёт первым, последним остаётся кубик за тап.
	local charm = table.remove(profile.charms, 1)
	if charm then
		table.insert(kinds, 1, charm)
	end
	local dice, luck = Fishing.rollDice(rng, kinds)
	local bonus = Fishing.dexLuck(Fishing.dexCount(profile.dex))

	local rarityIndex, probability
	if first then
		rarityIndex, probability = 3, Config.Rarities[3].weight / 100
	else
		rarityIndex, probability = Fishing.rollRarity(rng, luck, bonus)
	end
	local fishInfo = Fishing.fishFor(zone, rarityIndex, rng, FishModel.has)
	local sizeId = Config.Sizes[Fishing.rollSize(rng, luck, bonus)].id
	local mutationId = Fishing.rollMutation(rng, zone)
	local caught: Types.CaughtFish = {
		uid = HttpService:GenerateGUID(false),
		id = fishInfo.id,
		size = sizeId,
		mutation = mutationId,
		income = Fishing.income(fishInfo.id, sizeId, mutationId),
	}

	state.fish = caught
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
	-- И деньги за него: заплатит pay() или следующий вход (PlayerData).
	profile.due = math.floor(
		caught.income * Config.Haul.CashSeconds * rod.cash * Fishing.streakMultiplier(streak)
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
	local riseTime = Fishing.riseTime(zone)
	local before = Fishing.rollTime(dice) + C.WindUp + C.Flight
	-- Палец на экране ускоряет спуск и подъём (Dive.Fast), поэтому раньше всего — так.
	state.hookAt = os.clock() + before + diveTime / Config.Dive.Fast
	state.doneAt = state.hookAt + riseTime / Config.Dive.Fast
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
		dice = dice,
		luck = luck,
		rare = if first then 1 else Fishing.rareChance(luck, bonus),
		streak = streak,
		diveTime = diveTime,
		riseTime = riseTime,
	})
	local whole = before + diveTime + riseTime + Config.Dive.HatchTime
	task.delay(whole + FINISH_GRACE, release, player, state, false)
end

local onStart: (player: Player) -> ()
function onStart(player: Player)
	local now = os.clock()
	local root = rootOf(player)
	local character = player.Character
	if casts[player] or not root or not character or now < (cooldownUntil[player] or 0) then
		return
	end
	if player:GetAttribute("Fighting") then
		return -- в бою с Кракеном: улов и его награда затёрли бы друг друга в руках
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local profile = PlayerData.get(player)
	if not profile or not humanoid or humanoid.Health <= 0 then
		return
	end
	if profile.carry then
		-- Пришёл ловить дальше с рыбой в руках: она уходит в рюкзак, удочка возвращается в руку.
		if Carry.stow(player) then
			task.delay(0.25, onStart, player)
		else
			Remotes.CastCancel:FireClient(player, "carry")
		end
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
		barAt = now + C.Ready,
		phase = rng:NextNumber(0, C.BarPeriod * 0.25), -- маркер стартует в нижней половине
		hookAt = 0,
		doneAt = 0,
		character = character,
		from = root.Position,
		timing = "good",
		streak = 0,
		cash = 1,
		fish = nil,
		haul = nil,
		shout = nil,
	}
	casts[player] = state
	player:SetAttribute("Casting", true)
	player:SetAttribute("CastPose", "hold")
	root.Anchored = true
	root.CFrame = CFrame.lookAt(root.Position, root.Position + Vector3.zAxis)
	Remotes.CastBegin:FireClient(player, state.id, state.phase)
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

local function onHaul(player: Player, castId: any)
	local state = casts[player]
	if not state or state.id ~= castId or state.stage ~= "dive" or os.clock() < state.hookAt then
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
	task.delay(math.max(0, state.doneAt - os.clock()), release, player, state, false)
end

local function onCancel(player: Player, castId: any)
	local state = casts[player]
	if not state or state.id ~= castId then
		return
	end
	if state.stage == "aim" then
		release(player, state, true)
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
