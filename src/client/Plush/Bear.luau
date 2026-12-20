--!strict
-- Поведение одного плюша: что он делает сейчас и что сделает дальше.
-- Не трогает модели и сервисы: на вход — обстановка (Senses), на выход — поза.
-- Поэтому всё поведение проверяется тестом src/server/Tests/PlushAnimations.luau.

local Clips = require(script.Parent.Clips)
local Rig = require(script.Parent.Rig)

type Pose = Rig.Pose
type Posture = Clips.Posture

-- wild — в зоне, shelf — на полке, carried — подобран, stolen — украден, ghost — тень.
export type Mode = "wild" | "shelf" | "carried" | "stolen" | "ghost"

export type Senses = {
	speed: number, -- студов в секунду по земле
	moveYaw: number, -- куда движется относительно модели, радианы, влево — плюс
	playerDistance: number, -- до ближайшего игрока; math.huge — рядом никого
	playerYaw: number, -- где игрок относительно модели, радианы, влево — плюс
	playerPitch: number, -- градусы, вверх — плюс
	playerIsLocal: boolean, -- это игрок за этим экраном
	threatDistance: number, -- до того, кто ближе всех
	threatApproach: number, -- с какой скоростью он приближается
	party: boolean, -- идёт плюш-шторм: все веселятся
}

-- Чем характер отличается от мишки: свои трюки и бег кубарем.
export type Kind = {
	moves: { [string]: Clips.Gesture },
	weights: { [string]: number }, -- как часто показывать трюк стоя
	rolls: number?, -- радиус бочки; nil — бегает на ножках
}

export type Bear = {
	kind: Kind,
	mode: Mode,
	posture: Posture,
	state: string, -- Idle, Move, Gesture, Carried или название перехода
	gesture: string?,
	time: number,
	stateTime: number,
	side: number,
	random: Random,
	pose: Pose, -- готовая поза
	base: Pose,
	target: Pose,
	from: Pose,
	fade: number,
	fadeTime: number,
	phase: number,
	run: number,
	roll: number, -- 0 — на ножках, 1 — катится бочком
	spin: number, -- градусы вращения бочки
	spinSpeed: number,
	spinGoal: number?,
	hopTime: number?,
	hopWait: number,
	yaw: number,
	yawSpeed: number,
	shufflePhase: number,
	shuffle: number,
	look: number,
	lookYaw: number,
	lookPitch: number,
	squash: number,
	squashSpeed: number,
	sway: number,
	swaySpeed: number,
	blinkWait: number,
	blinkTime: number?,
	blinksLeft: number,
	winkTime: number?,
	winkSide: string,
	lids: number,
	wagWait: number,
	wagTime: number?,
	nextAct: number,
	restLeft: number, -- сколько ещё сидеть
	calm: number, -- пауза между испугами
}

local Bear = {}

Bear.WALK_SPEED = 0.6 -- быстрее — уже идёт
Bear.RUN_FROM = 7 -- с этой скорости шаг переходит в бег
Bear.RUN_FULL = 12
Bear.SCARE_DISTANCE = 12
Bear.SCARE_SPEED = 11

local BLINK, WINK, HOP, WAG = 0.22, 0.55, 0.62, 1.1
local WAVE_DISTANCE = 32

local smooth = Clips.smooth

local function wrap(angle: number): number
	return (angle + math.pi) % (2 * math.pi) - math.pi
end

local function between(bear: Bear, a: number, b: number): number
	return bear.random:NextNumber(a, b)
end

function Bear.newSenses(): Senses
	return {
		speed = 0,
		moveYaw = 0,
		playerDistance = math.huge,
		playerYaw = 0,
		playerPitch = 0,
		playerIsLocal = false,
		threatDistance = math.huge,
		threatApproach = 0,
		party = false,
	}
end

local PLAIN: Kind = { moves = {}, weights = {}, rolls = nil }

