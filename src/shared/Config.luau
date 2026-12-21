--!strict
-- Настраиваемые игровые значения. ВНИМАНИЕ: модуль реплицируется клиентам,
-- секретов здесь нет, и сервер никогда не доверяет значениям, присланным клиентом.
-- Числа «Плюш-Похитителей» стартовые: их нужно подбирать по плейтестам.

local Types = require(script.Parent.Types)

-- Редкости. order — порядок от обычной к самой редкой.
local Rarities: { [string]: Types.Rarity } = {
	common = { name = "Обычный", color = Color3.fromRGB(205, 205, 205), order = 1 },
	rare = { name = "Редкий", color = Color3.fromRGB(80, 160, 255), order = 2 },
	epic = { name = "Эпический", color = Color3.fromRGB(170, 90, 255), order = 3 },
	legendary = { name = "Легендарный", color = Color3.fromRGB(255, 180, 40), order = 4 },
	mythic = { name = "Мифический", color = Color3.fromRGB(255, 70, 120), order = 5 },
}

-- Только оригинальные персонажи. income — монет в секунду на полке.
local Plushes: { Types.Plush } = {
	{
		id = "glazurka",
		name = "Мишка-Глазурька",
		rarity = "common",
		income = 1,
		glazes = {
			Color3.fromHex("FFF3E2"), -- ваниль
			Color3.fromHex("A8F0DA"), -- мята
			Color3.fromHex("CDB2FF"), -- сирень
		},
	},
	{ id = "nosok", name = "Носок-Бродяга", rarity = "common", income = 1 },
	{ id = "chainik", name = "Чайник-Топотун", rarity = "common", income = 2 },
	{ id = "keks", name = "Кекс-Ворчун", rarity = "common", income = 2 },
	{
		id = "podushka",
		name = "Подушка-Попрыгушка",
		rarity = "common",
		income = 2,
	},
	{ id = "hinkal", name = "Хинкаль-Ниндзя", rarity = "rare", income = 5 },
	{ id = "ogurchik", name = "Огурчик-Диджей", rarity = "rare", income = 5 },
	{ id = "tapok", name = "Тапок-Турбо", rarity = "rare", income = 6 },
	{ id = "yozhik", name = "Ёжик-Пончик", rarity = "rare", income = 6 },
	{ id = "baton", name = "Батон-Самурай", rarity = "epic", income = 14 },
	{ id = "kot", name = "Кот-Пылесос", rarity = "epic", income = 15 },
	{ id = "marmelad", name = "Мармелад-Космонавт", rarity = "epic", income = 16 },
	{ id = "syrnik", name = "Сырник с аурой", rarity = "legendary", income = 40 },
	{ id = "pingvin", name = "Пингвин-Вафля", rarity = "legendary", income = 45 },
	{ id = "drakon", name = "Дракон-Зефир", rarity = "mythic", income = 120 },

	-- Животные Снежной долины (биом 4, кроссовки 6)
	{
		id = "lisenok",
		name = "Лисёнок-Леденец",
		rarity = "rare",
		income = 7,
		biome = 4,
	},
	{
		id = "tyulen",
		name = "Тюлень-Пломбир",
		rarity = "epic",
		income = 17,
		biome = 4,
	},
	{
		id = "sovenok",
		name = "Совёнок-Снежок",
		rarity = "epic",
		income = 18,
		biome = 4,
	},
	{ id = "olen", name = "Олень-Пряник", rarity = "legendary", income = 50, biome = 4 },

	-- Животные Облачного острова (биом 5, кроссовки 8)
	{
		id = "kotenok",
		name = "Котёнок-Облачко",
		rarity = "epic",
		income = 19,
		biome = 5,
	},
	{
		id = "edinorozhek",
		name = "Единорожек-Сахарок",
		rarity = "legendary",
		income = 52,
		biome = 5,
	},
	{
		id = "pegasik",
		name = "Пегасик-Радуга",
		rarity = "legendary",
		income = 55,
		biome = 5,
	},
	{ id = "kit", name = "Кит-Звездочёт", rarity = "mythic", income = 140, biome = 5 },
}

