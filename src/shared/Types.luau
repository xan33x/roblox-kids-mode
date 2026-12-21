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
