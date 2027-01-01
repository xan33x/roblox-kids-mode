--!strict
-- Числа и справочники Cast For Sea Monsters. Источник — ideas/cast-for-sea-monsters-gdd.md.
-- Все числа стартовые, для балансировки. Текст внутри игры на английском:
-- Roblox сам переводит интерфейс на другие языки.

local Types = require(script.Parent.Types)

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Редкости внутри зоны (раздел 4.2). weight — вес при хорошей удаче, lift — как сильно удача
-- поднимает его дальше: вес × удача ^ lift. Удача от кубиков доходит до миллионов, а шансы растут плавно.
-- oneIn — настоящий шанс «1 из N» при удаче ×1 (30.12.2026): без удачи монстра почти не бывает, а с
-- удачей вес быстро дорастает до weight (Fishing.rarityWeights). girth — величина рыбы: каждая
-- ступень крупнее прошлой в 1,44 раза, Monster крупнее Common в 13.
local Rarities: { Types.Rarity } = {
	{
		id = "common",
		name = "Common",
		weight = 55,
		income = 1,
		lift = 0,
		oneIn = 1, -- всё, что осталось от остальных: считает Fishing
		girth = 1.5,
		color = rgb(200, 205, 215),
	},
	{
		id = "uncommon",
		name = "Uncommon",
		weight = 25,
		income = 2.5,
		lift = 0.04,
		oneIn = 4,
		girth = 2.16,
		color = rgb(110, 220, 120),
	},
	{
		id = "rare",
		name = "Rare",
		weight = 12,
		income = 6,
		lift = 0.14,
		oneIn = 25,
		girth = 3.1,
		color = rgb(80, 160, 255),
	},
	{
		id = "epic",
		name = "Epic",
		weight = 5,
		income = 15,
		lift = 0.17,
		oneIn = 1e3,
		girth = 4.5,
		color = rgb(170, 90, 255),
	},
	{
		id = "legendary",
		name = "Legendary",
		weight = 2.4,
		income = 40,
		lift = 0.2,
		oneIn = 5e4,
		girth = 6.5,
		color = rgb(255, 180, 40),
	},
	{
		id = "mythic",
		name = "Mythic",
		weight = 0.5,
		income = 120,
		lift = 0.23,
		oneIn = 1e7,
		girth = 9.4,
		color = rgb(255, 70, 120),
	},
	{
		id = "secret",
		name = "Secret",
		weight = 0.09,
		income = 500,
		lift = 0.26,
		oneIn = 1e9,
		girth = 13.5,
		color = rgb(40, 40, 40),
	},
	{
		id = "monster",
		name = "Monster",
		weight = 0.01,
		income = 2500,
		lift = 0.29,
		oneIn = 5e10,
		girth = 19.5,
		color = rgb(255, 40, 40),
	},
}

-- Биомы глубины (раздел 4.1). Заброс всегда в одну точку, а биом выбирает глубина погружения.
-- power — сила, с которой крючок достаёт до биома: ступени 25 / 45 / 65 / 100 / 200, как у арен
-- в Throw An Egg Into Space (25.12.2026). Между биомами глубина растёт по степени (Fishing.depth).
-- Пока всё это океан; ниже него появятся другие измерения (Config.BelowOcean — дразнилка).
local Zones: { Types.Zone } = {
	{
		id = "pier",
		name = "Sunny Shallows",
		power = 5,
		depth = 0,
		income = 1,
		water = rgb(60, 170, 220),
	},
	{
		id = "reef",
		name = "Coral Reef",
		power = 25,
		depth = 1e3,
		income = 20,
		water = rgb(40, 210, 200),
	},
	{
		id = "mangrove",
		name = "Kelp Jungle",
		power = 45,
		depth = 2.5e4,
		income = 400,
		water = rgb(90, 160, 90),
	},
	{
		id = "ocean",
		name = "Deep Blue",
		power = 65,
		depth = 5e5,
		income = 8e3,
		water = rgb(30, 80, 170),
	},
	{
		id = "frozen",
		name = "Frozen Trench",
		power = 100,
		depth = 1e7,
		income = 1.6e5,
		water = rgb(150, 210, 245),
	},
	{
		id = "volcanic",
		name = "Volcanic Rift",
		power = 200,
		depth = 2.5e8,
		income = 3.2e6,
		water = rgb(200, 70, 40),
	},
	{
		id = "atlantis",
		name = "Sunken City",
		power = 450,
		depth = 6.25e9,
		income = 6.4e7,
		water = rgb(44, 190, 168),
	},
}

-- 48 видов: по 8 на зону, в порядке редкостей Common → Monster (раздел 4.4).
local FISH_NAMES: { [string]: { string } } = {
	pier = {
		"Sardine",
		"Crab",
		"Pufferfish",
		"Seahorse",
		"Jellyfish",
		"Baby Shark",
		"Ghost Shrimp",
		"Dock Kraken",
	},
	reef = {
		"Clownfish",
		"Starfish",
		"Sea Turtle",
		"Lionfish",
		"Manta Ray",
		"Reef Dragon",
		"Rainbow Eel",
		"Coral Golem",
	},
	mangrove = {
		"Mudskipper",
		"Catfish",
		"Piranha",
		"Electric Eel",
		"Gator Gar",
		"Swamp Serpent",
		"Bog Hydra",
		"Mangrove Titan",
	},
	ocean = {
		"Tuna",
		"Flying Fish",
		"Swordfish",
		"Hammerhead",
		"Orca",
		"Sea Serpent",
		"Storm Whale",
		"Leviathan",
	},
	frozen = {
		"Ice Cod",
		"Penguin",
		"Walrus",
		"Narwhal",
		"Frost Shark",
		"Ice Kraken",
		"Aurora Whale",
		"Glacier Leviathan",
	},
	volcanic = {
		"Lava Eel",
		"Magma Crab",
		"Obsidian Ray",
		"Fire Angler",
		"Phoenix Fish",
		"Molten Megalodon",
		"Volcano Kraken",
		"Rift Titan",
	},
	atlantis = {
		"Marble Minnow",
		"Statue Seahorse",
		"Hippocampus",
		"Golden Dolphin",
		"Mosaic Whale",
		"Minotaur Shark",
		"Pegasus Seahorse",
		"Poseidon Colossus",
	},
}

