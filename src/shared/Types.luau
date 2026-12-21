--!strict
-- Общие типы Cast For Sea Monsters.

local Types = {}

-- Справочники из Config -------------------------------------------------------

export type Rarity = {
	id: string,
	name: string,
	weight: number, -- базовый вес; шансы считаются нормализацией весов
	income: number, -- множитель дохода к Common своей зоны
	color: Color3,
}

export type Zone = {
	id: string,
	name: string,
	distance: number, -- нужная дальность заброса, метров
	income: number, -- множитель дохода зоны
	water: Color3, -- цвет воды и буйка зоны
}

export type Fish = {
	id: string,
	name: string,
	zone: string,
	rarity: string,
}

export type Size = { id: string, name: string, weight: number, income: number }

export type Mutation =
	{ id: string, name: string, oneIn: number, income: number, onlyLayer: string? }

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
	strength: number,
	trainLevel: number, -- уровень тренировки «Вытащи со дна»: 1 предмет = +1
	rod: number, -- лучший купленный тир удочки (куплены все до него)
	equipped: number, -- какая удочка в руках (меняется на стойке у аквариума)
	carry: CaughtFish?, -- пойманная рыба, которую игрок несёт в аквариум
	parts: { [string]: number }, -- уровни деталей текущей удочки
	fish: { CaughtFish },
	bestDistance: number,
	bestZone: number, -- номер самой дальней достигнутой зоны
	index: { [string]: boolean }, -- какие виды уже ловил
	lastOnline: number, -- os.time() при последнем сохранении
}

-- Результат одного заброса.
export type CatchResult = {
	fish: CaughtFish,
	zone: number,
	layer: number,
	timing: string, -- normal / good / perfect / frame
	distance: number,
	oneIn: number, -- «1 из N» для показа
	shadow: boolean,
}

-- Карта -------------------------------------------------------------------------

export type AquariumInfo = {
	index: number,
	model: Model,
	-- Деталь-зона у входа: кто в ней, тот внутри аквариума (костюм, табло).
	inside: BasePart,
	-- Табло у двери: список рыб и общий доход.
	board: BasePart,
	-- Подпись над входом: чей аквариум.
	sign: TextLabel,
	-- Место для тренировки «Вытащи со дна» рядом с аквариумом.
	training: BasePart,
	-- Куда ставить игрока у его аквариума, лицом к входу.
	spawn: CFrame,
}

export type CastSpotInfo = {
	index: number,
	part: BasePart,
}

return Types
