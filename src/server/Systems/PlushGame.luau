--!strict
-- Серверная система «Плюш-Похитители: танцуй или отдай».
-- Цикл: подбери плюша в зоне → принеси на свою базу → плюши на полках приносят монеты →
-- укради чужого → хозяин догнал вора → дуэль «повтори позу» решает, чей плюш.
-- Всё считается на сервере: клиент только просит купить скорость и присылает выбранные позы.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local Biomes = require(ReplicatedStorage.Shared.Biomes)
local GameFolder = script.Parent.Parent.Game
local World = require(GameFolder.World)
local Remotes = require(GameFolder.Remotes)
local Duel = require(GameFolder.Duel)
local FreezeRepeat = require(GameFolder.FreezeRepeat)
local Save = require(GameFolder.Save)
local Quests = require(GameFolder.Quests)
local PlushFx = require(GameFolder.PlushFx)
local Sneakers = require(GameFolder.Sneakers)
local PlushModel = require(GameFolder.PlushModel)
local GiftStorm = require(GameFolder.GiftStorm)

type PlayerState = Types.PlayerState
type ShelfEntry = Types.ShelfEntry
type Carrying = Types.Carrying
type ZoneInfo = Types.ZoneInfo

local create = World.create

local PlushGame = {}

local bases: { Types.BaseInfo } = {}
local zones: { ZoneInfo } = {}
local worldFolder: Folder = nil :: any
local states: { [Player]: PlayerState } = {}
local baseOwner: { [number]: Player } = {}
local wildCount: { [number]: number } = {}
local eventActive = false

-- Общие помощники ------------------------------------------------------------

local function toast(player: Player?, text: string, kind: string?)
	if player and player.Parent then
		Remotes.Toast:FireClient(player, text, kind or "info")
	end
end

-- Звук события у одного игрока (Config.Sounds.Events), с голосом плюша, если указан.
local function sfx(player: Player?, name: string, plushId: string?)
	if player and player.Parent then
		Remotes.Sfx:FireClient(player, name, plushId)
	end
end

local function humanoidOf(player: Player): Humanoid?
	local character = player.Character
	return if character then character:FindFirstChildOfClass("Humanoid") else nil
end

local function partOf(player: Player, name: string): BasePart?
	local character = player.Character
	local part = if character then character:FindFirstChild(name) else nil
	return if part and part:IsA("BasePart") then part else nil
end

local function applySpeed(state: PlayerState)
	local humanoid = humanoidOf(state.player)
	if not humanoid then
		return
	end
	if state.inDuel then
		humanoid.WalkSpeed = 0
		return
	end
	local speed = Config.walkSpeed(state.speedLevel)
	if os.clock() < state.boostUntil then
		speed += Config.Duel.WinnerBoostSpeed
	end
	humanoid.WalkSpeed = speed
end

local function setFrozen(state: PlayerState, frozen: boolean)
	state.inDuel = frozen
	local humanoid = humanoidOf(state.player)
	if humanoid then
		humanoid.JumpPower = if frozen then 0 else 50
		humanoid.JumpHeight = if frozen then 0 else 7.2
	end
	applySpeed(state)
end

local function plushCount(state: PlayerState): number
	local count = 0
	for _, entry in state.shelves do
		if not entry.ghostUntil then
			count += 1
		end
	end
	return count
end

local function syncStats(state: PlayerState)
	local player = state.player
	local coins = math.floor(state.coins)
	player:SetAttribute("Coins", coins)
	player:SetAttribute("SpeedLevel", state.speedLevel)
	player:SetAttribute(
		"SpeedCost",
		if state.speedLevel >= Config.Speed.MaxLevel then -1 else Config.speedCost(state.speedLevel)
	)
	state.coinsValue.Value = coins
	state.plushValue.Value = plushCount(state)
end

-- Ежедневные задания ----------------------------------------------------------

local function publishQuests(state: PlayerState)
	state.player:SetAttribute("Quests", Quests.encode(state.quests, state.player.UserId))
end