-- Ещё по 9 видов на зону: 2 Common, 2 Uncommon, 2 Rare и по одному Epic, Legendary, Mythic.
-- Вид попадает в игру, когда появляется его модель (Shared/FishModel.has).
local MORE_RARITY = { 1, 1, 2, 2, 3, 3, 4, 5, 6 }
-- С Sunken City видов на зону 25 (решено 30.12.2026): по 5 Common и Uncommon, 4 Rare, по 3 Epic и
-- Legendary, по 2 Mythic и Secret, один Monster.
local WIDE_RARITY = { 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 4, 4, 5, 5, 6, 7 }
local MORE_NAMES: { [string]: { string } } = {
	pier = {
		"Anchovy",
		"Hermit Crab",
		"Flounder",
		"Sea Snail",
		"Octopus",
		"Stingray",
		"Parrotfish",
		"Golden Koi",
		"Treasure Clam",
	},
	reef = {
		"Damselfish",
		"Cleaner Shrimp",
		"Angelfish",
		"Sea Slug",
		"Moray Eel",
		"Triggerfish",
		"Cuttlefish",
		"Nautilus",
		"Crystal Octopus",
	},
	mangrove = {
		"Tadpole",
		"Perch",
		"Newt",
		"Crayfish",
		"Axolotl",
		"Snapping Turtle",
		"Archerfish",
		"Giant Frog",
		"Moss Crocodile",
	},
	ocean = {
		"Herring",
		"Mackerel",
		"Squid",
		"Barracuda",
		"Sunfish",
		"Dolphin",
		"Mako Shark",
		"Blue Whale",
		"Thunder Manta",
	},
	frozen = {
		"Krill",
		"Arctic Char",
		"Snow Crab",
		"Seal Pup",
		"Beluga",
		"Sea Otter",
		"Ice Angler",
		"Crystal Seahorse",
		"Yeti Crab",
	},
	volcanic = {
		"Ember Guppy",
		"Ash Shrimp",
		"Coal Urchin",
		"Cinder Snail",
		"Lava Turtle",
		"Salamander",
		"Blaze Barracuda",
		"Obsidian Octopus",
		"Inferno Dragon",
	},
	atlantis = {
		"Column Crab",
		"Mosaic Guppy",
		"Coin Fish",
		"Temple Shrimp",
		"Amphora Eel",
		"Harp Fish",
		"Scroll Ray",
		"Laurel Koi",
		"Gladiator Crab",
		"Bronze Turtle",
		"Medusa Jelly",
		"Clockwork Crab",
		"Siren Fish",
		"Triton Guard",
		"Sphinx Ray",
		"Royal Hydra",
		"Oracle Octopus",
	},
}

local Fish: { Types.Fish } = {}
for _, zone in Zones do
	for i, name in FISH_NAMES[zone.id] do
		local id = string.lower((string.gsub(name, "%s+", "_")))
		table.insert(Fish, { id = id, name = name, zone = zone.id, rarity = Rarities[i].id })
	end
	local more = MORE_NAMES[zone.id]
	local ranks = if #more > #MORE_RARITY then WIDE_RARITY else MORE_RARITY
	for i, name in more do
		local id = string.lower((string.gsub(name, "%s+", "_")))
		local rarity = Rarities[ranks[i]].id
		table.insert(Fish, { id = id, name = name, zone = zone.id, rarity = rarity })
	end
end

-- Монстры Кракена (раздел 4.4): только в награду за победу над ним, в море их нет. «Биом» у них
-- свой, в списке Zones его нет: у него нет ни глубины, ни дохода, доход считает KrakenFight.
local KrakenZone: Types.Zone = {
	id = "kraken",
	name = "Kraken's Lair",
	power = 0,
	depth = 0,
	income = 1,
	water = rgb(158, 44, 96),
}
local KRAKEN_NAMES: { [string]: { { string } } } = {
	rare = {
		{ "blobfish", "Grumpy Blobfish" },
		{ "kissy_batfish", "Kissy Batfish" },
		{ "knight_isopod", "Knight Isopod" },
	},
	epic = {
		{ "gulper", "Gulper Eel" },
		{ "rattlebones", "Rattlebones" },
		{ "mimic_chest", "Mimic Chest" },
		{ "vampire_squid", "Vampire Squid" },
	},
	legendary = {
		{ "demon_fish", "Demon Fish" },
		{ "ghost_captain", "Ghost Captain" },
		{ "twin_shark", "Twin Shark" },
		{ "cyclops_urchin", "Cyclops Urchin" },
	},
	mythic = { { "baby_kraken", "Baby Kraken" }, { "shipwreck_turtle", "Shipwreck Turtle" } },
	secret = { { "abyss_angel", "Abyss Angel" } },
	monster = { { "kraken_queen", "Kraken Queen" } },
}
for _, rarity in Rarities do
	for _, one in KRAKEN_NAMES[rarity.id] or {} do
		table.insert(Fish, { id = one[1], name = one[2], zone = KrakenZone.id, rarity = rarity.id })
	end
