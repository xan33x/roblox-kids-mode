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
	CastHaul = make("CastHaul"), -- клиент → сервер: (castId) тянет рыбу; сервер → клиент: (castId, HaulResult) иксы и деньги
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
	TrainPull = make("TrainPull"), -- клиент → сервер: тап, лишний рывок на тренировке
	TrainBoost = make("TrainBoost"), -- клиент → сервер: нажал появившуюся кнопку ×2
	TrainTug = make("TrainTug"), -- сервер → все: (player, stage, tap) рывок на тренировке, шкала растёт
	EquipRod = make("EquipRod"), -- клиент → сервер: (tier) взять купленную удочку
	OrderGive = make("OrderGive"), -- клиент → сервер: (номер заказа, uid рыбы) отдать рыбу торговцу
	OrderSkip = make("OrderSkip"), -- клиент → сервер: (номер заказа) заменить заказ
	LikeFx = make("LikeFx"), -- сервер → все: (номер аквариума) ему поставили лайк, летят сердечки
	TrainItem = make("TrainItem"), -- сервер → все: (player, item, stage, tap) из места вылетел предмет; tap — рывок тапом
}

folder.Parent = ReplicatedStorage

return Remotes
