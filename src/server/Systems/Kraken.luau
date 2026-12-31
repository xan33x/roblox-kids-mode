--!strict
-- Кракен (раздел 3.7): раз в Period секунд он ломится сквозь стекло, ждёт Wait секунд и дерётся со
-- всеми, кто нажал ATTACK. Драться необязательно. Каждый боец стоит там, где нажал кнопку, и бьёт
-- своими залпами: круги в такт (shared/KrakenFight), точность — сила броска гарпуна.
-- Клиент шлёт только «напал», «тапнул круг» со своим временем и «вышел»; попадания, урон, опыт и
-- монстра считает сервер. Рисуют бой Controllers/Kraken и Controllers/KrakenFight: им хватает
-- атрибутов ворот (OpenAt, CloseAt, Beaten, Health, MaxHealth) и события KrakenHit.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local KrakenFight = require(ReplicatedStorage.Shared.KrakenFight)
local Types = require(ReplicatedStorage.Shared.Types)
local Remotes = require(script.Parent.Parent.Game.Remotes)
local Carry = require(script.Parent.Carry)
local PlayerData = require(script.Parent.PlayerData)
local Training = require(script.Parent.Training)

local Kraken = {}

local F = Config.Kraken
local K = Config.Harbor.Kraken
local CENTER = Vector3.new(K.X, Config.Harbor.LandHeight, K.Z)
local GRACE = 0.12 -- столько ждём запоздавший тап сверх задержки сети
local AIM = 3.6 -- вступление: Кракен ревёт, камера облетает его, потом первый залп
local WATCH = 38 -- столько ждём, пока боец досмотрит награду

type Fighter = {
	id: number,
	character: Model,
	seed: number,
	round: number,
	startsAt: number, -- когда начался этот залп
	volley: KrakenFight.Volley,
	taps: { [number]: number }, -- номер круга → на сколько секунд промахнулся
	combo: number, -- кругов подряд без промаха
	idle: number, -- залпов подряд без тапов
	dealt: number,
	done: boolean, -- бой кончился, боец смотрит награду
	shout: string?, -- объявление на весь сервер, когда досмотрит
}

local fighters: { [Player]: Fighter } = {}
local health, maxHealth = 0, 0
local fighting = false -- на Кракена уже напали
local deadline = 0 -- когда бой должен кончиться
local beaten = false
local nextId = 0
local rng = Random.new()
local gate: Instance

local function now(): number
	return workspace:GetServerTimeNow()
end

local function number(key: string): number
	local value = gate:GetAttribute(key)
	return if typeof(value) == "number" then value else 0
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function publish()
	gate:SetAttribute("Health", math.max(0, health))
	gate:SetAttribute("MaxHealth", maxHealth)
end

-- Поставить персонажа лицом к Кракену на расстоянии distance от середины люка, на ту же землю.
local function stand(character: Model, root: BasePart, distance: number)
	local offset = flat(root.Position - CENTER)
	local out = if offset.Magnitude > 0.5 then offset.Unit else Vector3.zAxis
	local at = CENTER + out * distance
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local tall = if humanoid and humanoid.RigType == Enum.HumanoidRigType.R15
		then humanoid.HipHeight + root.Size.Y / 2
		else 3
	local params = RaycastParams.new()
	local skip: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(skip, player.Character)
		end
	end
	params.FilterDescendantsInstances = skip
	params.RespectCanCollide = true
	local hit = workspace:Raycast(
		Vector3.new(at.X, math.max(root.Position.Y, CENTER.Y) + 3, at.Z),
		Vector3.new(0, -20, 0),
		params
	)
	at = Vector3.new(at.X, (if hit then hit.Position.Y else CENTER.Y) + tall, at.Z)
	character:PivotTo(CFrame.lookAt(at, at - out) * root.CFrame:ToObjectSpace(character:GetPivot()))
	root.AssemblyLinearVelocity = Vector3.zero
end

-- Бой ------------------------------------------------------------------------------------------------

-- Бойцов стало больше или меньше: здоровье растёт или убывает вместе с ними, доля та же.
local function resize(by: number)
	if maxHealth + by * F.Health <= 0 then
		return
	end
	local share = if maxHealth > 0 then health / maxHealth else 1
	maxHealth += by * F.Health
	health = maxHealth * share
	publish()
end

local function release(player: Player, fighter: Fighter)
	if fighters[player] ~= fighter then
		return
	end
	fighters[player] = nil
	if not fighter.done then
		resize(-1)
	end
	player:SetAttribute("CastPose", nil)
	player:SetAttribute("Fighting", nil)
	local root = rootOf(player)
	if root and player.Character == fighter.character then
		root.Anchored = false
	end
	player:SetAttribute("Casting", nil)
	if fighter.shout then
		for _, other in Players:GetPlayers() do
			PlayerData.toast(other, fighter.shout, "big")
		end
	end
