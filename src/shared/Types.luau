--!strict
-- Общие типы. Всё, что передаётся между клиентом и сервером (данные remotes,
-- схема профиля игрока), описываем здесь, чтобы обе стороны совпадали.

export type QuestTemplate = { id: string, icon: string, text: string, goal: number, reward: number }

-- Прогресс ежедневных заданий: day — номер дня по UTC (os.time() // 86400).
export type QuestState = {
	day: number,
	progress: { [string]: number },
	done: { [string]: boolean },
}

-- Что сохраняется в DataStore (src/server/Game/Save.luau). Ключ полки — номер строкой.
export type PlayerProfile = {
	version: number,
	coins: number,
	speedLevel: number,
	shelves: { [string]: { id: string, variant: number } },
	quests: QuestState?,
}

-- Справочники из Config -------------------------------------------------------

export type Rarity = { name: string, color: Color3, order: number }

export type Plush = {
	id: string,
	name: string,
	rarity: string,
	income: number,
	-- Цвета части Glaze в модели; каждый новый плюш получает случайный.
	glazes: { Color3 }?,
	-- Номер биома (зоны), где живёт это животное. Такие плюши не попадают
	-- в общий пул (старые зоны и подарки) и водятся только в своём биоме.
	biome: number?,
}

export type Pose = { id: string, name: string, symbol: string }

-- Что может лежать в коробке Подарко-шторма. kind: "coins" или "plush" (тогда нужна rarity).
export type GiftContent = { kind: string, rarity: string?, weight: number }

export type ZoneConfig = {
	name: string,
	minSpeedLevel: number,
	z: number,
	depth: number,
	weights: { [string]: number },
	-- В биоме водятся только его собственные животные (Plush.biome = номер зоны).
	exclusive: boolean?,
}

-- Состояние сервера «Плюш-Похитителей» ------------------------------------------

export type BaseInfo = {
	index: number,
	floor: Part,
	pad: Part,
	slots: { Part },
	sign: TextLabel,
}

export type ZoneInfo = {
	index: number,
	config: ZoneConfig,
	center: Vector3,
	size: Vector3,
}

export type ShelfEntry = {
	plushId: string,
	variant: number, -- номер цвета из Plush.glazes, сохраняется при переноске и краже
	part: Part,
	ghostUntil: number?, -- есть только у тени-копии украденного плюша
}

export type Carrying = {
	plushId: string,
	variant: number,
	part: Part,
	from: Player?, -- у кого украден; nil — дикий плюш из зоны
	fromSlot: number?,
	immuneFrom: Player?, -- вор уже выиграл дуэль у этого хозяина
	gift: boolean?, -- это коробка Подарко-шторма, а не плюш: открывается на базе
}

export type PlayerState = {
	player: Player,
	base: BaseInfo,
	coins: number,
	speedLevel: number,
	shelves: { [number]: ShelfEntry },
	-- Полки, с которых плюша сейчас несёт вор: они ждут его возвращения или тень.
	reserved: { [number]: boolean },
	carrying: Carrying?,
	shieldUntil: number,
	boostUntil: number,
	inDuel: boolean,
	lastFullToast: number,
	-- false, если прогресс не удалось загрузить: тогда его и не сохраняем, чтобы не затереть.
	saveEnabled: boolean,
	quests: QuestState,
	-- Биомы, в которые игрок уже входил в эту сессию (для надписи «НОВЫЙ БИОМ!»).
	biomesSeen: { [number]: boolean },
	lastBarrierToast: number,
	coinsValue: IntValue,
	plushValue: IntValue,
}

return nil
