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
	CastPress = make("CastPress"), -- клиент → сервер: начал держать кнопку заброса
	CastRelease = make("CastRelease"), -- клиент → сервер: (clientHold: number) отпустил
	CastFlight = make("CastFlight"), -- сервер → клиент: (castId, info) полёт и погружение
	ShadowTap = make("ShadowTap"), -- клиент → сервер: (castId) тап по светящейся тени
	ReelStart = make("ReelStart"), -- сервер → клиент: (castId, seconds, taps) началось вытягивание
	ReelTap = make("ReelTap"), -- клиент → сервер: (castId) тап при вытягивании
	Reveal = make("Reveal"), -- сервер → клиент: (castId, CatchResult)
	CastCancel = make("CastCancel"), -- сервер → клиент: (reason) заброс не состоялся
	Buy = make("Buy"), -- клиент → сервер: ("rod") или ("part", partId)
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