end

-- Конец боя для одного бойца: опыт по его уровню и, если победили, монстр. Всё сразу в профиле:
-- выйдет из игры посреди награды — не потеряет.
-- lane — сколько яиц уже вылетело. Возвращает true, если будет ещё одно.
local function reward(player: Player, fighter: Fighter, won: boolean, lane: number): boolean
	fighter.done = true
	player:SetAttribute("CastPose", if won then "cheer" else "aim")
	task.delay(WATCH, release, player, fighter)
	local profile = PlayerData.get(player)
	if not profile then
		release(player, fighter)
		return false
	end
	local prize: Types.KrakenPrize =
		{ won = won, xp = 0, levels = 0, fish = nil, isNew = false, haul = nil, lane = lane }
	-- Ни разу не попал — награды нет.
	if fighter.dealt > 0 then
		local level = profile.level
		if won then
			local bonus = Fishing.dexLuck(Fishing.dexCount(profile.dex))
			local id, size, mutation, income = KrakenFight.reward(rng, level, bonus, profile.index)
			local fish: Types.CaughtFish = {
				uid = HttpService:GenerateGUID(false),
				id = id,
				size = size,
				mutation = mutation,
				income = income,
			}
			local bits, look = profile.dex[id] or 0, Fishing.lookOf(mutation)
			prize.fish = fish
			-- Монстр вылупляется из яйца Кракена: иксы и деньги те же, что у обычного улова.
			local mutant = Fishing.mutationById(mutation)
			local rare = Config.RarityById[Config.FishById[id].rarity].income
			local big = Fishing.sizeById(size).income
			local dyed = if mutant then mutant.income else 1
			local cash = math.max(1, math.floor(income * Config.Haul.KrakenCash + 0.5))
			prize.haul = {
				rarity = rare,
				size = big,
				mutation = dyed,
				cast = 1,
				rod = 1,
				streak = 1,
				gifts = 1,
				total = rare * big * dyed,
				cash = cash,
			}
			profile.money += cash
			prize.isNew = bit32.extract(bits, look) == 0
			profile.dex[id] = bit32.replace(bits, 1, look)
			profile.index[id] = true
			-- Над головой появится, когда боец досмотрит (Systems/Carry ждёт атрибут Casting).
			profile.carry = fish
			local info = Config.FishById[id]
			if info.rarity == "secret" or info.rarity == "monster" then
				fighter.shout = string.format(
					"%s won a %s %s!",
					player.DisplayName,
					string.upper(info.rarity),
					info.name
				)
			end
		end
		prize.xp = KrakenFight.xp(level, fighter.dealt / F.Health, won)
		prize.levels = PlayerData.addXp(player, prize.xp)
		PlayerData.changed(player)
	end
	Remotes.KrakenEnd:FireClient(player, fighter.id, prize)
	local fish, haul = prize.fish, prize.haul
	if not fish or not haul then
		return false
	end
	-- Яйцо видят все, а сколько в нём денег и опыта — только хозяин.
	local open = table.clone(haul)
	open.cash = 0
	local shown: Types.KrakenPrize = {
		won = true,
		xp = 0,
		levels = 0,
		fish = { uid = "", id = fish.id, size = fish.size, mutation = fish.mutation, income = 0 },
		isNew = false,
		haul = open,
		lane = lane,
	}
	for _, other in Players:GetPlayers() do
		if other ~= player then
			Remotes.KrakenEgg:FireClient(other, player, shown)
		end
	end
	return true
end

local function finish(won: boolean)
	beaten = won
	gate:SetAttribute("Beaten", won)
	gate:SetAttribute("CloseAt", now())
	local eggs = 0
	for player, fighter in fighters do
		if not fighter.done and reward(player, fighter, won, eggs) then
			eggs += 1
		end
	end
	for _, player in Players:GetPlayers() do
		if not fighters[player] then
			PlayerData.toast(
				player,
				if won then "THE KRAKEN RAN AWAY!" else "The Kraken got away...",
				if won then "good" else "info"
			)
		end
	end
end

local function land(player: Player, fighter: Fighter, damage: number)
	if fighters[player] ~= fighter or fighter.done or beaten then
		return
	end
	fighter.dealt += damage
	health -= damage
	publish()
	if health <= 0 then
		finish(true)
	end
end

-- Время вышло, а гарпун уже летит или вот-вот полетит: Кракен его дождётся, вдруг это последний удар.
-- Ждёт только залпы, чей последний круг был до конца боя. Впритык не продлеваем: клиенты не успеют
-- узнать и начнут его уводить.
local function hold(hitsAt: number)
	local close = number("CloseAt")
	if
		hitsAt > close
		and close - now() > 0.25
		and hitsAt <= deadline + KrakenFight.Longest + F.Fly
	then
		gate:SetAttribute("CloseAt", hitsAt + 0.1)
	end
