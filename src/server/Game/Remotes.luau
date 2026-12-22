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
	CastResult = make("CastResult"), -- сервер → клиент: (castId, CatchResult, extra) глубина и икринка
	CastPull = make("CastPull"), -- клиент → сервер: (castId) рывок, пока вытаскивает рыбу
	CastHaul = make("CastHaul"), -- клиент → сервер: (castId) вытащил; сервер → клиент: (castId, HaulResult)
	CastFinish = make("CastFinish"), -- клиент → сервер: (castId) досмотрел, вернуть на пирс
	CastCancel = make("CastCancel"), -- клиент → сервер: (castId) кнопка CANCEL; сервер → клиент: (reason)
	ChooseZone = make("ChooseZone"), -- клиент → сервер: (номер биома) ловить здесь; самый глубокий — сбросить
	Buy = make("Buy"), -- клиент → сервер: ("rod") купить следующую удочку
	Sell = make("Sell"), -- клиент → сервер: (uid)
	TrainToggle = make("TrainToggle"), -- клиент → сервер: (on: boolean) начать / закончить тренировку
	TrainPull = make("TrainPull"), -- клиент → сервер: тап, лишний рывок на тренировке
	TrainBoost = make("TrainBoost"), -- клиент → сервер: нажал появившуюся кнопку ×2
	TrainTug = make("TrainTug"), -- сервер → все: (player, stage, tap) рывок на тренировке, шкала растёт
	EquipRod = make("EquipRod"), -- клиент → сервер: (tier) взять купленную удочку со стойки
	AquariumFull = make("AquariumFull"), -- сервер → клиент: принёс рыбу, а мест нет — открыть замену
	Swap = make("Swap"), -- клиент → сервер: (uid | "new") продать эту рыбу и положить новую / продать новую
	TrainItem = make("TrainItem"), -- сервер → все: (player, item, stage, tap) из места вылетел предмет; tap — рывок тапом
}

folder.Parent = ReplicatedStorage

return Remotes