function Bear.new(mode: Mode, seed: number, kind: Kind?): Bear
	local random = Random.new(seed)
	local onGround = mode == "wild"
	local self: Bear = {
		kind = kind or PLAIN,
		mode = mode,
		posture = if onGround then "stand" else "sit",
		state = if mode == "carried" or mode == "stolen" then "Carried" else "Idle",
		gesture = nil,
		time = random:NextNumber(0, 60), -- чтобы соседи не двигались хором
		stateTime = 0,
		side = 1,
		random = random,
		pose = Rig.newPose(),
		base = Rig.newPose(),
		target = Rig.newPose(),
		from = Rig.newPose(),
		fade = 1,
		fadeTime = 1,
		phase = 0,
		run = 0,
		roll = 0,
		spin = 0,
		spinSpeed = 0,
		spinGoal = nil,
		hopTime = nil,
		hopWait = 1.5,
		yaw = 0,
		yawSpeed = 0,
		shufflePhase = 0,
		shuffle = 0,
		look = 0,
		lookYaw = 0,
		lookPitch = 0,
		squash = 0,
		squashSpeed = 0,
		sway = 0,
		swaySpeed = 0,
		blinkWait = random:NextNumber(0.5, 4),
		blinkTime = nil,
		blinksLeft = 0,
		winkTime = nil,
		winkSide = "L",
		lids = 0,
		wagWait = random:NextNumber(1, 6),
		wagTime = nil,
		nextAct = random:NextNumber(0.8, 4),
		restLeft = random:NextNumber(8, 18),
		calm = 0,
	}
	return self
end

local function gestureNamed(bear: Bear, name: string?): Clips.Gesture?
	if not name then
		return nil
	end
	return bear.kind.moves[name] or Clips.GESTURES[name]
end

-- Углы, которые за трюк набирают полный оборот: назад их не раскручиваем, а идём короткой дорогой.
local TURNING = {
	Rig.INDEX.Root + 2,
	Rig.INDEX.Trick + 1,
	Rig.INDEX.Trick + 2,
	Rig.INDEX.Sword + 1,
}

-- Любая смена движения идёт через плавный переход от того, что видно сейчас.
local function enter(bear: Bear, state: string, fadeTime: number)
	Rig.copy(bear.base, bear.from)
	for _, at in TURNING do
		bear.from[at] = (bear.from[at] + 180) % 360 - 180
	end
	-- Сбили посреди трюка (в воздухе, на боку, далеко от места) — возвращаемся помягче.
	local index = Rig.INDEX
	local from = bear.from
	local away = math.abs(from[index.Root + 4])
		+ math.abs(from[index.Root + 6])
		+ math.abs(from[index.Root + 5])
		+ (math.abs(from[index.Trick + 1]) + math.abs(from[index.Trick + 2])) / 60
		+ 2 * from[index.Sword + 4]
	bear.fade = 0
	bear.fadeTime = math.max(fadeTime, math.min(0.65, 0.13 * away))
	bear.state = state
	bear.stateTime = 0
	if state ~= "Gesture" then
		bear.gesture = nil
	end
end

local function idle(bear: Bear, fadeTime: number)
	enter(bear, "Idle", fadeTime)
	bear.nextAct = between(bear, 1.2, 4)
end

function Bear.wink(bear: Bear)
	if not bear.winkTime then
		bear.winkTime = 0
		bear.winkSide = if bear.random:NextInteger(1, 2) == 1 then "L" else "R"
	end
end

-- Начать жест. false — в этой позе он невозможен.
function Bear.play(bear: Bear, name: string): boolean
	local gesture = gestureNamed(bear, name)
	if not gesture or not gesture.postures[bear.posture] then
		return false
	end
	if bear.state ~= "Idle" and bear.state ~= "Gesture" then
		return false
	end
	enter(bear, "Gesture", 0.2)
	bear.gesture = name
	bear.side = if bear.random:NextInteger(1, 2) == 1 then 1 else -1
	return true
