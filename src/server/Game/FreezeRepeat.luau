--!strict
-- Турнир «Замри-Повтори» во время субботнего «Плюш-шторма».
-- Маскот «падает» в позу, у игроков 3 секунды повторить. Ошибся — выбыл.
-- Если ошиблись все, никто не выбывает и турнир идёт дальше. Одиночный игрок
-- после ошибки выбывает, и турнир заканчивается.
-- Награду получают только оставшиеся, у кого за турнир есть хотя бы один верный ответ.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(script.Parent.Remotes)

local FreezeRepeat = {}

local running = false
local roundId = 0
local open = false
local answers: { [Player]: string } = {}

Remotes.FreezeInput.OnServerEvent:Connect(function(player: Player, id: any, poseId: any)
	if not open or id ~= roundId or answers[player] ~= nil or typeof(poseId) ~= "string" then
		return
	end
	answers[player] = poseId
end)

function FreezeRepeat.isRunning(): boolean
	return running
end

-- pickPose — свой выбор позы раунда (Подарко-шторм чаще даёт «Подарок»); без него — любая поровну.
function FreezeRepeat.run(
	canPlay: (Player) -> boolean,
	onWinner: (Player) -> (),
	pickPose: (() -> string)?
)
	if running then
		return
	end
	running = true

	local alive: { [Player]: boolean } = {}
	local count = 0
	for _, player in Players:GetPlayers() do
		if canPlay(player) then
			alive[player] = true
			count += 1
		end
	end
	if count == 0 then
		running = false
		return
	end
	local startedWith = count
	local correct: { [Player]: number } = {}

	for player in alive do
		Remotes.FreezeState:FireClient(player, "start", Config.Event.FreezeRounds)
	end
	task.wait(3)

	for number = 1, Config.Event.FreezeRounds do
		if startedWith > 1 and count <= 1 then
			break
		end
		roundId += 1
		local poseId = if pickPose then pickPose() else Config.Poses[math.random(#Config.Poses)].id
		answers = {}
		open = true
		for player in alive do
			if player.Parent then
				Remotes.FreezeRound:FireClient(
					player,
					roundId,
					number,
					poseId,
					Config.Event.FreezeWindow
				)
			end
		end
		task.wait(Config.Event.FreezeWindow)
		open = false

		local survivors: { [Player]: boolean } = {}
		local survivorCount = 0
		for player in alive do
			if player.Parent and answers[player] == poseId then
				survivors[player] = true
				survivorCount += 1
				correct[player] = (correct[player] or 0) + 1
			end
		end
		if survivorCount > 0 or startedWith == 1 then
			for player in alive do
				if not survivors[player] and player.Parent then
					Remotes.FreezeState:FireClient(player, "out")
				end
			end
			alive, count = survivors, survivorCount
		end
		if count == 0 then
			break
		end
		task.wait(1.5)
	end

	local names: { string } = {}
	-- Имена показываем, а узнаёт себя клиент по UserId: отображаемые имена бывают одинаковыми.
	local winnerIds: { number } = {}
	for player in alive do
		if player.Parent and (correct[player] or 0) > 0 then
			table.insert(names, player.DisplayName)
			table.insert(winnerIds, player.UserId)
			onWinner(player)
		end
	end
	for _, player in Players:GetPlayers() do
		Remotes.FreezeState:FireClient(player, "end", table.concat(names, ", "), winnerIds)
	end
	running = false
end

return FreezeRepeat