end

-- Размер внутри вида: scale — во сколько раз рыба крупнее обычной, видно везде.
local Sizes: { Types.Size } = {
	{ id = "normal", name = "Normal", weight = 78, income = 1, scale = 1 },
	{ id = "big", name = "Big", weight = 13, income = 2, scale = 1.35 },
	{ id = "huge", name = "Huge", weight = 6, income = 5, scale = 1.75 },
	{ id = "giant", name = "Giant", weight = 2.4, income = 10, scale = 2.25 },
	{ id = "colossal", name = "Colossal", weight = 0.52, income = 25, scale = 2.9 },
	{ id = "titanic", name = "Titanic", weight = 0.08, income = 60, scale = 3.7 },
}

-- Мутации от частой к редкой: облик любого вида. Вид × облик — одна клетка индекса.
-- Порядок не менять и в середину не вставлять: по номеру хранится индекс игрока.
local Mutations: { Types.Mutation } = {
	{ id = "silver", name = "Silver", oneIn = 25, income = 2, color = rgb(196, 210, 228) },
	{ id = "gold", name = "Gold", oneIn = 50, income = 3, color = rgb(255, 196, 40) },
	{ id = "frost", name = "Frost", oneIn = 80, income = 4, color = rgb(140, 216, 255) },
	{ id = "ember", name = "Fiery", oneIn = 120, income = 5, color = rgb(255, 112, 40) },
	{ id = "toxic", name = "Toxic", oneIn = 180, income = 6, color = rgb(120, 232, 60) },
	{ id = "diamond", name = "Diamond", oneIn = 250, income = 8, color = rgb(96, 224, 255) },
	{ id = "shadow", name = "Shadow", oneIn = 500, income = 12, color = rgb(92, 78, 130) },
	{ id = "rainbow", name = "Rainbow", oneIn = 1000, income = 20, color = rgb(255, 96, 190) },
	{ id = "galaxy", name = "Galaxy", oneIn = 2500, income = 35, color = rgb(140, 92, 255) },
	-- Только в тёмной глубине: с биома Deep Blue.
	{
		id = "abyssal",
		name = "Abyssal",
		oneIn = 5000,
		income = 50,
		minZone = 4,
		color = rgb(54, 96, 190),
	},
}

-- Коллекция: каждые Step новых клеток индекса дают навсегда +Luck к удаче.
local Index = { Step = 10, Luck = 0.02 }

-- Раскладка гавани (раздел 3.8). Берег вдоль z = 0, океан в сторону +z, уровень воды y = 0.
local Harbor = {
	WaterLevel = 0,
	LandHeight = 1.5, -- высота берега над водой
	ShoreZ = -2, -- кромка воды на пляже (замерено в Studio): здесь накатывает прибой
	PlayArea = { minX = -142, maxX = 142, minZ = -150, maxZ = 112 },
	-- Щиты «мины» на дне у границы (client/Controllers/SeaEdge); риф перед ними расчищен.
	MineSigns = { x = { -72, -40, -14, 12, 38, 74 }, z = 107 },
	-- Пирс: одна широкая площадка прямо от пляжа. BarLength — ширина у воды, BarWidth — глубина
	-- передней части, где идёт белая линия.
	Pier = {
		StemWidth = 36,
		StemLength = 14,
		StemStart = -4,
		BarLength = 36,
		BarWidth = 12,
		DeckHeight = 2.5,
		-- Белая линия: зашёл за неё — началась катсцена заброса (Controllers/Cast).
		-- От кромки до линии: треть пирса за ней, две трети остаются для прогулок (27.12.2026).
		LineInset = 10,
	},
	-- Пять широких аквариумов полукругом, входом к пирсу. Их же число — игроков на сервере.
	Aquarium = {
		Count = 5,
		ArcRadius = 120, -- до середины бака; передняя стена — в 101 студе от центра гавани
		-- Углы от оси +x по часовой стрелке в сторону суши. Шаг 34° — между баками проход.
		AnglesDeg = { 22, 56, 90, 124, 158 },
		Size = Vector3.new(52, 20, 38), -- широкий и невысокий: рыб видно, не задирая камеру
		WaterFill = 0.78, -- вода налита на столько высоты стекла
		-- Картинки воды и стекла (art/harbor/textures). Пусто — вместо картинки градиент или ничего.
		Textures = {
			Glass = "rbxassetid://80474074265291", -- aquarium_glass.png: разводы и пузырьки на стекле
			Caustics = "rbxassetid://71250478770099", -- caustics.png: блики на песке и рябь
			Foam = "rbxassetid://121894995637580", -- foam_line.png: пена у стенок
			Bubble = "rbxassetid://94665391104274", -- bubble.png: пузырёк
		},
		DoorWidth = 8,
		DoorHeight = 10,
		-- Где тренировка: вбок от входа и вперёд от стены. Круг белой линии — Training.Ring.
		TrainSide = 17,
		TrainAhead = 12,
		LikeSide = 10, -- стойка с сердцем: влево от входа и вперёд от стены
		LikeAhead = 6,
		ReturnAhead = 19, -- после катсцены игрок стоит на столько студов перед входом
	},
	-- Табло лидеров: справа, если смотреть на море; лицом к середине гавани.
	Board = { X = -37, Z = -25 },
	-- Место заброса одно на всех: середина перекладины у воды. LandZ — куда падает крючок.
	Cast = { X = 0, LandZ = 72 },
	-- «Голубая дыра»: провал в дне ровно там, куда падает крючок. Внутри виден первый биом, а
	-- пловца наверх выносит течение (client/Controllers/Depths).
	BlueHole = { X = 0, Z = 74, Radius = 22, Floor = -78 },
	-- Залив: белые скалы по бокам уходят в море и заворачивают вправо, за поворотом вода кончается.
	Bay = { minX = -280, maxX = 520, maxZ = 470 },
	-- Стеклянные ворота Кракена в полу между пирсом и аквариумами.
	Kraken = { X = 0, Z = -57, Radius = 15 },
}