end

-- Сменить позу: сесть, откинуться на лапки, встать. false — если сейчас занят.
function Bear.pose(bear: Bear, posture: Posture): boolean
	if bear.state ~= "Idle" or posture == bear.posture then
		return false
	end
	local from = bear.posture
	local name
	if from == "stand" then
		name = "SitDown" -- откинуться можно только сидя, поэтому сначала сесть
	elseif posture == "stand" then
		name = if from == "back" then "StandUpBack" else "StandUp"
	else
		name = if posture == "back" then "LeanBack" else "LeanForward"
	end
	enter(bear, name, 0.12)
	return true
end

local AFTER: { [string]: Posture } = {
	SitDown = "sit",
	StandUp = "stand",
	StandUpBack = "stand",
	LeanBack = "back",
	LeanForward = "sit",
	JumpUp = "stand",
	Startle = "stand",
}

-- Испугаться. Сидя — вскакивает, стоя — подпрыгивает.
function Bear.scare(bear: Bear): boolean
	if bear.mode ~= "wild" or bear.state == "JumpUp" or bear.state == "Startle" then
		return false
	end
	bear.calm = 8
	-- Уже почти встал — вскакивать с земли поздно.
	local rising = AFTER[bear.state] == "stand" and bear.stateTime > 0.5
	local low = (bear.posture ~= "stand" and not rising)
		or (bear.state == "SitDown" and bear.stateTime > 0.45)
	enter(bear, if low then "JumpUp" else "Startle", if low then 0.18 else 0.15)
	return true
end

function Bear.setMode(bear: Bear, mode: Mode)
	if bear.mode == mode then
		return
	end
	bear.mode = mode
	if mode == "carried" or mode == "stolen" then
		bear.posture = "sit"
		enter(bear, "Carried", 0.25)
	elseif mode == "wild" then
		bear.posture = "stand"
		idle(bear, 0.3)
	else
		bear.posture = "sit"
		idle(bear, 0.3)
	end
end

-- Что делать дальше ---------------------------------------------------------------

