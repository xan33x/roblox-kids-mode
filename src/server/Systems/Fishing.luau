--!strict
-- Рыбалка: заброс → полёт → погружение (светящаяся тень) → вытягивание → reveal.
-- Клиент шлёт только «нажал», «отпустил» (со своим временем удержания), тапы по тени
-- и тапы при вытягивании. Сервер сам считает тайминг, дальность, зону, слой, удачу,
-- бросает кости и выдаёт рыбу. Разделы 3.1–3.4 дизайн-документа и решения раздела 11.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Types = require(ReplicatedStorage.Shared.Types)
local Remotes = require(script.Parent.Parent.Game.Remotes)
local Carry = require(script.Parent.Carry)
local PlayerData = require(script.Parent.PlayerData)

local FishingSystem = {}

local FLIGHT_TIME = 1.2 -- секунд полёта поплавка (анимация на клиенте)
local LATENCY_GRACE = 0.2 -- запас на задержку сети при проверке тапов

type CastState = {
	id: number,
	stage: string, -- charging / sinking / reeling
	pressAt: number,
	-- Заполняется после «отпустил»:
	zone: number,
	layer: number,
	timing: string,
	distance: number,
	sinkStart: number,
	shadowAt: number?, -- секунды от начала погружения
	shadowHit: boolean,
	reelTaps: number,
	reelNeed: number,
	lastTap: number,
}

local casts: { [Player]: CastState } = {}
local cooldownUntil: { [Player]: number } = {}
local nextId = 0
local rng = Random.new()

-- Можно ли забрасывать отсюда: стоять на перекладине пирса.
local function onPier(player: Player): boolean
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if not root or not root:IsA("BasePart") then
		return false
	end
	local P = Config.Harbor.Pier
	local p = root.Position
	return math.abs(p.X) <= P.BarLength / 2 + 1
		and p.Z >= P.StemLength - 1
		and p.Z <= P.StemLength + P.BarWidth + 2
		and p.Y >= 1
		and p.Y <= 12
end

-- Поза для анимации заброса на всех клиентах (Controllers/Poses): charge / throw / hold / reel.
local function pose(player: Player, name: string?)
	player:SetAttribute("CastPose", name)
end

local function cancel(player: Player, reason: string)
	casts[player] = nil
	pose(player, nil)
	Remotes.CastCancel:FireClient(player, reason)
end

local function partLevel(profile: Types.Profile, id: string): number
	return profile.parts[id] or 0
end

-- Первый в жизни заброс: всегда PERFECT и гарантированный Rare (раздел 5, первая сессия).
local function isFirstCatch(profile: Types.Profile): boolean
	return #profile.fish == 0 and next(profile.index) == nil
end

local function reveal(player: Player, state: CastState, fastReel: boolean)
	local profile = PlayerData.get(player)
	casts[player] = nil
	pose(player, nil)
	cooldownUntil[player] = os.clock() + Config.Cast.Cooldown
	if not profile or not player.Parent then
		return
	end
	local rod = Fishing.rod(profile.equipped)
	local luck = rod.luck * Config.Layers[state.layer].luck * Config.Cast.Luck[state.timing]

	local rarityIndex, probability
	if isFirstCatch(profile) then
		rarityIndex, probability = 3, Config.Rarities[3].weight / 100
	else
		rarityIndex, probability = Fishing.rollRarity(rng, luck, if state.shadowHit then 4 else nil)
	end
	local fishInfo = Fishing.fishFor(state.zone, rarityIndex)

	local sizeIndex = Fishing.rollSize(rng)
	if fastReel then
		-- Быстрое вытягивание: второй бросок размера, берём лучший.
		sizeIndex = math.max(sizeIndex, Fishing.rollSize(rng))
	end
	local sizeId = Config.Sizes[sizeIndex].id
	local mutationId = Fishing.rollMutation(rng, state.layer)

	local caught: Types.CaughtFish = {
		uid = HttpService:GenerateGUID(false),
		id = fishInfo.id,
		size = sizeId,
		mutation = mutationId,
		income = Fishing.income(fishInfo.id, sizeId, mutationId),
	}

	local isNew = not profile.index[fishInfo.id]
	profile.index[fishInfo.id] = true
	if state.distance > profile.bestDistance then
		profile.bestDistance = state.distance
	end
	local newZone = state.zone > profile.bestZone
	if newZone then
		profile.bestZone = state.zone
	end

	-- Рыбу игрок несёт над головой к своему аквариуму (Systems/Carry).
	local sold = false
	Carry.give(player, profile, caught)
	PlayerData.changed(player)

	local result: Types.CatchResult = {
		fish = caught,
		zone = state.zone,
		layer = state.layer,
		timing = state.timing,
		distance = state.distance,
		oneIn = math.max(1, math.floor(1 / probability + 0.5)),
		shadow = state.shadowHit,
	}
	Remotes.Reveal:FireClient(
		player,
		state.id,
		result,
		{ isNew = isNew, sold = sold, newZone = newZone }
	)

	-- Secret и Monster — объявление на весь сервер (раздел 3.4).
	if rarityIndex >= 7 then
		local text = string.format(
			"%s caught a %s %s!",
			player.DisplayName,
			string.upper(Config.Rarities[rarityIndex].name),
			fishInfo.name
		)
		for _, other in Players:GetPlayers() do
			PlayerData.toast(other, text, "big")
		end
	end
end