-- Заброс (раздел 3.1): зашёл за линию → кубики из кармана → тап → замах → полёт прямо в воду.
-- Маркер ходит по полосе вверх-вниз; высота 0..1 в момент тапа — оценка.
local Cast = {
	-- Секунд до того, как побежит маркер: рыбак достаёт удочку и кубики из кармана (client/PocketDice),
	-- полоса появляется на 0,1 секунды раньше.
	Ready = 1.3,
	WindUp = 1.3, -- замах после тапа: шаг, удочка за спину
	Flight = 1.8, -- бросок и полёт крючка до самой воды, без остановки
	BarPeriod = 2.8, -- секунд на полный ход маркера вверх и вниз
	-- Шесть зон снизу вверх (30.12.2026): чем выше поймал, тем лучше бросок. to — где зона кончается;
	-- die — лишний кубик удачи на этот бросок; cash — множитель денег за улов. Глубину даёт сила.
	-- Как зона выглядит и чем отзывается на поплавке и воде — client/BandFx.
	Bands = {
		{ id = "soft", to = 0.22, cash = 1 },
		{ id = "good", to = 0.44, cash = 1.1 },
		{ id = "great", to = 0.62, cash = 1.1, die = "gray" },
		{ id = "super", to = 0.76, cash = 1.25, die = "gray" },
		{ id = "epic", to = 0.88, cash = 1.25, die = "gold" },
		{ id = "perfect", to = 1, cash = 1.5, die = "gold" },
	} :: { Types.CastBand },
	TapTolerance = 0.35, -- насколько время тапа у клиента может отличаться от сервера
	MaxPing = 0.6, -- сверх этого прощаем задержку сети, но не больше стольких секунд
	Cooldown = 0.6,
}

-- День и ночь (client/Controllers/DayNight): полный круг в секундах и с какой его доли начинает
-- новый сервер. Ночь — примерно треть круга.
local Day = {
	Length = 1200,
	Start = 0.12,
}

-- Погружение: DiveMin секунд и ещё DivePerZone за каждый биом. Скорость сама: рывок в начале и всё
-- медленнее ко дну; наверх — почти ровно, но быстрее (Fishing.rush, 30.12.2026).
local Dive = {
	-- С 30.12.2026 вниз дольше — есть на что смотреть, а наверх с яйцом намного быстрее.
	DiveMin = 6,
	DivePerZone = 0.9,
	-- Обратно наверх с яйцом — сквозь те же биомы (client/ClimbScene).
	RiseMin = 3.8,
	RisePerZone = 0.35,
	-- Каждый биом делится на три секции: начало, середина и конец (Fishing.sectionFor). Мелководье
	-- считаем с этой глубины, последний биом — пока глубина не вырастет в SectionLast раз.
	SectionFrom = 4,
	SectionLast = 7.36, -- Затонувший город — до силы 605, где начнётся следующий биом
	-- Во сколько раз быстрее в начале, чем в конце: чем глубже достаёт игрок, тем резче рывок.
	RushMin = 5,
	RushPerZone = 1.6,
	RiseRush = 0.9, -- наверх: во столько раз быстрее в начале, сверх обычного
	HatchTime = 22, -- поклёвка, рывок у пирса и вылупление (client/HaulScene), не дольше
}

-- Подарки ×2 (30.12.2026): по пути вниз и вверх летят навстречу крючку, их ловят тапом вовремя.
-- Пойманный вниз удваивает удачу, пойманный вверх — деньги за улов. Время — секунд от начала пути.
local Gifts = {
	-- С 31.12.2026 подарки выключены целиком: владелец будет их переделывать. Вернуть — поставить true.
	On = false,
	Times = 2, -- во сколько раз больше за каждый
	Fly = 1.25, -- секунд подарок летит к крючку: всё это время кольцо сжимается
	Early = 0.24, -- поймать можно на столько раньше…
	Late = 0.24, -- …и позже встречи
	Lock = 0.4, -- ткнул раньше времени — столько секунд тапы не считаются
	-- Gap — между подарками, Tail — столько до конца пути подарков уже нет.
	Dive = { First = 1.75, Tail = 1.75, Most = 4, Gap = 1.3 },
	Rise = { First = 1.35, Tail = 0.45, Most = 3, Gap = 0.95 },
	Slack = 0.6, -- насколько часы сервера могут отстать от сцены игрока
}