local function pick(bear: Bear, weights: { [string]: number }): string
	local names = {}
	local total = 0
	for name, weight in weights do
		total += weight
		table.insert(names, name)
	end
	table.sort(names)
	local roll = bear.random:NextNumber() * total
	for _, name in names do
		roll -= weights[name]
		if roll <= 0 then
			return name
		end
	end
	return names[#names]
end

local function canGreet(bear: Bear, senses: Senses): boolean
	if senses.playerDistance > WAVE_DISTANCE then
		return false
	end
	-- Сидя мишка не дотянется взглядом до игрока за спиной.
	return bear.posture == "stand" or math.abs(wrap(senses.playerYaw - bear.yaw)) < 2.1
end

local function act(bear: Bear, senses: Senses)
	local greet = canGreet(bear, senses)
	local close = greet and senses.playerDistance < 18
	local fun = if senses.party then 3 else 1
	local choice
	if bear.mode == "ghost" then
		choice = "Wait"
	elseif bear.posture == "stand" then
		local weights = {
			Wave = if greet then 5 else 0,
			Look = 4,
			Tilt = 2,
			HeadBob = 2 * fun,
			Hug = 2,
			Scratch = 2,
			Yawn = 1,
			Dance = 1.5 * fun,
			Wag = 1.5,
			Cheer = if close or senses.party then fun else 0,
			sit = 3,
		}
		for name, weight in bear.kind.weights do
			weights[name] = weight * fun
		end
		choice = pick(bear, weights)
	elseif bear.restLeft <= 0 and bear.mode == "wild" then
		choice = "stand"
	else
		choice = pick(bear, {
			Wave = if greet then 6 else 0,
			Wink = if close then 4 else 0,
			Look = 3,
			Tilt = 2,
			HeadBob = 2.5 * fun,
			Kick = 2.5,
			Cheer = if senses.party and bear.posture == "sit" then 3 else 0,
			Wag = 1.5,
			Hug = if bear.posture == "sit" then 1.5 else 0,
			Scratch = if bear.posture == "sit" then 2 else 0,
			Yawn = if bear.posture == "sit" then 1 else 0,
			back = if bear.posture == "sit" then 2 else 0,
			sit = if bear.posture == "back" then 1.5 else 0,
		})
	end
	if choice == "Wait" then
		bear.nextAct = between(bear, 2, 4)
	elseif choice == "Wink" then
		Bear.wink(bear)
		bear.nextAct = between(bear, 1.5, 3.5)
	elseif choice == "stand" or choice == "sit" or choice == "back" then
		if choice == "sit" and bear.posture == "stand" then
			bear.restLeft = between(bear, 10, 22)
		end
		Bear.pose(bear, choice :: Posture)
	else
		Bear.play(bear, choice)
		if choice == "Wave" and close and bear.random:NextNumber() < 0.6 then
			bear.winkTime = -0.9 -- подмигнёт посреди взмаха
			bear.winkSide = if bear.side > 0 then "R" else "L"
		end
	end
end

-- Переключения ---------------------------------------------------------------------

local function decide(bear: Bear, senses: Senses, dt: number)
	local state = bear.state
	if state == "Carried" then
		return
	end

	local moving = bear.mode == "wild" and senses.speed > Bear.WALK_SPEED
	local running = senses.speed > Bear.RUN_FROM
	bear.calm = math.max(0, bear.calm - dt)

	local scared = bear.calm <= 0
		and senses.threatDistance < Bear.SCARE_DISTANCE
		and senses.threatApproach > Bear.SCARE_SPEED

	local duration = Clips.DURATION[state]
	if duration then
		-- Испугать можно и посреди движения; если он уже встаёт, пусть встаёт.
		if scared and AFTER[state] ~= "stand" and Bear.scare(bear) then
			return
		end
		-- Если пора идти, обычный подъём ускоряется, а сидеть уже поздно.
		if moving and state ~= "JumpUp" and state ~= "Startle" then
			if AFTER[state] ~= "stand" then
				if running then
					Bear.scare(bear)
				elseif state == "SitDown" and bear.stateTime < 0.45 then
					bear.posture = "stand"
					enter(bear, "Move", 0.22)
				else
					enter(bear, if state == "LeanBack" then "StandUpBack" else "StandUp", 0.2)
				end
				return
			end
			bear.stateTime += dt * (if running then 1 else 0.5)
		end
		if bear.stateTime >= duration then
			bear.posture = AFTER[state]
			if moving then
				enter(bear, "Move", 0.18)
			else
				idle(bear, 0.2)
			end
		end
		return
	end

	if state == "Move" then
		if not moving then
			bear.squashSpeed += 5 * bear.run + 1.5 -- притормозил
			idle(bear, 0.28)
		end
		return
	end

	-- Дальше — Idle и Gesture.
	if moving then
		if bear.posture == "stand" then
			-- Прошлый переход ещё не закончился — разгоняемся мягче.
			local quick = if running then 0.2 else 0.24
			enter(bear, "Move", if bear.fade < 1 then 0.3 else quick)
		elseif running then
			Bear.scare(bear)
		else
			enter(bear, if bear.posture == "back" then "StandUpBack" else "StandUp", 0.2)
		end
		return
	end

	if scared and Bear.scare(bear) then
		return
	end

	if bear.posture ~= "stand" then
		bear.restLeft -= dt
	end

	if state == "Gesture" then
		local gesture = gestureNamed(bear, bear.gesture)
		if not gesture or bear.stateTime >= gesture.duration then
			idle(bear, 0.2)
		end
		return
	end

	bear.nextAct -= dt
	if bear.nextAct <= 0 then
		act(bear, senses)
	end
end

-- Наложения: взгляд, моргание, хвостик, пружинки --------------------------------------

local function spring(
	value: number,
	speed: number,
	goal: number,
	stiffness: number,
	damping: number,
	dt: number
): (number, number)
	speed += ((goal - value) * stiffness - speed * damping) * dt
	return value + speed * dt, speed
end

local function approach(value: number, goal: number, rate: number, dt: number): number
	return value + (goal - value) * (1 - math.exp(-rate * dt))
end

local function turn(bear: Bear, senses: Senses, dt: number)
	local gesture = gestureNamed(bear, bear.gesture)
	local goal = bear.yaw
	if bear.mode ~= "wild" then
		goal = 0
	end
	if senses.speed > Bear.WALK_SPEED and bear.mode == "wild" then
		goal = senses.moveYaw
	elseif
		gesture
		and gesture.toPlayer
		and bear.stateTime < (gesture.aimUntil or math.huge)
		and senses.playerDistance < WAVE_DISTANCE * 1.5
	then
		if bear.mode == "wild" then
			goal = senses.playerYaw
		else
			goal = math.clamp(senses.playerYaw, -1.2, 1.2)
		end
	end
	-- Критически затухающая пружина: поворачивается быстро и без качания.
	local stiffness = if bear.state == "Move" then 160 else 60
	local difference = wrap(goal - bear.yaw)
	bear.yawSpeed += (difference * stiffness - bear.yawSpeed * 2 * math.sqrt(stiffness)) * dt
	bear.yawSpeed = math.clamp(bear.yawSpeed, -9, 9)
	bear.yaw = wrap(bear.yaw + bear.yawSpeed * dt)
end

local function overlays(bear: Bear, senses: Senses, dt: number)
	local pose = bear.pose
	local gesture = gestureNamed(bear, bear.gesture)

	-- Взгляд на игрока.
	local yaw = wrap(senses.playerYaw - bear.yaw)
	local interested = (bear.state == "Idle" or bear.state == "Gesture")
		and bear.mode ~= "ghost"
		and senses.playerDistance < 24
		and math.abs(yaw) < 2
		and not (gesture and gesture.freeHead)
		and (bear.time % 9 < 6 or gesture ~= nil)
	bear.look = approach(bear.look, if interested then 1 else 0, 5, dt)
	if interested then
		bear.lookYaw = approach(bear.lookYaw, math.clamp(math.deg(yaw), -60, 60), 9, dt)
		bear.lookPitch = approach(bear.lookPitch, math.clamp(senses.playerPitch, -18, 22), 9, dt)
	end
	Rig.add(
		pose,
		"Head",
		bear.lookPitch * 0.7 * bear.look,
		bear.lookYaw * 0.72 * bear.look,
		bear.lookYaw * 0.08 * bear.look
	)
	Rig.add(pose, "Chest", 0, bear.lookYaw * 0.2 * bear.look, 0)

	-- Переступает, когда поворачивается на месте.
	local turning = if bear.state == "Move"
			or bear.mode ~= "wild" and bear.posture == "stand"
		then 0
		else math.min(1, math.abs(bear.yawSpeed) / 1.6)
	bear.shufflePhase += math.min(math.abs(bear.yawSpeed), 4) * 3.4 * dt
	if bear.state ~= "Idle" and bear.state ~= "Gesture" then
		turning = 0
	end
	bear.shuffle = approach(bear.shuffle, turning, 10, dt)
	if bear.shuffle > 0.005 then
		Clips.shuffle(pose, bear.posture, bear.shufflePhase, bear.shuffle)
	end

	-- Пружинка приземления и мягкое запаздывание глазури, ушек и хвостика.
	bear.squash, bear.squashSpeed = spring(bear.squash, bear.squashSpeed, 0, 190, 13, dt)
	bear.squash = math.clamp(bear.squash, -0.6, 1)
	Clips.squash(pose, bear.squash, bear.posture == "stand")
	local index = Rig.INDEX
	local tilt = pose[index.Body + 3] + pose[index.Chest + 3] + pose[index.Head + 3]
	bear.sway, bear.swaySpeed = spring(bear.sway, bear.swaySpeed, tilt, 120, 12, dt)
	local lag = math.clamp(bear.sway - tilt, -14, 14)
	Rig.add(pose, "Hair", 0, 0, lag * 0.8)
	Rig.add(pose, "EarL", 0, 0, lag * 0.35)
	Rig.add(pose, "EarR", 0, 0, lag * 0.35)

	-- Хвостик.
	if bear.wagTime then
		bear.wagTime += dt
		local t = bear.wagTime
		local w = smooth(0, 0.2, t) * (1 - smooth(WAG - 0.3, WAG, t))
		Rig.add(pose, "Tail", 0, 22 * w * math.sin(t * 19), 0)
		if t >= WAG then
			bear.wagTime = nil
			bear.wagWait = between(bear, 2.5, 8)
		end
	else
		bear.wagWait -= dt
		if bear.wagWait <= 0 and bear.mode ~= "ghost" then
			bear.wagTime = 0
		end
	end

	-- Моргание, иногда двойное.
	local blink = 0
	if bear.blinkTime then
		bear.blinkTime += dt
		blink = smooth(0, 0.07, bear.blinkTime) * (1 - smooth(0.11, BLINK, bear.blinkTime))
		if bear.blinkTime >= BLINK then
			bear.blinksLeft -= 1
			bear.blinkTime = if bear.blinksLeft > 0 then 0 else nil
			bear.blinkWait = between(bear, 1.8, 5)
		end
	else
		bear.blinkWait -= dt
		if bear.blinkWait <= 0 and not bear.winkTime then
			bear.blinkTime = 0
			bear.blinksLeft = if bear.random:NextNumber() < 0.18 then 2 else 1
		end
	end

	-- Подмигивание: один глаз, голова чуть набок.
	local wink = 0
	if bear.winkTime then
		bear.winkTime += dt
		wink = smooth(0, 0.11, bear.winkTime) * (1 - smooth(0.36, WINK, bear.winkTime))
		local lean = if bear.winkSide == "L" then 1 else -1
		Rig.add(pose, "Head", 2 * wink, 0, 8 * wink * lean)
		if bear.winkTime >= WINK then
			bear.winkTime = nil
			bear.blinkWait = math.max(bear.blinkWait, 0.6)
		end
	end

	local sleepy = if bear.mode == "ghost" then 0.35 else 0
	if gesture and gesture.lids then
		sleepy = math.max(sleepy, gesture.lids(bear.stateTime, gesture.duration))
	end
	bear.lids = approach(bear.lids, sleepy, 16, dt)
	local both = math.max(blink, bear.lids)
	Rig.closeLid(pose, "L", math.max(both, if bear.winkSide == "L" then wink else 0))
	Rig.closeLid(pose, "R", math.max(both, if bear.winkSide == "R" then wink else 0))
end

-- Бег кубарем: завалился набок и катится, как бочка. Остановка — только на целом обороте.
local function barrel(bear: Bear, senses: Senses, dt: number)
	local radius = bear.kind.rolls
	if not radius then
		return
	end
	local rolling = bear.state == "Move" and bear.run > 0.35
	bear.roll = math.clamp(bear.roll + (if rolling then 3.2 else -2.6) * dt, 0, 1)
	if rolling then
		bear.spinGoal = nil
		local speed = math.min(math.deg(senses.speed / radius), 1000) * bear.roll
		bear.spinSpeed = approach(bear.spinSpeed, speed, 9, dt)
		bear.spin = (bear.spin + bear.spinSpeed * dt) % 360
	elseif bear.spin ~= 0 or bear.spinSpeed ~= 0 then
		local goal = bear.spinGoal or math.ceil((bear.spin + bear.spinSpeed / 8) / 360) * 360
		bear.spinGoal = goal
		bear.spin, bear.spinSpeed = spring(bear.spin, bear.spinSpeed, goal, 64, 16, dt)
		if math.abs(goal - bear.spin) < 0.2 and math.abs(bear.spinSpeed) < 4 then
			bear.spin, bear.spinSpeed, bear.spinGoal = 0, 0, nil
		end
	end
	local w = smooth(0, 1, bear.roll)
	Rig.add(bear.pose, "Trick", 0, bear.spin, 90 * w)
	for _, side in { "L", "R" } do
		Rig.put(bear.pose, "Arm" .. side, w, 6, 0, 168)
		Rig.put(bear.pose, "Fore" .. side, w, 8, 0, 0)
	end
end

-- Один кадр. Возвращает готовую позу (та же таблица на каждом кадре).
function Bear.step(bear: Bear, senses: Senses, frameTime: number): Pose
	local dt = math.clamp(frameTime, 0, 0.05)
	bear.time += dt
	bear.stateTime += dt
	decide(bear, senses, dt)
	turn(bear, senses, dt)

	local target = bear.target
	Rig.clear(target)
	local state = bear.state
	local duration = Clips.DURATION[state]
	if duration then
		Clips.transition(target, state, math.min(1, bear.stateTime / duration))
	elseif state == "Move" then
		local speed = senses.speed
		bear.run = approach(bear.run, smooth(Bear.RUN_FROM - 2, Bear.RUN_FULL, speed), 7, dt)
		-- Шаг подстраивается под скорость, чтобы ножки не скользили по земле.
		local stride = math.clamp(1.05 + speed * 0.26, 1.3, 6.5)
		local cadence = math.min(speed / stride, 2.4)
		if bear.hopTime then
			-- В полёте ножки не перебирают по воздуху, а ждут земли.
			local u = bear.hopTime / HOP
			cadence *= 1 - 0.85 * smooth(0, 0.25, u) * (1 - smooth(0.75, 1, u))
		end
		bear.phase += 2 * math.pi * cadence * dt
		if bear.hopTime then
			bear.hopTime += dt
			if bear.hopTime >= HOP then
				bear.hopTime = nil
				bear.hopWait = between(bear, 1.2, 3.2)
			end
		elseif bear.run > 0.6 and not bear.kind.rolls then
			bear.hopWait -= dt
			if bear.hopWait <= 0 then
				bear.hopTime = 0
			end
		end
		local hop = bear.hopTime
		Clips.move(target, bear.phase, bear.run, if hop then hop / HOP else nil)
	elseif state == "Carried" then
		if bear.mode == "stolen" then
			Clips.stolen(target, bear.time)
		else
			Clips.carried(target, bear.time)
		end
	elseif bear.mode == "ghost" then
		Clips.ghost(target, bear.time)
	else
		Clips.idle(target, bear.posture, bear.time)
		local gesture = gestureNamed(bear, bear.gesture)
		if gesture then
			gesture.play(target, bear.posture, bear.stateTime, gesture.duration, bear.side)
			if gesture.spin then
				bear.yaw = wrap(bear.yaw + math.rad(gesture.spin(bear.stateTime)) * dt)
			end
		end
		Clips.plant(target, bear.posture)
	end
	if state ~= "Move" then
		bear.run = approach(bear.run, 0, 7, dt)
		bear.hopTime = nil
	end

	bear.fade = math.min(1, bear.fade + dt / bear.fadeTime)
	Rig.lerp(bear.from, target, smooth(0, 1, bear.fade), bear.base)
	Rig.copy(bear.base, bear.pose)
	overlays(bear, senses, dt)
	barrel(bear, senses, dt)
	if bear.kind == PLAIN then
		Rig.clearFace(bear.pose) -- у других плюшей своё тело, лапки обходят его сами
	end
	Rig.ground(bear.pose)
	bear.pose[Rig.INDEX.Root + 2] += math.deg(bear.yaw)
	return bear.pose
end

return Bear
