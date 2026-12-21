--!strict
-- Все RemoteEvent «Плюш-Похитителей». Клиент находит их в ReplicatedStorage.Remotes.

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
	Toast = make("Toast"), -- сервер → клиент: крупная надпись (text, kind)
	BuySpeed = make("BuySpeed"), -- клиент → сервер: купить +1 к скорости
	DuelStart = make("DuelStart"), -- сервер → клиент: (duelId, opponentName, role)
	DuelPose = make("DuelPose"), -- сервер → клиент: (duelId, index, total, poseId, window)
	DuelInput = make("DuelInput"), -- клиент → сервер: (duelId, index, poseId)
	DuelEnd = make("DuelEnd"), -- сервер → клиент: (duelId, won, myScore, theirScore)
	FreezeState = make("FreezeState"), -- сервер → клиент: ("start" | "out" | "end", info, winnerIds для "end")
	FreezeRound = make("FreezeRound"), -- сервер → клиент: (roundId, number, poseId, window)
	FreezeInput = make("FreezeInput"), -- клиент → сервер: (roundId, poseId)
	Sfx = make("Sfx"), -- сервер → клиент: (имя звука из Config.Sounds.Events, plushId?)
}

folder.Parent = ReplicatedStorage

return Remotes