-- Вытаскивание рыбы (раздел 3.4): тапы тянут её к пирсу. Рыба сразу приносит
-- деньги: доход × CashSeconds × деньги удочки × серия × подарки.
local Haul = {
	-- Удочка сама тянет яйцо наверх, и иксы считаются по одному, пока оно поднимается
	-- (client/ClimbScene). У пирса остаётся короткий финал.
	PierTime = 1.7, -- секунд яйцо подтягивают к пирсу до прыжка из воды
	ChipGap = 0.36, -- иксы на подъёме не чаще: яйцо меняет цвет не больше трёх раз в секунду
	-- У яйца Кракена (client/KrakenPrize) всё на месте, без подъёма.
	RarityStep = 0.36, -- на каждую ступень редкости: чаще трёх раз в секунду яйцо цвет не меняет
	ChipStep = 0.55, -- на каждый следующий икс
	-- Серия: PERFECT подряд. Каждый следующий добавляет StreakStep.
	StreakStep = 0.25,
	StreakMax = 3,
	CashSeconds = 13, -- за сколько секунд дохода рыбы платим сразу, до иксов броска и подарков
	KrakenCash = 25, -- то же за яйцо Кракена: там подарков нет
}

-- Удочки (раздел 4.5): 14 тиров, цена первой 0, дальше ×11 за тир. Деталей и прокачки нет:
-- все статы даёт новая удочка. dice — кубики удачи, cash — множитель денег за улов, xp — во
-- сколько раз больше опыта за предмет на тренировке. Глубину удочка сама не даёт (25.12.2026).
local ROD_NAMES = {
	"Bamboo Rod",
	"Driftwood Rod",
	"Copper Rod",
	"Coral Rod",
	"Tide Rod",
	"Storm Rod",
	"Frost Rod",
	"Magma Rod",
	"Phantom Rod",
	"Abyss Rod",
	"Kraken Rod",
	"Poseidon Rod",
	"Relic Rod",
	"Atlantis Rod",
}
-- У каждой удочки своя способность (решено 30.12.2026), работает та, что в руке. Поэтому и старую
-- удочку иногда хочется взять снова. Поля читают Shared/Fishing и Systems/Fishing.
local ROD_SKILLS: { Types.RodSkill } = {
	{ name = "SLOW METER", text = "The meter moves slower", meter = 1.35 },
	{ name = "EASY GIFTS", text = "Gifts are easier to catch", window = 1.6 },
	{ name = "PENNY FISH", text = "Common and Uncommon pay ×2", small = 2 },
	{ name = "BIG BITE", text = "15% chance to grow one size", bigger = 0.15 },
	{ name = "HIGH TIDE", text = "+1 CASH gift on the way up", riseGifts = 1 },
	{ name = "LIGHTNING", text = "Your worst die rolls again", reroll = true },
	{ name = "FROZEN STREAK", text = "Miss PERFECT, keep the streak", keepStreak = true },
	{ name = "HOT STREAK", text = "Your streak grows ×2 faster", streak = 2 },
	{ name = "GHOST TWIN", text = "10% chance to catch 2 fish", twin = 0.1 },
	{ name = "MUTANT MAGNET", text = "Mutations ×2 more often", mutant = 2 },
	{ name = "MONSTER CALL", text = "×1.5 more Secrets and Monsters", monster = 1.5 },
	{ name = "SEA KING", text = "The first LUCK gift is ×3", first = 3 },
	{ name = "CLOCKWORK", text = "+1 LUCK gift on the way down", diveGifts = 1 },
	{ name = "ROYAL GIFTS", text = "Every gift is ×3", times = 3 },
}
-- Кубики удачи (23.12.2026): удочка бросает их перед забросом, выпавшие числа перемножаются.
-- Грани честные, у каждой шанс 1 из 6. Числа вырезаны на моделях (art/harbor/dice.py), порядок
-- граней тот же: меняешь числа — пересобери модели.
local Dice = {
	Kinds = {
		gray = { name = "Gray", faces = { 1, 2, 3, 4, 5, 6 }, color = rgb(196, 204, 218) },
		gold = { name = "Gold", faces = { 2, 4, 6, 8, 10, 12 }, color = rgb(255, 200, 48) },
		rainbow = {
			name = "Rainbow",
			faces = { 5, 10, 15, 20, 25, 30 },
			color = rgb(255, 110, 220),
		},
		royal = {
			name = "Royal",
			faces = { 10, 20, 30, 40, 50, 60 },
			color = rgb(70, 240, 200),
		},
	} :: { [string]: { name: string, faces: { number }, color: Color3 } },
	Toss = 0.5, -- секунд вылетают и крутятся
	Step = 0.3, -- на каждый следующий кубик: его число успевает влиться в общее
	Strike = 0.8, -- молния бьёт в худший кубик, и он падает ещё раз
	Sum = 0.9, -- сложились в общую удачу
	-- Комбо: одинаковые числа на кубиках (вид кубика не важен). Считается самая большая группа:
	-- сколько одинаковых → во сколько раз больше удача.
	Combo = {
		[2] = { name = "PAIR!", times = 2 },
		[3] = { name = "TRIPLE!", times = 5 },
		[4] = { name = "QUAD!!", times = 10 },
		[5] = { name = "FIVE OF A KIND!!", times = 25 },
		[6] = { name = "UNREAL SIX!!!", times = 100 },
	} :: { [number]: { name: string, times: number } },
	ComboShow = 1.1, -- секунд на показ комбо
	SizeLift = 0.1, -- крупный размер: вес × удача ^ SizeLift
}
local ROD_DICE = {
	{ "gray" },
	{ "gray", "gray" },
	{ "gray", "gray", "gray" },
	{ "gray", "gray", "gold" },
	{ "gray", "gold", "gold" },
	{ "gold", "gold", "gold" },
	{ "gold", "gold", "rainbow" },
	{ "gold", "rainbow", "rainbow" },
	{ "rainbow", "rainbow", "rainbow" },
	{ "gold", "rainbow", "rainbow", "rainbow" },
	{ "rainbow", "rainbow", "rainbow", "rainbow" },
	{ "rainbow", "rainbow", "rainbow", "rainbow", "rainbow" },
	{ "rainbow", "rainbow", "rainbow", "rainbow", "royal" },
	{ "rainbow", "rainbow", "rainbow", "royal", "royal" },
}
local ROD_XP = { 1, 1.5, 2, 2.5, 3, 3.5, 4, 5, 7, 10, 14, 17, 21, 26 }
local ROD_CASH = { 1, 1.25, 1.5, 2, 2.5, 3, 3.5, 4, 5, 6, 8, 10, 13, 16 }
local Rods = {}
for tier, name in ROD_NAMES do
	table.insert(Rods, {
		tier = tier,
		name = name,
		price = if tier == 1 then 0 else 150 * 11 ^ (tier - 2),
		cash = ROD_CASH[tier],
		dice = ROD_DICE[tier],
		xp = ROD_XP[tier],
		skill = ROD_SKILLS[tier],
	})