-- Засчитывает событие для заданий дня; при выполнении сразу даёт награду.
local function questEvent(state: PlayerState, kind: string, amount: number)
	local rolled = Quests.rollover(state.quests)
	local completed, changed = Quests.add(state.quests, state.player.UserId, kind, amount)
	if completed then
		state.coins += completed.reward
		syncStats(state)
		task.delay(1.6, sfx, state.player, "quest_done", nil)
		-- Чуть позже основной надписи («УКРАДЕНО!», «ПОБЕДА»), чтобы не перебить её.
		task.delay(
			1.6,
			toast,
			state.player,
			string.format("ЗАДАНИЕ ВЫПОЛНЕНО! +%d 💰", completed.reward),
			"big"
		)
	end
	if rolled or changed or completed then
		publishQuests(state)
	end
end

local function freeSlot(state: PlayerState): number?
	for slot = 1, Config.Base.SlotCount do
		if not state.shelves[slot] and not state.reserved[slot] then
			return slot
		end
	end
	return nil
end

-- Плюши ----------------------------------------------------------------------

-- Диаметр шара-основы. Модель плюша стоит на нижней точке шара, поэтому центр
-- шара ставим на радиус выше поверхности: так плюш стоит на полке и на земле, а не висит.
local PLUSH_SIZE = 2.6

local function restHeight(surface: BasePart): number
	return surface.Position.Y + surface.Size.Y / 2 + PLUSH_SIZE / 2
end

-- Атрибут Mode у готового плюша читает клиент (PlushAnimator) и выбирает по нему движения.
local function makePlushPart(plushId: string, variant: number, ghost: boolean): Part
	local plush = Config.PlushById[plushId]
	local rarity = Config.Rarities[plush.rarity]
	local part: Part = create("Part", {
		Name = "Plush_" .. plushId,
		Shape = Enum.PartType.Ball,
		Size = Vector3.new(PLUSH_SIZE, PLUSH_SIZE, PLUSH_SIZE),
		Color = rarity.color,
		Material = Enum.Material.Fabric,
		Anchored = true,
		CanCollide = false,
		Transparency = if ghost then 0.65 else 0,
	})
	local hasModel = PlushModel.attach(part, plushId, variant, ghost)
	PlushFx.attach(part, plushId, ghost)
	-- Тень приносит долю дохода без округления, как в incomeLoop, поэтому и подпись
	-- показывает дробь: «+0,5/с», а не «+0/с».
	local income = if ghost then plush.income * Config.Protection.GhostIncomeShare else plush.income
	local incomeText = if income == math.floor(income)
		then string.format("%d", income)
		else (string.gsub(string.format("%.1f", income), "%.", ","))
	local title = if ghost then plush.name .. " (тень)" else plush.name
	World.label(
		part,
		string.format("%s\n%s · +%s/с", title, rarity.name, incomeText),
		if hasModel then 3.9 else 3.2,
		rarity.color
	)
	return part
end

-- Полки стоят по кругу, плюши на них смотрят наружу, к гостям базы.
local function shelfCFrame(state: PlayerState, slot: number): CFrame
	local shelf = state.base.slots[slot]
	local position = Vector3.new(shelf.Position.X, restHeight(shelf), shelf.Position.Z)
	local outward = (position - state.base.pad.Position) * Vector3.new(1, 0, 1)
	return CFrame.lookAt(position, position + outward)
end

-- Поднять деталь над головой игрока: плюш или коробку-подарок.
local function holdOverHead(head: BasePart, part: BasePart)
	part.Massless = true
	part.CFrame = head.CFrame * CFrame.new(0, 2.8, 0)
	-- В мир плюш попадает закреплённым: так модель встаёт на шар, а не шар на модель.
	part.Anchored = true
	part.Parent = worldFolder
	create("WeldConstraint", { Part0 = head, Part1 = part, Parent = part })
	part.Anchored = false
end

-- Плюш над головой: вор или игрок, подобравший дикого плюша.
local function attachCarry(
	state: PlayerState,
	plushId: string,
	variant: number,
	from: Player?,
	fromSlot: number?
): boolean
	local head = partOf(state.player, "Head")
	if not head then
		return false
	end
	local part = makePlushPart(plushId, variant, false)
	part:SetAttribute("Mode", if from then "stolen" else "carried")
	holdOverHead(head, part)
	state.carrying = {
		plushId = plushId,
		variant = variant,
		part = part,
		from = from,
		fromSlot = fromSlot,
		immuneFrom = nil,
	}
	return true
end

local function clearCarry(state: PlayerState): Carrying?
	local carrying = state.carrying
	if not carrying then
		return nil
	end
	state.carrying = nil
	carrying.part:Destroy()
	return carrying
end