local function startReel(player: Player, state: CastState)
	local profile = PlayerData.get(player)
	if not profile or casts[player] ~= state then
		return
	end
	-- Длительность вытягивания зависит от редкости и размера, но их ещё нет:
	-- оцениваем по зоне и слою — вытягивание лишь даёт бонус к размеру, рыба не срывается.
	local seconds = Fishing.reelTime(
		math.min(state.zone + state.layer - 1, #Config.Rarities),
		1,
		partLevel(profile, "reel")
	)
	if seconds <= 0 then
		reveal(player, state, false)
		return
	end
	state.stage = "reeling"
	pose(player, "reel")
	state.reelNeed = math.ceil(seconds * 6)
	state.reelTaps = 0
	Remotes.ReelStart:FireClient(player, state.id, seconds, state.reelNeed)
	task.delay(seconds + LATENCY_GRACE, function()
		if casts[player] == state then
			reveal(player, state, state.reelTaps >= state.reelNeed * Config.Reel.FastShare)
		end
	end)
end

local function onPress(player: Player)
	local now = os.clock()
	if casts[player] or now < (cooldownUntil[player] or 0) then
		return
	end
	local profile = PlayerData.get(player)
	if not profile then
		return
	end
	if profile.carry then
		Remotes.CastCancel:FireClient(player, "carry")
		return
	end
	if not onPier(player) then
		Remotes.CastCancel:FireClient(player, "pier")
		return
	end
	nextId += 1
	casts[player] = {
		id = nextId,
		stage = "charging",
		pressAt = now,
		zone = 1,
		layer = 1,
		timing = "normal",
		distance = 0,
		sinkStart = 0,
		shadowAt = nil,
		shadowHit = false,
		reelTaps = 0,
		reelNeed = 0,
		lastTap = 0,
	}
	pose(player, "charge")
end

local function onRelease(player: Player, clientHold: any)
	local state = casts[player]
	local profile = PlayerData.get(player)
	if not state or state.stage ~= "charging" or not profile then
		return
	end
	local serverHold = os.clock() - state.pressAt
	local hold = serverHold
	-- Время клиента точнее (без задержки сети), но только если оно правдоподобно.
	if
		typeof(clientHold) == "number"
		and math.abs(clientHold - serverHold) <= Config.Cast.HoldTolerance
	then
		hold = clientHold
	end
	if hold < Config.Cast.MinHold then
		cancel(player, "short")
		return
	end
	hold = math.min(hold, Config.Cast.MaxHold)
	if not onPier(player) then
		cancel(player, "pier")
		return
	end

	local timing = Fishing.timing(Fishing.barPhase(hold), partLevel(profile, "aim"))
	if isFirstCatch(profile) and (timing == "normal" or timing == "good") then
		timing = "perfect"
	end
	local distance =
		Fishing.distance(profile.strength, profile.equipped, partLevel(profile, "handle"), timing)
	local zone = Fishing.zoneFor(distance)
	local layer = Fishing.maxLayer(partLevel(profile, "line"))
	local sinkTime = Fishing.sinkTime(zone, layer)
	local shadowAt: number? = nil
	if zone > Config.Sink.FastZones and rng:NextNumber() < Config.Sink.ShadowChance then
		shadowAt = sinkTime * rng:NextNumber(0.3, 0.8)
	end

	state.stage = "sinking"
	pose(player, "throw")
	task.delay(0.45, function()
		if casts[player] == state and state.stage == "sinking" then
			pose(player, "hold")
		end
	end)
	state.timing = timing
	state.distance = distance
	state.zone = zone
	state.layer = layer
	state.sinkStart = os.clock() + FLIGHT_TIME
	state.shadowAt = shadowAt

	Remotes.CastFlight:FireClient(player, state.id, {
		timing = timing,
		distance = distance,
		zone = zone,
		layer = layer,
		flightTime = FLIGHT_TIME,
		sinkTime = sinkTime,
		shadowAt = shadowAt,
		shadowWindow = Config.Sink.ShadowWindow,
	})
	task.delay(FLIGHT_TIME + sinkTime, startReel, player, state)
end

local function onShadowTap(player: Player, castId: any)
	local state = casts[player]
	if not state or state.id ~= castId or state.stage ~= "sinking" or state.shadowHit then
		return
	end
	local shadowAt = state.shadowAt
	if not shadowAt then
		return
	end
	local t = os.clock() - state.sinkStart
	if math.abs(t - shadowAt) <= Config.Sink.ShadowWindow + LATENCY_GRACE then
		state.shadowHit = true
	else
		-- Промах: тень уплыла, рыба будет обычной.
		state.shadowAt = nil
	end
end

local function onReelTap(player: Player, castId: any)
	local state = casts[player]
	if not state or state.id ~= castId or state.stage ~= "reeling" then
		return
	end
	local now = os.clock()
	if now - state.lastTap < 1 / Config.Reel.TapsPerSecondCap then
		return
	end
	state.lastTap = now
	state.reelTaps += 1
end

function FishingSystem.start()
	Remotes.CastPress.OnServerEvent:Connect(onPress)
	Remotes.CastRelease.OnServerEvent:Connect(onRelease)
	Remotes.ShadowTap.OnServerEvent:Connect(onShadowTap)
	Remotes.ReelTap.OnServerEvent:Connect(onReelTap)
	Players.PlayerRemoving:Connect(function(player: Player)
		casts[player] = nil
		cooldownUntil[player] = nil
	end)
end

return FishingSystem
