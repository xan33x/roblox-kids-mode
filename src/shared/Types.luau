--!strict
-- Общие типы Cast For Sea Monsters.

local Types = {}

-- Справочники из Config -------------------------------------------------------

export type Rarity = {
	id: string,
	name: string,
	weight: number, -- базовый вес; шансы считаются нормализацией весов
	income: number, -- множитель дохода к Common своей зоны
	lift: number, -- как сильно удача поднимает шанс
	oneIn: number, -- «1 из N» при удаче ×1
	girth: number, -- величина рыбы (Fishing.girth)
	color: Color3,
}

export type Zone = {
	id: string,
	name: string,
	power: number, -- с какой силой крючок достаёт до биома
	depth: number, -- с какой глубины начинается биом, метров
	income: number, -- множитель дохода зоны
	water: Color3, -- цвет воды биома
}

-- Зона полосы броска.
export type CastBand = {
	id: string,
	to: number, -- высота, 0…1, где зона кончается
	cash: number, -- множитель денег за улов
	die: string?, -- лишний кубик удачи
}

export type Fish = {
	id: string,
	name: string,
	zone: string,
	rarity: string,
}

export type Size = { id: string, name: string, weight: number, income: number, scale: number }

export type Mutation = {
	id: string,
	name: string,
	oneIn: number,
	income: number,
	color: Color3, -- для подписей и индекса
	minZone: number?,
}

-- Икринка, которую поднимает крючок; вид зависит от скилл-теста.

-- Игрок ------------------------------------------------------------------------

-- Пойманная рыба в аквариуме. income — $/сек, посчитан сервером при поимке.
export type CaughtFish = {
	uid: string,
	id: string,
	size: string,
	mutation: string?,
	income: number,
}

-- Прогресс игрока; это же сохраняется в DataStore.
export type Profile = {
	version: number,
	money: number,
	level: number, -- уровень силы: сама сила — Fishing.power(level)
	xp: number, -- опыт, набранный на этом уровне
	trainLevel: number, -- сколько предметов вытащил на тренировке
	trainTier: number, -- купленное место тренировки, номер в TrainingStages
	rod: number, -- лучший купленный тир удочки (куплены все до него)
	equipped: number, -- какая удочка в руках (меняется на стойке у аквариума)
	carry: CaughtFish?, -- пойманная рыба, которую игрок несёт в аквариум
	due: number?, -- деньги за улов, который ещё не досмотрел: вышел из игры — получит при входе
	dueTwin: boolean?, -- и к ней положен близнец (удочка Phantom)
	fish: { CaughtFish }, -- рыбы в аквариуме, приносят деньги
	bag: { CaughtFish }, -- остальные рыбы: лежат в FISHES, денег не приносят
	bestDepth: number,
	bestZone: number, -- номер самого глубокого достигнутого биома
	index: { [string]: boolean }, -- какие виды уже ловил
	dex: { [string]: number }, -- облики вида битами: 1 — обычный, дальше мутации по порядку
	lastOnline: number, -- os.time() при последнем сохранении
	orders: { OrderSlot }, -- заказы торговца, Config.Orders.Slots мест
	charms: { string }, -- кубики за заказы: каждый заброс тратит один
	likes: number, -- сколько лайков собрал аквариум за всё время
	liked: { [string]: number }, -- кому поставил лайк сегодня: UserId → номер дня; старое стирается
}

-- Заказ торговца: какую рыбу принести и что он за неё даст.
export type Order = {
	id: string,
	fish: string,
	size: string?, -- не меньше этого размера
	mutant: boolean?, -- нужна любая мутация
	cash: number?, -- награда деньгами…
	die: string?, -- …или кубиком на один заброс
}
-- Место под заказ: сам заказ или когда (os.time) торговец придумает новый.
export type OrderSlot = { order: Order?, readyAt: number? }