end

-- Тренировка «Вытащи со дна» (раздел 3.6). Место у аквариума улучшают за деньги: этапы идут
-- по порядку, внутри этапа — грейды. price — цена грейда, gain — опыт за предмет (его умножает удочка).
-- Новый этап добавляется сюда же: вид места рисует Systems/Training (STAGE_BUILDERS по id).
local Training = {
	-- Игрок тянет удочкой сам, нажимать ничего не нужно (23.12.2026).
	PullInterval = 1,
	Ring = 4, -- радиус круга перед ведром: зашёл — тренировка началась
	Ahead = 9.5, -- от середины ведра до середины круга: леска от удочки как раз достаёт до воды
	Reach = 18, -- с какого расстояния от круга ещё можно купить улучшение
	-- Следующее место, на которое уже хватает денег, стоит сбоку вплотную, уменьшенное: ведро, пруд,
	-- разлом. Дальше или ближе к игроку его срезал бы край экрана.
	NextScale = { 0.55, 0.36, 0.36, 0.36 },
	NextGap = 0.9,
	Step = 3.5, -- отошёл от своего места у ведра дальше — тренировка кончилась
	-- Опыт идёт с каждого рывка: эта доля делится на рывки, остальное — за сам предмет (27.12.2026).
	TugShare = 0.5,
	-- Кружок-ускорение. Поймал подряд — ×2, ×3, ×4; пропустил — снова с ×2.
	Streak = { 2, 3, 4 },
	BoostFirst = { 5, 8 }, -- через сколько секунд первый кружок
	BoostEvery = { 8, 14 }, -- …и следующий, когда прошлый кончился
	BoostShow = 5, -- сколько секунд кружок ждёт нажатия
	BoostTime = 6, -- сколько секунд действует
	-- Общий «2X TRAIN»: опыт вдвое у всего сервера, бесплатно.
	Rush = {
		First = 300, -- через сколько секунд после старта сервера
		Every = { 600, 900 }, -- от конца до следующего
		Time = 120, -- сколько длится
		Soon = 60, -- за сколько секунд появляется отсчёт
	},
	-- Редкий мешок с деньгами вместо обычного предмета: доход за MoneyBagSeconds секунд, не меньше MoneyBagMin.
	-- Рывков до предмета на каждом этапе (ведро, пруд, разлом, фонтан). Шкала полная — предмет вылетает
	-- и даёт опыт. До отмены тапов было 5, 7 и 9.
	TugsPerItem = { 3, 4, 6, 6 },
	MoneyBagChance = 1 / 40,
	MoneyBagSeconds = 30,
	MoneyBagMin = 25,
	Stages = {
		{
			id = "bucket",
			name = "Bucket",
			items = { "Old Boot", "Banana Peel", "Tin Can" }, -- запас, если у грейда нет своих
			grades = {
				{
					name = "Wooden Bucket",
					items = { "Old Boot", "Banana Peel", "Tin Can", "Fish Bone", "Rubber Duck" },
					price = 0,
					gain = 50,
					color = Color3.fromRGB(160, 110, 65),
				},
				{
					name = "Tin Bucket",
					items = {
						"Worn Sneaker",
						"Soda Bottle",
						"Flip-Flop",
						"Broken Sunglasses",
						"Seaweed Clump",
					},
					price = 100,
					gain = 250,
					color = Color3.fromRGB(150, 160, 170),
				},
				{
					name = "Copper Bucket",
					items = {
						"Torn Suitcase",
						"Car Tire",
						"Rusty Teapot",
						"Traffic Cone",
						"Old Phone",
					},
					price = 900,
					gain = 1200,
					color = Color3.fromRGB(205, 120, 70),
				},
				{
					name = "Golden Bucket",
					items = {
						"Message in a Bottle",
						"Old Compass",
						"Captain Hat",
						"Toy Sailboat",
						"Rusty Anchor",
					},
					price = 7000,
					gain = 3000,
					color = Color3.fromRGB(255, 200, 50),
				},
				{
					name = "Diamond Bucket",
					items = { "Pearl Clam", "Ship Wheel", "Diving Helmet", "Treasure Chest" },
					price = 45000,
					gain = 9000,
					color = Color3.fromRGB(120, 230, 255),
				},
			},
		},
		{
			id = "pond",
			name = "Pond",
			items = { "Tire", "Barrel", "Old Bike", "Treasure Box" },
			grades = {
				{
					name = "Muddy Pond",
					price = 300000,
					gain = 3e4,
					color = Color3.fromRGB(110, 140, 80),
				},
				{
					name = "Clear Pond",
					price = 2500000,
					gain = 7e4,
					color = Color3.fromRGB(60, 170, 230),
				},
				{
					name = "Glowing Pond",
					price = 20000000,
					gain = 1.3e5,
					color = Color3.fromRGB(90, 255, 190),
				},
				{
					name = "Crystal Pond",
					price = 170000000,
					gain = 3.5e5,
					color = Color3.fromRGB(200, 150, 255),
				},
			},
		},
		{
			id = "rift",
			name = "Rift",
			items = { "Boat Anchor", "Ship Wheel", "Sunken Statue", "Ship Cannon" },
			grades = {
				{
					name = "Crack",
					price = 1.5e9,
					gain = 8.5e5,
					color = Color3.fromRGB(255, 140, 60),
				},
				{
					name = "Deep Rift",
					price = 1.4e10,
					gain = 2e6,
					color = Color3.fromRGB(255, 70, 70),
				},
				{
					name = "Abyss Rift",
					price = 1.3e11,
					gain = 5.3e6,
					color = Color3.fromRGB(190, 60, 255),
				},
				{
					name = "Void Rift",
					price = 1.2e12,
					gain = 1.4e7,
					color = Color3.fromRGB(60, 255, 255),
				},
			},
		},
		{ -- Sunken City (30.12.2026)
			id = "fountain",
			name = "Fountain",
			items = {
				"Golden Amphora",
				"Marble Bust",
				"Bronze Shield",
				"Ancient Gear",
				"King's Crown",
			},
			grades = {
				{
					name = "Stone Fountain",
					price = 1.1e13,
					gain = 2.8e7,
					color = Color3.fromRGB(150, 205, 160),
				},
				{
					name = "Marble Fountain",
					price = 1e14,
					gain = 5.5e7,
					color = Color3.fromRGB(120, 240, 230),
				},
				{
					name = "Golden Fountain",
					price = 9e14,
					gain = 1.1e8,
					color = Color3.fromRGB(255, 205, 70),
				},
				{
					name = "Poseidon Fountain",
					price = 8e15,
					gain = 2.2e8,
					color = Color3.fromRGB(64, 255, 190),
				},
			},
		},
	},
}