-- Позы для дуэли и «Замри-Повтори». symbol — временная иконка вместо анимации.
local Poses: { Types.Pose } = {
	{ id = "star", name = "Звезда", symbol = "⭐" },
	{ id = "flamingo", name = "Фламинго", symbol = "🦩" },
	-- 🫖 (Unicode 13) шрифт Roblox не рисует, как и 🪙; пока ☕, позже — своя иконка.
	{ id = "teapot", name = "Чайник", symbol = "☕" },
	{ id = "robot", name = "Робот", symbol = "🤖" },
	-- Зимняя поза под новогодние подарки (идеи 19.12.2026): присесть, обнять коробку и выпрыгнуть.
	{ id = "gift", name = "Подарок", symbol = "🎁" },
}

-- Зоны: чем дальше, тем реже плюши и выше требуемая скорость.
local Zones: { Types.ZoneConfig } = {
	{
		name = "Двор",
		minSpeedLevel = 0,
		z = 80,
		depth = 50,
		weights = { common = 80, rare = 20 },
	},
	{
		name = "Парк",
		minSpeedLevel = 2,
		z = 145,
		depth = 50,
		weights = { common = 45, rare = 35, epic = 17, legendary = 3 },
	},
	{
		name = "Крыша",
		minSpeedLevel = 4,
		z = 210,
		depth = 50,
		weights = { rare = 40, epic = 35, legendary = 20, mythic = 5 },
	},
	{
		name = "Снежная долина",
		minSpeedLevel = 6,
		z = 275,
		depth = 50,
		weights = { rare = 50, epic = 38, legendary = 12 },
		exclusive = true,
	},
	{
		name = "Облачный остров",
		minSpeedLevel = 8,
		z = 340,
		depth = 50,
		weights = { epic = 50, legendary = 42, mythic = 8 },
		exclusive = true,
	},
}

local Speed = {
	Base = 16,
	PerLevel = 2,
	MaxLevel = 10,
	CostBase = 20,
	CostGrowth = 2,
}

local PlushById: { [string]: Types.Plush } = {}
-- Общий пул по редкости — для старых зон и подарков; животные биомов в него не входят.
local PlushesByRarity: { [string]: { Types.Plush } } = {}
-- Животные биомов: [номер зоны][редкость] = список.
local BiomePlushes: { [number]: { [string]: { Types.Plush } } } = {}
for _, plush in Plushes do
	PlushById[plush.id] = plush
	local biome = plush.biome
	local pool = if biome then BiomePlushes[biome] or {} else PlushesByRarity
	if biome then
		BiomePlushes[biome] = pool
	end
	local list = pool[plush.rarity] or {}
	table.insert(list, plush)
	pool[plush.rarity] = list
end

local PoseById: { [string]: Types.Pose } = {}
for _, pose in Poses do
	PoseById[pose.id] = pose
end

local function speedCost(level: number): number
	return math.floor(Speed.CostBase * Speed.CostGrowth ^ level)
end

local function walkSpeed(level: number): number
	return Speed.Base + Speed.PerLevel * level
end

-- Ежедневные задания: каждый день игроку достаются PerDay заданий из пула.
-- Выбор одинаков на всех серверах (зависит от игрока и дня по UTC).
-- Награда — только монеты за игру, без покупок. Текст короткий: главное — значок и счётчик.
local Quests = {
	PerDay = 3,
	Pool = {
		{ id = "catch", icon = "🧸", text = "Поймай плюшей", goal = 3, reward = 60 },
		{ id = "steal", icon = "🏃", text = "Укради плюша", goal = 1, reward = 80 },
		{ id = "duel", icon = "⚔️", text = "Выиграй дуэль", goal = 1, reward = 80 },
		{
			id = "speed",
			icon = "👟",
			text = "Прокачай кроссовки",
			goal = 1,
			reward = 40,
		},
		{ id = "coins", icon = "💰", text = "Набери монет", goal = 300, reward = 60 },
		{ id = "gift", icon = "🎁", text = "Открой подарки", goal = 2, reward = 60 },
	},
}