end

-- Залп кончился: оцениваем тапы, гарпун летит, следующий залп уже отсчитывается.
local function throw(player: Player, fighter: Fighter)
	local volley = fighter.volley
	local grades: { string } = {}
	for i in volley.notes do
		local off = fighter.taps[i]
		local grade = if off then KrakenFight.grade(off) else "miss"
		grades[i] = grade
		fighter.combo = if grade == "miss" then 0 else fighter.combo + 1
	end
	if next(fighter.taps) == nil then
		fighter.idle += 1
		-- Выстрела не будет: клиенту — только когда начнётся следующий залп.
		volley = KrakenFight.blank(volley)
		Remotes.KrakenHit:FireClient(player, player, fighter.startsAt + volley.length)
	else
		fighter.idle = 0
		local damage, quality, crit = KrakenFight.damage(grades, fighter.combo)
		damage = math.floor(damage * rng:NextNumber(0.93, 1.07) + 0.5)
		if damage <= 0 then
			volley = KrakenFight.blank(volley)
		end
		local after = KrakenFight.volley(fighter.seed, fighter.round + 1)
		local blow: Types.KrakenBlow = {
			damage = damage,
			quality = quality,
			crit = crit,
			ammo = volley.ammo,
			load = volley.load,
			dodgedAt = fighter.startsAt + volley.dodges,
			throwsAt = fighter.startsAt + volley.throws,
			landsAt = fighter.startsAt + volley.lands,
			hitsAt = fighter.startsAt + volley.hits,
			next = if after.load then nil else after.ammo,
			endsAt = fighter.startsAt + volley.length,
			-- Луч со спутника бьёт сверху: маяк садится только на лоб.
			spot = if volley.ammo == "tracker" then 1 else rng:NextInteger(1, 3),
			attack = volley.attack,
			round = fighter.round,
		}
		Remotes.KrakenHit:FireAllClients(player, blow)
		if damage > 0 then
			hold(blow.hitsAt)
			task.delay(blow.hitsAt - now(), land, player, fighter, damage)
		end
	end
	fighter.round += 1
	fighter.startsAt += volley.length
	fighter.volley = KrakenFight.volley(fighter.seed, fighter.round)
	fighter.taps = {}
	if fighter.idle >= F.IdleRounds then
		release(player, fighter)
		PlayerData.toast(player, "You left the fight", "info")
	end
end

local function onJoin(player: Player)
	local t = now()
	local character, root = player.Character, rootOf(player)
	if not character or not root or fighters[player] or player:GetAttribute("Casting") then
		return
	end
	if
		beaten
		or t < number("OpenAt") + F.Rise - 0.4
		or t > number("CloseAt") - (if fighting then F.LastJoin else 0)
	then
		return
	end
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	local profile = PlayerData.get(player)
	local offset = flat(root.Position - CENTER)
	if
		not profile
		or not humanoid
		or humanoid.Health <= 0
		or offset.Magnitude > F.Reach + 5
		or math.abs(root.Position.Y - CENTER.Y) > 20
	then
		return
	end
	-- Рыба из рук — в рюкзак: в руке будет гарпун. Полон — Carry сам скажет.
	if profile.carry and not Carry.stow(player) then
		return
	end
	nextId += 1
	local seed = rng:NextInteger(1, 1e6)
	local fighter: Fighter = {
		id = nextId,
		character = character,
		seed = seed,
		round = 1,
		startsAt = t + AIM,
		volley = KrakenFight.volley(seed, 1),
		taps = {},
		combo = 0,
		idle = 0,
		dealt = 0,
		done = false,
		shout = nil,
	}
	-- Здоровья на бойца: за первого оно уже есть, за каждого следующего прибавляется.
	local alone = true
	for _, other in fighters do
		alone = alone and other.done
	end
	fighters[player] = fighter
	if fighting then
		if not alone then
			resize(1)
		end
	else
		fighting = true
		health, maxHealth = F.Health, F.Health
		publish()
		deadline = t + F.Length
		gate:SetAttribute("CloseAt", deadline)
	end
	player:SetAttribute("Casting", true)
	player:SetAttribute("Fighting", true)
	player:SetAttribute("CastPose", "aim")
	humanoid.Sit = false
	-- Круги тренировки у ближних аквариумов достают до кнопки ATTACK. Не выключить — тренировка
	-- отпустит персонажа посреди боя.
	Training.stop(player)
	root.Anchored = true
	stand(character, root, math.clamp(offset.Magnitude, F.Stand[1], F.Stand[2]))
	Remotes.KrakenJoin:FireClient(player, fighter.id, seed, fighter.startsAt)