-- Сила (25.12.2026, как в Throw An Egg Into Space): предмет даёт опыт, полная шкала — новый уровень,
-- уровень — всегда +PerLevel силы. Опыта до следующего уровня нужно First × уровень ^ Curve.
-- Кривая подобрана расчётом: уровень примерно за минуту тренировки на месте по карману.
local Power = {
	PerLevel = 5,
	-- Игрок видит уровни мельче (27.12.2026): один такой делится на Steps частей, каждая — новый
	-- уровень на экране и своя доля силы. В сохранении остаются крупные: Fishing.rank и Fishing.power.
	Steps = 5,
	First = 120,
	Curve = 4.3,
	StartDepth = 20, -- глубина на первом уровне, метров
}

local Economy = {
	StartMoney = 0,
	BaseIncome = 1, -- $/сек у Common Причала
	SellSeconds = 30, -- продажа рыбы = её доход за 30 секунд
	Slots = 12, -- мест в аквариуме
	Bag = 60, -- мест для остальных рыб (кнопка FISHES)
	OfflineMaxSeconds = 8 * 3600,
	OfflineShare = 0.5,
}

-- Мировая таблица лидеров (Systems/Leaderboard): первый тот, чей аквариум приносит больше в секунду.
local Leaderboard = {
	Store = "CastForSeaMonsters_top_income_v1", -- новое имя — таблица начнётся с нуля
	Rows = 10, -- строк на табло
	Depth = 100, -- до какого места игрок видит свой номер
	Tick = 2, -- секунд между проверками своих игроков
	Tell = 6, -- секунд между сообщениями другим серверам
	Refresh = 40, -- секунд между чтением и записью хранилища
}

-- Заказы торговца у киоска: принеси такую рыбу — получи деньги или кубик на один заброс.
local Orders = {
	Slots = 3,
	Refill = 120, -- секунд до нового заказа на месте выполненного или пропущенного
	CharmsMost = 9, -- сколько кубиков можно накопить
	-- Редкости по порядку Rarities: как часто заказывают и за сколько средних уловов биома платят.
	Weights = { 30, 34, 24, 10, 2 },
	Worth = { 3, 5, 9, 18, 40 },
	CatchWorth = 300, -- средний улов биома, если доход его Common — $1 в секунду
	BigChance = 0.25, -- нужен размер Big или крупнее
	BigWorth = 2.2,
	MutantChance = 0.12, -- нужна любая мутация, только у Common и Uncommon
	MutantWorth = 3,
	DieChance = 0.35, -- вместо денег — кубик: за Rare и реже радужный, иначе золотой
	OldZoneChance = 0.3, -- заказ из биома помельче, а не из самого глубокого
}

-- Лайки аквариумам: один игрок ставит одному аквариуму один лайк в день.
local Likes = {
	RewardSeconds = 60, -- тому, кто поставил, — его доход за столько секунд…
	RewardMin = 50, -- …но не меньше
	Range = 11, -- с какого расстояния до сердца
}