local function onStealPrompt(
	ownerState: PlayerState,
	slot: number,
	entry: ShelfEntry,
	thief: Player
)
	local thiefState = states[thief]
	local owner = ownerState.player
	if not thiefState or thief == owner or ownerState.shelves[slot] ~= entry then
		return
	end
	if FreezeRepeat.isRunning() then
		toast(
			thief,
			"Сейчас турнир «Замри-Повтори»! Кражи на паузе",
			"info"
		)
		return
	end
	if thiefState.carrying then
		toast(
			thief,
			"Руки заняты: сначала отнеси плюша на базу",
			"info"
		)
		return
	end
	if thiefState.inDuel or ownerState.inDuel then
		return
	end
	if os.clock() < ownerState.shieldUntil then
		toast(thief, "Эта база под щитом, загляни позже", "info")
		return
	end
	if not attachCarry(thiefState, entry.plushId, entry.variant, owner, slot) then
		return
	end
	ownerState.shelves[slot] = nil
	-- Полка ждёт плюша: хозяин не займёт её другим, пока вор не донёс или не вернул.
	ownerState.reserved[slot] = true
	entry.part:Destroy()
	syncStats(ownerState)
	toast(thief, "Беги на свою базу!", "info")
	sfx(thief, "steal", entry.plushId)
	sfx(owner, "alarm")
	toast(
		owner,
		thief.DisplayName .. " несёт твоего плюша! Догони вора!",
		"bad"
	)
end

local function placeOnShelf(state: PlayerState, slot: number, plushId: string, variant: number)
	local part = makePlushPart(plushId, variant, false)
	part:SetAttribute("Mode", "shelf")
	part.CFrame = shelfCFrame(state, slot)
	local prompt: ProximityPrompt = create("ProximityPrompt", {
		ActionText = "Украсть",
		ObjectText = Config.PlushById[plushId].name,
		HoldDuration = Config.Prompts.StealHoldSeconds,
		MaxActivationDistance = 8,
		RequiresLineOfSight = false,
	})
	-- Клиент хозяина прячет эту подсказку на своих плюшах.
	prompt:SetAttribute("OwnerUserId", state.player.UserId)
	prompt.Parent = part
	local entry: ShelfEntry =
		{ plushId = plushId, variant = variant, part = part, ghostUntil = nil }
	state.shelves[slot] = entry
	prompt.Triggered:Connect(function(thief: Player)
		onStealPrompt(state, slot, entry, thief)
	end)
	part.Parent = worldFolder
	syncStats(state)
end

local function placeGhost(state: PlayerState, slot: number, plushId: string, variant: number)
	local part = makePlushPart(plushId, variant, true)
	part:SetAttribute("Mode", "ghost")
	part.CFrame = shelfCFrame(state, slot)
	part.Parent = worldFolder
	state.shelves[slot] = {
		plushId = plushId,
		variant = variant,
		part = part,
		ghostUntil = os.clock() + Config.Protection.GhostSeconds,
	}
	syncStats(state)
end

local function returnToOwner(carrying: Carrying)
	local owner = carrying.from
	local ownerState = if owner then states[owner] else nil
	if not ownerState then
		return
	end
	local fromSlot = carrying.fromSlot
	if fromSlot then
		ownerState.reserved[fromSlot] = nil
	end
	local slot = if fromSlot and not ownerState.shelves[fromSlot]
		then fromSlot
		else freeSlot(ownerState)
	if slot then
		placeOnShelf(ownerState, slot, carrying.plushId, carrying.variant)
	else
		warn(
			"Плюш "
				.. carrying.plushId
				.. " некуда вернуть: у хозяина нет свободной полки"
		)
	end
end

-- Дикие плюши в зонах --------------------------------------------------------

-- Можно ли сейчас подобрать что-то в этой зоне: руки свободны и хватает скорости.
local function canPickUp(state: PlayerState, zc: Types.ZoneConfig): boolean
	if state.carrying then
		toast(
			state.player,
			"Руки заняты: сначала отнеси плюша на базу",
			"info"
		)
		return false
	end
	if state.speedLevel < zc.minSpeedLevel then
		toast(
			state.player,
			string.format(
				"Нужны кроссовки %d: прокачай их кнопкой слева",
				zc.minSpeedLevel
			),
			"info"
		)
		return false
	end
	return true
end

