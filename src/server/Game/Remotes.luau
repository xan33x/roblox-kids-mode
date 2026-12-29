--!strict
-- Все RemoteEvent игры. Клиент находит их в ReplicatedStorage.Remotes.
-- Клиент шлёт только намерения (нажал, отпустил, тапнул, купить, продать);
-- всё остальное считает сервер.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local folder = Instance.new("Folder")
folder.Name = "Remotes"

local function make(name: string): RemoteEvent
	local remote = Instance.new("RemoteEvent")
	remote.Name = name
	remote.Parent = folder
	return remote
end

local Remotes = {
	Toast = make("Toast"), -- сервер → клиент: (text, kind: "big" | "good" | "bad" | "info")
	CastStart = make("CastStart"), -- клиент → сервер: зашёл за белую линию на пирсе
	CastBegin = make("CastBegin"), -- сервер → клиент: (castId, phase) катсцена; phase — с какой точки идёт маркер
	CastTap = make("CastTap"), -- клиент → сервер: (castId, t) тап по полосе, t — секунд от её старта
	CastResult = make("CastResult"), -- сервер → клиент: (castId, CatchResult, extra) глубина и улов
	CastHaul = make("CastHaul"), -- клиент → сервер: (castId) схватил яйцо; сервер → клиент: (castId, HaulResult, CaughtFish, extra) кто внутри, иксы и деньги
	CastGift = make("CastGift"), -- клиент → сервер: (castId, "dive" | "rise", номер) поймал подарок ×2
	CastFinish = make("CastFinish"), -- клиент → сервер: (castId) досмотрел, вернуть на пирс
	CastCancel = make("CastCancel"), -- клиент → сервер: (castId) кнопка CANCEL; сервер → клиент: (reason)
	ChooseZone = make("ChooseZone"), -- клиент → сервер: (номер биома) ловить здесь; самый глубокий — сбросить
	Buy = make("Buy"), -- клиент → сервер: ("rod", tier) купить удочку, можно через одну
	Sell = make("Sell"), -- клиент → сервер: (uid) продать рыбу из аквариума или из запаса
	FishMove = make("FishMove"), -- клиент → сервер: (uid) из запаса в аквариум или обратно
	FishSwap = make("FishSwap"), -- клиент → сервер: (uid из рюкзака, uid из аквариума) поменять местами
	FishStow = make("FishStow"), -- клиент → сервер: убрать рыбу из рук в рюкзак
	FishBest = make("FishBest"), -- клиент → сервер: самые доходные рыбы — в аквариум
	TrainStop = make("TrainStop"), -- клиент → сервер: кнопка STOP. Начинается тренировка сама, в круге
	TrainUpgrade = make("TrainUpgrade"), -- клиент → сервер: купить следующее ведро
	TrainBoost = make("TrainBoost"), -- клиент → сервер: поймал кружок ×2, ×3 или ×4
	TrainTug = make("TrainTug"), -- сервер → все: (player, stage, gain, times) рывок на тренировке: опыт gain, times — какое ускорение действует
	EquipRod = make("EquipRod"), -- клиент → сервер: (tier) взять купленную удочку
	OrderGive = make("OrderGive"), -- клиент → сервер: (номер заказа, uid рыбы) отдать рыбу торговцу
	OrderSkip = make("OrderSkip"), -- клиент → сервер: (номер заказа) заменить заказ
	LikeFx = make("LikeFx"), -- сервер → все: (номер аквариума) ему поставили лайк, летят сердечки
	TrainItem = make("TrainItem"), -- сервер → все: (player, item, stage, gain, bonus) вытянул предмет: сила gain или деньги bonus
	KrakenJoin = make("KrakenJoin"), -- клиент → сервер: кнопка ATTACK; сервер → клиент: (fightId, seed, startsAt) встал в бой
	KrakenTap = make("KrakenTap"), -- клиент → сервер: (fightId, залп, номер круга, t) тап, t — секунд от начала залпа
	KrakenHit = make("KrakenHit"), -- сервер → все: (player, KrakenBlow) гарпун летит, урон уже посчитан
	KrakenEnd = make("KrakenEnd"), -- сервер → клиент: (fightId, KrakenPrize) бой кончился: опыт и монстр
	KrakenEgg = make("KrakenEgg"), -- сервер → все: (player, KrakenPrize без денег и опыта) яйцо победителя видно всем
	Admin = make("Admin"), -- клиент → сервер: (команда) кнопка панели ADMIN, слушают только админов
	KrakenLeave = make("KrakenLeave"), -- клиент → сервер: (fightId) вышел из боя или досмотрел награду
}

folder.Parent = ReplicatedStorage

return Remotes
