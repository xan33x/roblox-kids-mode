--!strict
-- Рыбалка: игрок зашёл за белую линию на пирсе → полоса, ждём тапа сколько угодно → бросок →
-- погружение → яйцо, иксы и вылупление. Саму катсцену рисует клиент (Controllers/Cast), персонаж
-- на это время закреплён там, где стоял. Клиент шлёт только «зашёл», «тап» (со своим временем),
-- «поймал подарок», «отмена» и «досмотрел»; тайминг, глубину, биом, удачу, подарки и рыбу считает
-- сервер.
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

-- Чем решился бросок: с большей удачей те же числа дают улов не хуже (Fishing.rollRarity).
type Draw = {
	uid: string,
	rarity: number,
	kind: number,
	size: number,
	mutation: string?,
	grown: boolean, -- на размер крупнее: способность удочки
	twin: boolean, -- и вторая такая же
}

type CastState = {
	id: number,
	stage: string, -- aim / dive
	barAt: number, -- когда на сервере стартует полоса
	phase: number,
	zone: number,
	first: boolean, -- первый улов в жизни
	luck: number, -- кубики и пойманные вниз подарки
	bonus: number, -- удача за коллекцию
	draw: Draw?,
	gifts: Types.GiftPlan,
	taken: { [string]: boolean }, -- какие уже пойманы
	diveAt: number, -- когда крючок ушёл под воду
	hookAt: number, -- раньше этого яйцо не зацепить: крючок ещё летит
	riseAt: number, -- когда яйцо пошло наверх
	doneAt: number, -- раньше этого катсцену не закончить
	character: Model,
	from: Vector3,
	timing: string,
	band: number, -- множитель денег за зону полосы
	streak: number, -- PERFECT подряд вместе с этим забросом
	cash: number, -- множитель денег удочки, которой забросил
	rod: number,
	skill: Types.RodSkill,
	fish: Types.CaughtFish?, -- кого поймал
	isNew: boolean, -- такой клетки в индексе не было
	newKind: boolean, -- и самого вида тоже
	haul: Types.HaulResult?, -- уже начисленный бонус
	name: string, -- чей заброс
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

local function oddsOf(state: CastState): number
	local fish = state.fish
	return if fish then Fishing.odds(fish.id, fish.size, fish.mutation) else 1
end

-- Деньги удочки за рыбу такой редкости: у медной простая рыба дороже (Config, ROD_SKILLS).
local function rodCash(state: CastState, rarityIndex: number): number
	return state.cash * (if rarityIndex <= 2 then state.skill.small or 1 else 1)
end

-- Рыба по удаче этого броска: сразу в профиль, чтобы выход из игры посреди катсцены её не съел.
-- Зовётся ещё раз на каждый подарок, пойманный по пути вниз: прежнюю рыбу заменяет новая.
local function settle(profile: Types.Profile, state: CastState)
	local draw = state.draw
	if not draw then
		return
	end
	local rarityIndex =
		Fishing.rollRarity(draw.rarity, state.luck, state.bonus, state.skill.monster)
	if state.first then
		rarityIndex = math.max(3, rarityIndex)
	end
	local info = Fishing.fishFor(state.zone, rarityIndex, draw.kind, FishModel.has)
	local sizeIndex = Fishing.rollSize(draw.size, state.luck, state.bonus)
	if draw.grown then
		sizeIndex = math.min(sizeIndex + 1, #Config.Sizes)
	end
	local sizeId = Config.Sizes[sizeIndex].id
	local caught: Types.CaughtFish = {
		uid = draw.uid,
		id = info.id,
		size = sizeId,
		mutation = draw.mutation,
		income = Fishing.income(info.id, sizeId, draw.mutation),
	}
	local look = Fishing.lookOf(draw.mutation)
	local before = state.fish
	if before and before.id ~= caught.id then
		-- Индекс прежней рыбы — как был до броска: её никто не видел.
		if state.isNew then
			local bits = bit32.replace(profile.dex[before.id] or 0, 0, look)
			profile.dex[before.id] = if bits == 0 then nil else bits
		end
		if state.newKind then
			profile.index[before.id] = nil
		end
	end
	if not before or before.id ~= caught.id then
		-- Новая клетка индекса — новый вид или знакомый вид в новом облике.
		local bits = profile.dex[caught.id] or 0
		state.isNew = bit32.extract(bits, look) == 0
		state.newKind = not profile.index[caught.id]
		profile.dex[caught.id] = bit32.replace(bits, 1, look)
		profile.index[caught.id] = true
	end
	state.fish = caught
	-- Над головой она появится, когда катсцена кончится (Systems/Carry ждёт атрибут Casting).
	profile.carry = caught
	profile.dueTwin = draw.twin or nil
	-- И деньги за неё: заплатит pay() или следующий вход (PlayerData).
	profile.due = math.floor(
		caught.income
			* Config.Haul.CashSeconds
			* rodCash(state, rarityIndex)
			* state.band
			* Fishing.streakMultiplier(state.streak)
	)
	-- Secret и Monster — объявление на весь сервер (раздел 3.4).
	state.shout = if rarityIndex >= 7
		then `{state.name} hatched a {string.upper(Config.Rarities[rarityIndex].name)} {info.name}!`
		else nil
end

-- Деньги за улов: один раз за заброс. Подарки, пойманные на подъёме, удвоят их потом (onGift).
local function pay(player: Player, state: CastState): Types.HaulResult?
	if state.stage ~= "dive" or state.haul then
		return state.haul
	end
	local profile = PlayerData.get(player)
	if not profile then
		return nil
	end
	local fish = state.fish
	if not fish then
		return nil
	end
	local H = Config.Haul
	local cast = state.band
	local streak = Fishing.streakMultiplier(state.streak)
	local mutation = Fishing.mutationById(fish.mutation)
	local rank = Config.RarityById[Config.FishById[fish.id].rarity]
	local rod = rodCash(state, table.find(Config.Rarities, rank) or 1)
	local rarity = rank.income
	local size = Fishing.sizeById(fish.size).income
	local look = if mutation then mutation.income else 1
	local haul: Types.HaulResult = {
		rarity = rarity,
		size = size,
		mutation = look,
		cast = cast,
		rod = rod,
		streak = streak,
		gifts = 1,
		total = rarity * size * look * cast * rod * streak,
		-- Редкость, размер и мутация уже внутри дохода рыбы.
		cash = math.max(1, math.floor(fish.income * H.CashSeconds * cast * rod * streak + 0.5)),
	}
	state.haul = haul
	-- Призрачный близнец: вторая такая же рыба сразу в рюкзак, если там есть место.
	if state.draw and state.draw.twin and #profile.bag < Config.Economy.Bag then
		local twin = table.clone(fish)
		twin.uid = HttpService:GenerateGUID(false)
		table.insert(profile.bag, twin)
		haul.twin = true
	end
	profile.money += haul.cash
	profile.due, profile.dueTwin = nil, nil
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
	local rod = Fishing.rod(state.rod)
	local skill = rod.skill
	local timing = Fishing.timing(Fishing.barPhase(state.phase + t, skill.meter))
	if first then
		timing = "perfect"
	end
	local before = streaks[player] or 0
	local streak = if timing == "perfect"
		then before + (skill.streak or 1)
		elseif skill.keepStreak then before
		else 0
	streaks[player] = streak
	player:SetAttribute("Streak", streak)
	state.timing, state.streak, state.cash = timing, streak, rod.cash
	state.band = Fishing.band(timing).cash
	local depth, zone =
		Fishing.dive(Fishing.depth(Fishing.power(profile.level, profile.xp)), chosen[player] or 0)
	-- Удачу решают кубики: свои у удочки и ещё один за точный тап.
	local kinds = Fishing.diceFor(state.rod, timing)
	-- Кубик за заказ торговца: встаёт первым, последним остаётся кубик за тап.
	local charm = table.remove(profile.charms, 1)
	if charm then
		table.insert(kinds, 1, charm)
	end
	local dice, luck = Fishing.rollDice(rng, kinds, skill.reroll)
	local bonus = Fishing.dexLuck(Fishing.dexCount(profile.dex))

	-- Подарок, пойманный по пути вниз, удвоит удачу, поэтому рыбу запоминаем вместе с её числами:
	-- тот же бросок пересчитается с новой удачей (settle) и станет таким же или лучше.
	state.zone, state.first = zone, first
	state.luck, state.bonus = luck, bonus
	state.draw = {
		uid = HttpService:GenerateGUID(false),
		rarity = rng:NextNumber(),
		kind = rng:NextNumber(),
		size = rng:NextNumber(),
		mutation = Fishing.rollMutation(rng, zone, skill.mutant),
		grown = rng:NextNumber() < (skill.bigger or 0),
		twin = rng:NextNumber() < (skill.twin or 0),
	}
	local newZone = zone > profile.bestZone
	profile.bestDepth = math.max(profile.bestDepth, depth)
	profile.bestZone = math.max(profile.bestZone, zone)
	settle(profile, state)
	PlayerData.changed(player)

	local diveTime, riseTime = Fishing.diveTime(zone), Fishing.riseTime(zone)
	state.gifts = Fishing.giftPlan(rng, zone, skill)
	local opening = Fishing.rollTime(dice) + C.WindUp + C.Flight
	state.diveAt = os.clock() + opening
	state.hookAt = state.diveAt + diveTime
	state.doneAt = state.hookAt + riseTime
	Remotes.CastResult:FireClient(player, state.id, {
		fish = state.fish,
		zone = zone,
		timing = timing,
		depth = depth,
		oneIn = oddsOf(state),
	}, {
		isNew = state.isNew,
		newZone = newZone,
		dice = dice,
		luck = luck,
		bonus = bonus,
		sure = first, -- первый улов в жизни — всегда Rare или лучше
		streak = streak,
		diveTime = diveTime,
		riseTime = riseTime,
		gifts = state.gifts,
	})
	local whole = opening + diveTime + riseTime + Config.Dive.HatchTime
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
		zone = 1,
		first = false,
		luck = 1,
		bonus = 1,
		draw = nil,
		gifts = {
			dive = { at = {}, times = {} },
			rise = { at = {}, times = {} },
			window = 1,
			auto = false,
		},
		rod = profile.equipped, -- сменить её посреди заброса нельзя
		skill = Fishing.rod(profile.equipped).skill,
		taken = {},
		diveAt = 0,
		hookAt = 0,
		riseAt = 0,
		doneAt = 0,
		character = character,
		from = root.Position,
		timing = "soft",
		band = 1,
		streak = 0,
		cash = 1,
		fish = nil,
		isNew = false,
		newKind = false,
		haul = nil,
		name = player.DisplayName,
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

-- Крючок схватил яйцо: с этой секунды известно, что внутри, и начинается подъём.
local function onHaul(player: Player, castId: any)
	local state = casts[player]
	if
		not state
		or state.id ~= castId
		or state.stage ~= "dive"
		or state.haul
		or os.clock() < state.hookAt - Config.Gifts.Slack
	then
		return
	end
	local haul = pay(player, state)
	if haul then
		state.riseAt = os.clock()
		Remotes.CastHaul:FireClient(player, state.id, haul, state.fish, {
			oneIn = oddsOf(state),
			isNew = state.isNew,
			luck = state.luck,
		})
	end
end

-- Подарок ×2: way — dive (удача) или rise (деньги), index — который по счёту. Поймать можно не раньше,
-- чем он долетел, и каждый только раз.
local function onGift(player: Player, castId: any, way: any, index: any)
	local state = casts[player]
	if not state or state.id ~= castId or state.stage ~= "dive" then
		return
	end
	if (way ~= "dive" and way ~= "rise") or typeof(index) ~= "number" then
		return
	end
	local plan = if way == "dive" then state.gifts.dive else state.gifts.rise
	local at, times = plan.at[index], plan.times[index]
	local haul = state.haul
	if not at or (way == "dive") ~= (haul == nil) then
		return
	end
	local G = Config.Gifts
	local from = if way == "dive" then state.diveAt else state.riseAt
	local key = way .. index
	if state.taken[key] or os.clock() < from + at - G.Early * state.gifts.window - G.Slack then
		return
	end
	local profile = PlayerData.get(player)
	if not profile then
		return
	end
	state.taken[key] = true
	if not haul then
		state.luck *= times
		settle(profile, state) -- сразу: выйдет из игры до крючка — лучшая рыба уже его
	else
		profile.money += haul.cash * (times - 1)
		haul.gifts *= times
		haul.total *= times
		haul.cash *= times
		PlayerData.changed(player)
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
	Remotes.CastGift.OnServerEvent:Connect(onGift)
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