-- Розыгрыш плюша для зоны: сначала редкость по весам зоны (в шторм редкие чаще),
-- потом плюш этой редкости. В эксклюзивном биоме — только его животные.
-- Редкости, у которых в пуле нет плюшей, в розыгрыше не участвуют.
local function pickPlush(zone: ZoneInfo): string
	local zc = zone.config
	local empty: { [string]: { Types.Plush } } = {}
	local pool: { [string]: { Types.Plush } } = if zc.exclusive
		then Config.BiomePlushes[zone.index] or empty
		else Config.PlushesByRarity
	local total = 0
	local adjusted: { [string]: number } = {}
	for rarity, weight in zc.weights do
		local list = pool[rarity]
		if list and #list > 0 then
			local boost = if eventActive and Config.Rarities[rarity].order >= 3
				then Config.Event.RareBoost
				else 1
			adjusted[rarity] = weight * boost
			total += weight * boost
		end
	end
	local chosen: string? = nil
	local roll = math.random() * total
	for rarity, weight in adjusted do
		chosen = rarity
		roll -= weight
		if roll <= 0 then
			break
		end
	end
	local list = if chosen then pool[chosen] else Config.PlushesByRarity.common
	return list[math.random(#list)].id
end

local function spawnWild(zone: ZoneInfo)
	local zc = zone.config
	local plushId = pickPlush(zone)
	local variant = PlushModel.rollVariant(plushId)
	local part = makePlushPart(plushId, variant, false)
	part:SetAttribute("Mode", "wild")
	local half = zone.size / 2
	local position = Vector3.new(
		zone.center.X + (math.random() * 2 - 1) * (half.X - 4),
		zone.center.Y + half.Y + PLUSH_SIZE / 2,
		zone.center.Z + (math.random() * 2 - 1) * (half.Z - 4)
	)
	part.CFrame = CFrame.new(position) * CFrame.Angles(0, math.random() * 2 * math.pi, 0)
	local prompt: ProximityPrompt = create("ProximityPrompt", {
		ActionText = "Подобрать",
		ObjectText = Config.PlushById[plushId].name,
		HoldDuration = Config.Prompts.PickupHoldSeconds,
		MaxActivationDistance = 8,
		RequiresLineOfSight = false,
		Parent = part,
	})
	part.Parent = worldFolder
	wildCount[zone.index] += 1

	local gone = false
	local function remove()
		if not gone then
			gone = true
			wildCount[zone.index] -= 1
			part:Destroy()
		end
	end

	prompt.Triggered:Connect(function(player: Player)
		local state = states[player]
		if gone or not state or not canPickUp(state, zc) then
			return
		end
		if attachCarry(state, plushId, variant, nil, nil) then
			remove()
			toast(player, "Неси на свою базу!", "info")
			sfx(player, "pickup", plushId)
		end
	end)
	task.delay(Config.Wild.LifetimeSeconds, remove)
end

-- Подарко-шторм ---------------------------------------------------------------

-- Игрок подбирает коробку. Её несут как дикого плюша: from = nil, поэтому
-- догонялка и дуэль её не касаются, а украсть можно только с полки.
local function carryGift(player: Player, box: Part, zone: ZoneInfo): boolean
	local state = states[player]
	if not state or not canPickUp(state, zone.config) then
		return false
	end
	local head = partOf(player, "Head")
	if not head then
		return false
	end
	holdOverHead(head, box)
	state.carrying = {
		plushId = "",
		variant = 1,
		part = box,
		from = nil,
		fromSlot = nil,
		immuneFrom = nil,
		gift = true,
	}
	toast(player, "Неси подарок на базу!", "info")
	return true
end

-- Коробка открывается сразу на базе. Что внутри, решает только сервер.
local function openGift(state: PlayerState)
	local slot = freeSlot(state)
	local reward = GiftStorm.roll(slot ~= nil)
	local plushId = reward.plushId
	sfx(state.player, "gift_open", if plushId and slot then plushId else nil)
	if plushId and slot then
		placeOnShelf(state, slot, plushId, PlushModel.rollVariant(plushId))
		toast(state.player, "ПОДАРОК: " .. Config.PlushById[plushId].name .. "!", "big")
		return
	end
	state.coins += reward.coins
	syncStats(state)
	if reward.shelvesFull then
		toast(
			state.player,
			string.format("ПОДАРОК: +%d монет (полки заняты)", reward.coins),
			"big"
		)
	else
		toast(state.player, string.format("ПОДАРОК: +%d монет!", reward.coins), "big")
	end
end

-- Доставка на базу -----------------------------------------------------------

local function deliver(state: PlayerState)
	local carryingGift = state.carrying
	if carryingGift and carryingGift.gift then
		clearCarry(state)
		openGift(state)
		questEvent(state, "gift", 1)
		return
	end
	local slot = freeSlot(state)
	if not slot then
		if os.clock() - state.lastFullToast > 3 then
			state.lastFullToast = os.clock()
			toast(state.player, "Все полки заняты", "info")
		end
		return
	end
	local carrying = clearCarry(state)
	if not carrying then
		return
	end
	placeOnShelf(state, slot, carrying.plushId, carrying.variant)

	local plush = Config.PlushById[carrying.plushId]
	local victim = carrying.from
	local victimState = if victim then states[victim] else nil
	questEvent(state, if victimState then "steal" else "catch", 1)
	sfx(state.player, if victimState then "stolen_success" else "deliver", carrying.plushId)
	if victimState then
		toast(state.player, "УКРАДЕНО!", "big")
		local fromSlot = carrying.fromSlot
		if fromSlot then
			victimState.reserved[fromSlot] = nil
		end
		local ghostSlot = if fromSlot and not victimState.shelves[fromSlot]
			then fromSlot
			else freeSlot(victimState)
		if ghostSlot then
			placeGhost(victimState, ghostSlot, carrying.plushId, carrying.variant)
		end
		victimState.shieldUntil = os.clock() + Config.Protection.ShieldSeconds
		toast(
			victim,
			"Плюша унесли. Его тень 10 минут приносит половину монет, а база 3 минуты под щитом",
			"bad"
		)
	elseif Config.Rarities[plush.rarity].order >= 4 then
		toast(state.player, "ЛЕГЕНДАРКА!", "big")
	else
		toast(state.player, plush.name .. " на полке!", "good")
	end
end

-- Дуэль ----------------------------------------------------------------------

local function startDuel(ownerState: PlayerState, thiefState: PlayerState)
	setFrozen(ownerState, true)
	setFrozen(thiefState, true)
	local owner, thief = ownerState.player, thiefState.player
	Duel.start(owner, thief, function(winner: Player)
		setFrozen(ownerState, false)
		setFrozen(thiefState, false)
		questEvent(if winner == owner then ownerState else thiefState, "duel", 1)
		local carrying = thiefState.carrying
		if winner == owner then
			if carrying and carrying.from == owner then
				clearCarry(thiefState)
				returnToOwner(carrying)
			end
			toast(owner, "ПОВТОРИЛ! Плюш спасён", "big")
			sfx(owner, "duel_win")
			sfx(thief, "duel_lose")
			toast(thief, "Почти! Плюш вернулся к хозяину", "bad")
		else
			if carrying then
				carrying.immuneFrom = owner
			end
			thiefState.boostUntil = os.clock() + Config.Duel.WinnerBoostSeconds
			applySpeed(thiefState)
			task.delay(Config.Duel.WinnerBoostSeconds + 0.05, applySpeed, thiefState)
			toast(thief, "ПОВТОРИЛ! Беги на базу!", "big")
			sfx(thief, "duel_win")
			sfx(owner, "duel_lose")
			toast(owner, "Вор оказался ловчее и убегает!", "bad")
		end
	end)
end

local function checkCatches()
	if FreezeRepeat.isRunning() then
		return
	end
	for thief, thiefState in states do
		local carrying = thiefState.carrying
		local owner = if carrying then carrying.from else nil
		local ownerState = if owner then states[owner] else nil
		if carrying and owner and ownerState and carrying.immuneFrom ~= owner then
			if not thiefState.inDuel and not ownerState.inDuel then
				local thiefRoot = partOf(thief, "HumanoidRootPart")
				local ownerRoot = partOf(owner, "HumanoidRootPart")
				if
					thiefRoot
					and ownerRoot
					and (thiefRoot.Position - ownerRoot.Position).Magnitude
						<= Config.Duel.CatchDistance
				then
					startDuel(ownerState, thiefState)
				end
			end
		end
	end
end

-- Игроки ---------------------------------------------------------------------

local function onCharacter(state: PlayerState, character: Model)
	local humanoid = character:WaitForChild("Humanoid") :: Humanoid
	character:WaitForChild("HumanoidRootPart")
	task.defer(function()
		character:PivotTo(CFrame.new(state.base.pad.Position + Vector3.new(0, 4, 5)))
	end)
	state.inDuel = false
	applySpeed(state)
	task.spawn(function()
		-- Ступни R15 появляются чуть позже корня; у R6 их нет, тогда кроссовки на ногах.
		character:WaitForChild("LeftFoot", 3)
		if character.Parent then
			Sneakers.apply(character, state.speedLevel)
		end
	end)
	humanoid.Died:Connect(function()
		local carrying = clearCarry(state)
		if carrying and carrying.from then
			returnToOwner(carrying)
		end
	end)
end

-- Сохранение ------------------------------------------------------------------

local function snapshot(state: PlayerState): Types.PlayerProfile
	local shelves: { [string]: { id: string, variant: number } } = {}
	for slot, entry in state.shelves do
		if not entry.ghostUntil then
			shelves[tostring(slot)] = { id = entry.plushId, variant = entry.variant }
		end
	end
	return {
		version = Save.VERSION,
		coins = math.floor(state.coins),
		speedLevel = state.speedLevel,
		shelves = shelves,
		quests = state.quests,
	}
end

-- release = true при выходе игрока и закрытии сервера: снимает блокировку сессии.
local function saveState(state: PlayerState, release: boolean?)
	if state.saveEnabled then
		if
			not Save.save(state.player.UserId, snapshot(state), release == true)
			and release ~= true
		then
			-- Игрока забрал другой сервер: дальше отсюда не пишем, чтобы не затереть новые данные.
			state.saveEnabled = false
		end
	end
end

-- Возвращает true, если у игрока был сохранённый прогресс хотя бы с одним плюшем.
-- Плюши, которых больше нет в Config (например, переименованные), пропускаются.
local function restoreProfile(state: PlayerState, profile: Types.PlayerProfile?): boolean
	if not profile then
		return false
	end
	state.coins = profile.coins
	state.quests = Quests.restore(profile.quests)
	state.speedLevel = math.clamp(profile.speedLevel, 0, Config.Speed.MaxLevel)
	local restored = 0
	for key, entry in profile.shelves do
		local slot = tonumber(key)
		if slot and slot >= 1 and slot <= Config.Base.SlotCount and Config.PlushById[entry.id] then
			placeOnShelf(state, slot, entry.id, entry.variant)
			restored += 1
		end
	end
	syncStats(state)
	return restored > 0
end

local function onPlayerAdded(player: Player)
	local baseIndex: number? = nil
	for i = 1, #bases do
		if not baseOwner[i] then
			baseIndex = i
			break
		end
	end
	if not baseIndex then
		player:Kick("Сервер заполнен, попробуй другой")
		return
	end
	baseOwner[baseIndex] = player
	local base = bases[baseIndex]
	base.sign.Text = "База " .. player.DisplayName

	local saveOk, profile = Save.load(player.UserId)
	if not player.Parent then
		-- Ушёл, пока грузился прогресс.
		baseOwner[baseIndex] = nil
		base.sign.Text = "Свободная база"
		return
	end

	local leaderstats = create("Folder", { Name = "leaderstats", Parent = player })
	local state: PlayerState = {
		player = player,
		base = base,
		coins = 0,
		speedLevel = 0,
		shelves = {},
		reserved = {},
		carrying = nil,
		shieldUntil = 0,
		boostUntil = 0,
		inDuel = false,
		lastFullToast = 0,
		saveEnabled = saveOk,
		quests = Quests.fresh(),
		biomesSeen = {},
		lastBarrierToast = 0,
		coinsValue = create("IntValue", { Name = "Монеты", Parent = leaderstats }),
		plushValue = create("IntValue", { Name = "Плюши", Parent = leaderstats }),
	}
	states[player] = state
	if not restoreProfile(state, profile) then
		local starter = Config.Base.StarterPlush
		placeOnShelf(state, 1, starter, PlushModel.rollVariant(starter))
	end
	publishQuests(state)
	if not saveOk then
		toast(
			player,
			"Сохранение сейчас недоступно: прогресс этой игры не запишется",
			"bad"
		)
	end

	player.CharacterAdded:Connect(function(character: Model)
		onCharacter(state, character)
	end)
	local character = player.Character
	if character then
		task.spawn(onCharacter, state, character)
	end
end

local function onPlayerRemoving(player: Player)
	local state = states[player]
	if not state then
		return
	end
	states[player] = nil
	-- Снимок до того, как полки уберутся с карты; запись идёт в фоне.
	task.spawn(saveState, state, true)
	local carrying = clearCarry(state)
	if carrying and carrying.from then
		returnToOwner(carrying)
	end
	-- Плюши, которые несут с базы ушедшего игрока, остаются у тех, кто их несёт.
	for _, other in states do
		local otherCarrying = other.carrying
		if otherCarrying and otherCarrying.from == player then
			otherCarrying.from = nil
		end
	end
	for _, entry in state.shelves do
		entry.part:Destroy()
	end
	baseOwner[state.base.index] = nil
	state.base.sign.Text = "Свободная база"
end

local function onBuySpeed(player: Player)
	local state = states[player]
	if not state or state.speedLevel >= Config.Speed.MaxLevel then
		return
	end
	local cost = Config.speedCost(state.speedLevel)
	if state.coins < cost then
		toast(player, "Не хватает монет", "info")
		return
	end
	state.coins -= cost
	state.speedLevel += 1
	applySpeed(state)
	syncStats(state)
	toast(player, "👟 Кроссовки " .. state.speedLevel .. "!", "good")
	sfx(player, "sneakers")
	local character = player.Character
	if character then
		Sneakers.apply(character, state.speedLevel)
	end
	questEvent(state, "speed", 1)
end

-- Биомы ----------------------------------------------------------------------
-- Твёрдые стены барьеров делает клиент. Сервер раз в 0,5 с проверяет, где стоит
-- игрок: кто оказался за барьером без нужных кроссовок (чит, лаг, появление),
-- возвращается на 4 стада перед первым закрытым барьером.

local function checkBiomes()
	for player, state in states do
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if character and root and root:IsA("BasePart") and not state.inDuel then
			local z = root.Position.Z
			if Biomes.requiredLevelAt(z) > state.speedLevel then
				local barrierZ = Biomes.firstClosedBarrierZ(state.speedLevel)
				if barrierZ then
					local position = Vector3.new(root.Position.X, root.Position.Y, barrierZ - 4)
					character:PivotTo(CFrame.new(position) * root.CFrame.Rotation)
					if os.clock() - state.lastBarrierToast > 3 then
						state.lastBarrierToast = os.clock()
						sfx(player, "barrier")
						toast(
							player,
							string.format(
								"👟 Прокачай кроссовки до %d",
								Biomes.requiredLevelAt(barrierZ + 1)
							),
							"info"
						)
					end
				end
			else
				local zi = Biomes.zoneIndexAt(z)
				local zc = if zi then Config.Zones[zi] else nil
				if zi and zc and zc.minSpeedLevel > 0 and not state.biomesSeen[zi] then
					state.biomesSeen[zi] = true
					toast(player, "НОВЫЙ БИОМ! " .. zc.name, "big")
					sfx(player, "new_biome")
				end
			end
		end
	end
end

-- Шторм ----------------------------------------------------------------------

local function isStormTime(): boolean
	local event = Config.Event
	if RunService:IsStudio() and event.StudioTest.Enabled then
		return os.time() % event.StudioTest.CycleSeconds < event.StudioTest.ActiveSeconds
	end
	local now = os.date("!*t")
	if now.wday ~= event.WeekdayUTC then
		return false
	end
	local minutes = now.hour * 60 + now.min - event.StartHourUTC * 60
	return minutes >= 0 and minutes < event.DurationMinutes
end

local function rewardFreezeWinner(player: Player)
	local state = states[player]
	if state then
		state.coins += Config.Event.FreezeReward
		syncStats(state)
		sfx(player, "freeze_king")
		toast(
			player,
			string.format("КОРОЛЬ ПОЗЫ! +%d монет", Config.Event.FreezeReward),
			"big"
		)
	end
end

local function canPlayFreeze(player: Player): boolean
	local state = states[player]
	return state ~= nil and not state.inDuel
end

-- Циклы ----------------------------------------------------------------------

local function incomeLoop()
	while true do
		task.wait(1)
		local now = os.clock()
		for _, state in states do
			local income = 0
			for slot, entry in state.shelves do
				local plush = Config.PlushById[entry.plushId]
				local ghostUntil = entry.ghostUntil
				if ghostUntil then
					if now >= ghostUntil then
						entry.part:Destroy()
						state.shelves[slot] = nil
					else
						income += plush.income * Config.Protection.GhostIncomeShare
					end
				else
					income += plush.income
				end
			end
			state.coins += income
			syncStats(state)
			if income > 0 then
				questEvent(state, "coins", income)
			end
		end
	end
end

local function spawnLoop()
	while true do
		task.wait(
			Config.Wild.SpawnInterval / (if eventActive then Config.Event.SpawnMultiplier else 1)
		)
		local maxPerZone = Config.Wild.MaxPerZone * (if eventActive then 2 else 1)
		for _, zone in zones do
			if wildCount[zone.index] < maxPerZone then
				spawnWild(zone)
			end
		end
	end
end

local function stormLoop()
	local lastFreeze = 0
	while true do
		local active = isStormTime()
		-- В новогодний сезон шторм — Подарко-шторм; клиент берёт баннер из StormKind.
		local kind = if active and GiftStorm.isSeason() then "gift" else "plush"
		if ReplicatedStorage:GetAttribute("StormKind") ~= kind then
			ReplicatedStorage:SetAttribute("StormKind", kind)
		end
		if active ~= eventActive then
			eventActive = active
			ReplicatedStorage:SetAttribute("StormActive", active)
			for player in states do
				if active and kind == "gift" then
					toast(
						player,
						"ПОДАРКО-ШТОРМ! Лови подарки и неси на базу",
						"big"
					)
				elseif active then
					toast(
						player,
						"ПЛЮШ-ШТОРМ! Редкие плюши повсюду",
						"big"
					)
				else
					toast(
						player,
						"Шторм закончился. До следующей субботы!",
						"info"
					)
				end
			end
			-- Первый турнир — через 15 секунд после начала шторма.
			lastFreeze = os.clock() - Config.Event.FreezeEverySeconds + 15
		end
		if
			eventActive
			and not FreezeRepeat.isRunning()
			and os.clock() - lastFreeze >= Config.Event.FreezeEverySeconds
		then
			lastFreeze = os.clock()
			task.spawn(
				FreezeRepeat.run,
				canPlayFreeze,
				rewardFreezeWinner,
				if kind == "gift" then GiftStorm.pickFreezePose else nil
			)
		end
		task.wait(2)
	end
end

-- Запуск ---------------------------------------------------------------------

function PlushGame.start()
	bases, zones, worldFolder = World.build()
	for index in zones do
		wildCount[index] = 0
	end
	ReplicatedStorage:SetAttribute("StormActive", false)
	ReplicatedStorage:SetAttribute("StormKind", "plush")

	for _, base in bases do
		base.pad.Touched:Connect(function(hit: BasePart)
			local character = hit.Parent
			local player = if character and character:IsA("Model")
				then Players:GetPlayerFromCharacter(character)
				else nil
			local state = if player then states[player] else nil
			if state and state.base == base and state.carrying and not state.inDuel then
				deliver(state)
			end
		end)
	end

	Players.PlayerAdded:Connect(onPlayerAdded)
	Players.PlayerRemoving:Connect(onPlayerRemoving)
	for _, player in Players:GetPlayers() do
		task.spawn(onPlayerAdded, player)
	end
	Remotes.BuySpeed.OnServerEvent:Connect(onBuySpeed)

	local sinceCheck = 0
	RunService.Heartbeat:Connect(function(dt: number)
		sinceCheck += dt
		if sinceCheck >= 0.15 then
			sinceCheck = 0
			checkCatches()
		end
	end)

	task.spawn(incomeLoop)
	task.spawn(spawnLoop)
	task.spawn(function()
		while true do
			task.wait(0.5)
			checkBiomes()
		end
	end)
	task.spawn(stormLoop)

	-- Автосохранение раз в Config.AUTOSAVE_INTERVAL секунд и при закрытии сервера.
	task.spawn(function()
		while true do
			task.wait(Config.AUTOSAVE_INTERVAL)
			for _, state in states do
				task.spawn(saveState, state, false)
			end
		end
	end)
	game:BindToClose(function()
		local pending = 0
		for _, state in states do
			pending += 1
			task.spawn(function()
				saveState(state, true)
				pending -= 1
			end)
		end
		local deadline = os.clock() + 25
		while pending > 0 and os.clock() < deadline do
			task.wait(0.1)
		end
	end)

	task.spawn(GiftStorm.start, {
		folder = worldFolder,
		zones = zones,
		isStormActive = function(): boolean
			return eventActive
		end,
		tryCarry = carryGift,
	})
end

return PlushGame