-- Кракен (раздел 3.7, 25.12.2026): когда вылезает, бой гарпуном и награда. Время, удары и награды
-- ведёт Systems/Kraken по правилам KrakenFight, что он делает — Controllers/Kraken, бой на экране —
-- Controllers/KrakenFight.
local Kraken = {
	First = 120, -- первый прорыв через столько секунд после старта сервера
	Period = 300, -- от ухода до следующего прорыва
	Rise = 2.4, -- вылезает из люка: нападать ещё нельзя
	Wait = 45, -- сколько ждёт, пока на него нападут
	Leave = 5, -- никто не победил: просто погружается
	Flee = 8, -- побеждён: мечется, прячет руки и уходит в водоворот
	Close = 4.8, -- потом лепестки люка сходятся по кругу и садится замок (client/KrakenWater)

	Reach = 38, -- ближе этого до середины люка — кнопка ATTACK
	-- Боец стоит там же, где нажал её, только не ближе и не дальше: у щупалец и за обломками.
	Stand = { 20.5, 28 },
	Length = 154, -- бой с первого нападения не длиннее, потом Кракен уходит сам
	LastJoin = 8, -- за столько секунд до конца присоединиться уже нельзя
	Health = 140, -- здоровья на каждого бойца: втроём его втрое больше
	IdleRounds = 3, -- столько залпов подряд без единого тапа — бойца отпускаем

	-- Круги в такт, как в osu: кольцо сжимается до круга, в этот миг и надо тапнуть.
	Approach = 1.15, -- сколько секунд сжимается кольцо
	CirclesFirst = 3, -- кругов в первом залпе, дальше на один больше…
	CirclesMost = 5, -- …но не больше этого
	GapFirst = 0.8, -- секунд между кругами в первом залпе…
	GapStep = 0.05, -- …с каждым следующим быстрее…
	GapLeast = 0.55, -- …но не быстрее
	-- На сколько секунд можно промахнуться. points — доля полной силы удара.
	Grades = {
		{ id = "perfect", window = 0.09, points = 1 },
		{ id = "great", window = 0.18, points = 0.7 },
		{ id = "good", window = 0.32, points = 0.4 },
	},
	Damage = { 6, 24 }, -- от еле задел до идеального залпа
	Crit = 1.5, -- все круги залпа PERFECT
	ComboStep = 0.01, -- каждый круг подряд без промаха — ещё столько к урону…
	ComboMost = 30, -- …но не больше чем за столько кругов
	-- Атаки Кракена (client/KrakenActs): что он делает после залпа и через сколько секунд после
	-- последнего круга боец, увернувшись, стреляет. Порядок в каждом бою свой, подряд не повторяются.
	Attacks = {
		{ id = "slam", time = 2.5 }, -- два щупальца сверху
		{ id = "sweep", time = 2.7 }, -- косит по земле и над головой
		-- Щупальца под землёй: хватают, боец вырывается и приземляется. Главная атака: всегда в одном из
		-- первых двух залпов (shared/KrakenFight).
		{ id = "snare", time = 6.6 },
		{ id = "ink", time = 2.9 }, -- плюётся чернильными бомбами
		{ id = "roar", time = 2.8 }, -- рёв: волна сносит назад
		{ id = "rock", time = 2.8 }, -- швыряет валуны
		{ id = "grab", time = 3.5 }, -- хватает и подносит к пасти
	},
	-- Патроны (client/KrakenShells): какой выпал, такой и удар. Выходят колодой, как атаки: шанс у всех
	-- один, урон от патрона не зависит.
	Ammo = { "plasma", "fire", "volt", "ice", "tracker" },
	Load = 2.6, -- сцена заряжания: после уворота, до выстрела. Раз или два за бой,
	-- а с маяком — всегда
	LoadTwice = 0.5, -- с таким шансом она бывает и второй раз
	Orbit = 5, -- маяк впился в кожу — через столько секунд бьёт луч со спутника
	Fly = 0.5,
	Rest = 1.45, -- боец приземляется, гарпун возвращается в руку

	-- Опыт — доля полной шкалы своего уровня: за участие и ещё за нанесённый урон.
	XpBase = 0.8,
	XpShare = 1.2,
	XpLost = 0.4, -- Кракен ушёл непобеждённым: опыта меньше, монстра нет
	Weights = {
		rare = 50,
		epic = 30,
		legendary = 14,
		mythic = 5,
		secret = 0.9,
		monster = 0.1,
	} :: { [string]: number },
	-- Доход монстра — как у рыбы самого глубокого биома, куда игрок достаёт, во столько раз больше.
	-- Перед следующим биомом ещё вдвое: награда растёт вместе с уровнем, а не рывками.
	Worth = 2,
}

local RarityById: { [string]: Types.Rarity } = {}
for _, rarity in Rarities do
	RarityById[rarity.id] = rarity
end
local ZoneById: { [string]: Types.Zone } = {}
for _, zone in Zones do
	ZoneById[zone.id] = zone
end
ZoneById[KrakenZone.id] = KrakenZone
local FishById: { [string]: Types.Fish } = {}
for _, fish in Fish do
	FishById[fish.id] = fish
end

return table.freeze({
	-- Закрытые места для проверок: там панель ADMIN есть у каждого, кто смог зайти.
	Admin = { TestPlaces = { 122879308872488 } },
	AUTOSAVE_INTERVAL = 60,
	Rarities = Rarities,
	RarityById = RarityById,
	Zones = Zones,
	ZoneById = ZoneById,
	KrakenZone = KrakenZone,
	BelowOcean = "THE UNDERWORLD", -- следующее измерение, пока закрыто
	Fish = Fish,
	FishById = FishById,
	Sizes = Sizes,
	Mutations = Mutations,
	Index = Index,
	Harbor = Harbor,
	Leaderboard = Leaderboard,
	Cast = Cast,
	Haul = Haul,
	Gifts = Gifts,
	Day = Day,
	Dive = Dive,
	Dice = Dice,
	Rods = Rods,
	Training = Training,
	Economy = Economy,
	Power = Power,
	Orders = Orders,
	Likes = Likes,
	Kraken = Kraken,
})