-- Звуки. id — rbxassetid загруженного звука; 0 — пока тишина.
-- Только оригинальные звуки или свободные звуки Roblox из Creator Store:
-- без чужой музыки, голосов и мемных звуков. Голос плюша звучит, когда его
-- подбирают и ставят на полку.
type SoundRef = { id: number, volume: number }
local Sounds: { Events: { [string]: SoundRef }, Voices: { [string]: number } } = {
	Events = {
		pickup = { id = 0, volume = 0.6 }, -- подобрал плюша
		deliver = { id = 0, volume = 0.7 }, -- поставил на полку
		steal = { id = 0, volume = 0.7 }, -- схватил чужого плюша
		alarm = { id = 0, volume = 0.6 }, -- у тебя крадут
		stolen_success = { id = 0, volume = 0.8 }, -- донёс украденного
		duel_win = { id = 0, volume = 0.8 },
		duel_lose = { id = 0, volume = 0.6 },
		gift_open = { id = 0, volume = 0.8 },
		quest_done = { id = 0, volume = 0.7 },
		sneakers = { id = 0, volume = 0.7 }, -- купил кроссовки
		new_biome = { id = 0, volume = 0.8 },
		barrier = { id = 0, volume = 0.5 }, -- упёрся в барьер
		freeze_king = { id = 0, volume = 0.8 },
	},
	Voices = {},
}
for _, plush in Plushes do
	Sounds.Voices[plush.id] = 0
end

return table.freeze({
	AUTOSAVE_INTERVAL = 60,
	Sounds = Sounds,
	Quests = Quests,

	Rarities = Rarities,
	Plushes = Plushes,
	PlushById = PlushById,
	PlushesByRarity = PlushesByRarity,
	BiomePlushes = BiomePlushes,
	Poses = Poses,
	PoseById = PoseById,
	Zones = Zones,
	Speed = Speed,
	speedCost = speedCost,
	walkSpeed = walkSpeed,

	Base = {
		Count = 8, -- баз на сервере = максимум игроков
		SlotCount = 8, -- полок на базе
		Spacing = 30,
		StarterPlush = "glazurka",
	},

	Wild = {
		MaxPerZone = 6,
		SpawnInterval = 6, -- секунд между волнами появления
		LifetimeSeconds = 90, -- непойманный плюш исчезает
	},

	-- Сколько секунд держать кнопку. На слабых телефонах при низкой частоте кадров
	-- долгое удержание может не доходить до конца (задача 5 в docs/zadachi.md).
	Prompts = {
		StealHoldSeconds = 0.8,
		PickupHoldSeconds = 0.3,
	},

	Duel = {
		CatchDistance = 8, -- хозяин ближе этого к вору → дуэль
		IntroSeconds = 1.5,
		PoseCount = 3,
		PoseWindow = 1.4, -- секунд на одну позу (3 позы ≈ 5 секунд)
		GapSeconds = 0.25,
		WinnerBoostSpeed = 10, -- ускорение вора после победы
		WinnerBoostSeconds = 5,
	},

	-- Мягкая защита для детей: украденный плюш не пропадает сразу.
	Protection = {
		ShieldSeconds = 180, -- база под щитом после кражи
		GhostSeconds = 600, -- тень-копия на полке
		GhostIncomeShare = 0.5, -- доля дохода тени
	},

	-- Субботний «Плюш-шторм» с турниром «Замри-Повтори».
	Event = {
		WeekdayUTC = 7, -- os.date: 1 = воскресенье, 7 = суббота
		StartHourUTC = 16,
		DurationMinutes = 20,
		SpawnMultiplier = 4,
		RareBoost = 3, -- множитель шанса для эпических и выше
		FreezeEverySeconds = 90,
		FreezeRounds = 5,
		FreezeWindow = 3,
		FreezeReward = 150,
		-- В Studio шторм идёт по кругу, чтобы его можно было проверить: 3 минуты из каждых 7.
		StudioTest = { Enabled = true, CycleSeconds = 420, ActiveSeconds = 180 },

		-- Новогодний «Подарко-шторм»: в эти даты (ММ-ДД по UTC) во время шторма в зонах
		-- появляются коробки-подарки. Подарки только за игру, купить их нельзя.
		GiftStorm = {
			From = "12-20",
			To = "01-10",
			StudioAlways = true, -- в Studio сезон включён всегда, чтобы шторм можно было проверить
			MaxBoxesPerZone = 2,
			BoxSpawnInterval = 10, -- секунд между волнами коробок
			BoxLifetimeSeconds = 90, -- неподобранная коробка исчезает
			Coins = { Min = 50, Max = 200 },
			-- Что внутри: шансы пропорциональны weight и показаны на табличке в лобби.
			-- Если выпал плюш, а свободной полки нет, игрок получает монеты.
			Contents = {
				{ kind = "coins", weight = 60 },
				{ kind = "plush", rarity = "common", weight = 30 },
				{ kind = "plush", rarity = "rare", weight = 10 },
			} :: { Types.GiftContent },
			GiftPoseWeight = 3, -- поза «Подарок» в турнире выпадает в 3 раза чаще любой другой
		},
	},
})