end

local function onTap(player: Player, id: any, round: any, index: any, t: any)
	local fighter = fighters[player]
	if not fighter or fighter.done or fighter.id ~= id or fighter.round ~= round then
		return
	end
	local note = if typeof(index) == "number" then fighter.volley.notes[index] else nil
	if not note or fighter.taps[index] then
		return
	end
	-- Время клиента точнее (без задержки сети), но только если оно правдоподобно.
	local came = now() - fighter.startsAt
	local late = if typeof(t) == "number" then came - t else math.huge
	local most = Config.Cast.TapTolerance + math.min(player:GetNetworkPing(), Config.Cast.MaxPing)
	fighter.taps[index] = (if late >= -Config.Cast.TapTolerance and late <= most then t else came)
		- note
end

-- Прорыв и уход ----------------------------------------------------------------------------------------

-- Пока он снаружи, в люк не войти. Кто стоял на стекле, того вынесло на берег.
local function fence(on: boolean)
	local wall = gate:FindFirstChild("Fence")
	if wall and wall:IsA("BasePart") then
		wall.CanCollide = on
	end
	if not on then
		return
	end
	for _, player in Players:GetPlayers() do
		local character, root = player.Character, rootOf(player)
		if character and root and not root.Anchored then
			local offset = root.Position - CENTER
			if flat(offset).Magnitude < K.Radius + 2.6 and math.abs(offset.Y) < 18 then
				stand(character, root, F.Stand[1])
			end
		end
	end
end

local function step()
	local t = now()
	for player, fighter in fighters do
		local wait = GRACE + math.min(player:GetNetworkPing(), 0.3)
		if not fighter.done and t > fighter.startsAt + fighter.volley.closes + wait then
			throw(player, fighter)
		end
		-- Бой кончается посреди залпа, в котором уже есть попытки: оценить его раньше нельзя.
		if not fighter.done and next(fighter.taps) ~= nil and number("CloseAt") - t < 0.6 then
			hold(fighter.startsAt + fighter.volley.hits)
		end
	end
end

-- Для панели ADMIN (Systems/Admin): вылезть сейчас, проиграть, уйти. false — сейчас не выйдет.
function Kraken.call(): boolean
	if number("OpenAt") - now() < 3 then
		return false
	end
	local at = now() + 3
	gate:SetAttribute("OpenAt", at)
	gate:SetAttribute("CloseAt", at + F.Wait)
	return true
end

local function out(): boolean
	return not beaten and now() > number("OpenAt") + F.Rise and now() < number("CloseAt")
end

function Kraken.defeat(): boolean
	if not (out() and fighting) then
		return false
	end
	for _, fighter in fighters do
		fighter.dealt = math.max(fighter.dealt, F.Health)
	end
	health = 0
	publish()
	finish(true)
	return true
end

function Kraken.dismiss(): boolean
	if not out() then
		return false
	end
	gate:SetAttribute("CloseAt", now())
	return true
end

function Kraken.start()
	gate = workspace:WaitForChild("Harbor"):WaitForChild("KrakenGate")
	Remotes.KrakenJoin.OnServerEvent:Connect(onJoin)
	Remotes.KrakenTap.OnServerEvent:Connect(onTap)
	Remotes.KrakenLeave.OnServerEvent:Connect(function(player: Player, id: any)
		local fighter = fighters[player]
		if fighter and fighter.id == id then
			release(player, fighter)
		end
	end)
	local function watch(player: Player)
		-- Новый персонаж посреди боя: награда, если была, уже в профиле.
		player.CharacterAdded:Connect(function()
			local fighter = fighters[player]
			if fighter then
				release(player, fighter)
			end
		end)
	end
	Players.PlayerAdded:Connect(watch)
	for _, player in Players:GetPlayers() do
		watch(player)
	end
	Players.PlayerRemoving:Connect(function(player: Player)
		local fighter = fighters[player]
		if fighter then
			release(player, fighter)
		end
	end)

	local wait = F.First
	while true do
		fighting, beaten, health, maxHealth = false, false, 0, 0
		publish()
		local at = now() + wait
		gate:SetAttribute("Beaten", false)
		gate:SetAttribute("OpenAt", at)
		gate:SetAttribute("CloseAt", at + F.Wait)
		while now() < number("OpenAt") + 0.9 do
			task.wait(0.1)
		end
		fence(true)
		for _, player in Players:GetPlayers() do
			PlayerData.toast(player, "THE KRAKEN IS OUT!", "big")
		end
		while not beaten and now() < number("CloseAt") do
			step()
			task.wait(0.05)
		end
		if not beaten and fighting then
			finish(false)
		end
		task.wait((if beaten then F.Flee else F.Leave) + F.Close)
		fence(false)
		wait = F.Period
	end
end

return Kraken