-- Способность удочки (Config, ROD_SKILLS): у каждой заполнено одно поле, остальных нет.
export type RodSkill = {
	name: string,
	text: string,
	meter: number?, -- полоса силы во столько раз медленнее
	window: number?, -- подарок можно поймать во столько раз раньше и позже
	small: number?, -- Common и Uncommon платят во столько раз больше
	bigger: number?, -- шанс, что рыба на размер крупнее
	diveGifts: number?, -- ещё подарков вниз…
	riseGifts: number?, -- …и вверх
	reroll: boolean?, -- худший кубик бросается ещё раз
	keepStreak: boolean?, -- промах мимо PERFECT серию не сбрасывает
	streak: number?, -- сколько PERFECT засчитать за один
	twin: number?, -- шанс вытащить вторую такую же рыбу
	mutant: number?, -- мутации во столько раз чаще
	monster: number?, -- Secret и Monster во столько раз чаще
	first: number?, -- икс первого подарка вниз
	times: number?, -- икс каждого подарка
}

-- Подарки одного пути: когда встретят крючок и во сколько раз умножит каждый.
export type GiftWay = { at: { number }, times: { number } }
export type GiftPlan = {
	dive: GiftWay,
	rise: GiftWay,
	window: number, -- во сколько раз легче поймать
	auto: boolean, -- подарки ловятся сами: для будущего пасса Auto Catch
}

-- Итог вытаскивания: из каких иксов сложился бонус.
export type HaulResult = {
	rarity: number,
	size: number,
	mutation: number,
	cast: number, -- зона полосы броска
	rod: number, -- деньги удочки
	streak: number,
	gifts: number, -- ×2 (или ×3) за каждый подарок, пойманный на подъёме
	twin: boolean?, -- вторая такая же рыба уже в рюкзаке
	total: number, -- все семь, перемноженные
	cash: number,
}

-- Выпавший кубик удачи: value — число на грани face.
-- was — число до удара молнии: худший кубик бросили ещё раз.
export type Die = { kind: string, face: number, value: number, was: number? }

-- Результат одного заброса.
export type CatchResult = {
	fish: CaughtFish,
	zone: number,
	timing: string, -- зона полосы, id из Config.Cast.Bands
	depth: number,
	oneIn: number, -- «1 из N» при удаче ×1: такая рыба, такой размер и облик (Fishing.odds)
}

-- Бросок гарпуна в Кракена. Времена — workspace:GetServerTimeNow().
export type KrakenBlow = {
	damage: number,
	quality: number, -- 0…1: насколько в такт
	crit: boolean,
	ammo: string, -- каким патроном, Config.Kraken.Ammo
	load: boolean, -- перед выстрелом была сцена заряжания
	dodgedAt: number, -- увернулся: сцена заряжания или сразу выстрел
	throwsAt: number,
	landsAt: number, -- гарпун долетел
	hitsAt: number, -- и урон: у маяка его наносит луч со спутника, позже
	next: string?, -- какой патрон зарядит потом; nil — его покажет сцена заряжания
	endsAt: number, -- начинается следующий залп
	spot: number, -- куда попал, для Controllers/Kraken.spot
	attack: string, -- от чего боец перед этим уворачивался, Config.Kraken.Attacks
	round: number, -- какой это залп: от него зависит, каким приёмом стреляет
}

-- Чем кончился бой для одного бойца.
export type KrakenPrize = {
	won: boolean,
	xp: number,
	levels: number, -- сколько уровней прибавилось
	fish: CaughtFish?,
	isNew: boolean, -- такого в индексе ещё не было
	haul: HaulResult?, -- иксы и деньги из яйца, как у обычного улова
	lane: number, -- каким по счёту вылетает его яйцо, с нуля
}

-- Карта -------------------------------------------------------------------------

export type AquariumInfo = {
	index: number,
	model: Model,
	-- Деталь-зона у входа: кто в ней, тот внутри аквариума (костюм, табло).
	inside: BasePart,
	-- Прозрачная табличка над входом: сколько денег в секунду он приносит.
	sign: TextLabel,
	-- Место для тренировки «Вытащи со дна» рядом с аквариумом.
	training: BasePart,
	-- Куда ставить игрока у его аквариума, лицом к входу.
	spawn: CFrame,
}

return Types
