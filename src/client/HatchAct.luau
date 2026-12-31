--!strict
-- Что делает рыбак, пока вылупляется рыба: яйцо подлетает — он отскакивает и пригибается, руки в
-- стороны, глаз не сводит с яйца; на каждой трещине отпрыгивает ещё, перед раскрытием тянется к
-- нему и замирает. Вылупилась — радуется, разбегается, прыгает, хватает рыбу одной рукой, а
-- приземлившись, берёт её второй и держит в двух руках. Одно и то же для яйца из моря
-- (client/HaulScene) и яйца Кракена (client/KrakenPrize). Стойки и пружины — client/HatchPose,
-- хват — shared/FishHold, щепки и песок из-под ног — client/GroundFx.
-- Разбег и прыжок снимает своя камера (shot): резкая смена кадра, она летит перед ним у самой земли
-- и подпрыгивает на каждый его шаг, а с толчка смотрит снизу вверх, как он тянется к рыбе. Начинает и кончает он там же, где стоял: корень с места не сходит.

local BodyRig = require(script.Parent.BodyRig)
local Footsteps = require(script.Parent.Controllers.Footsteps)
local FishHold = require(game:GetService("ReplicatedStorage").Shared.FishHold)
local GroundFx = require(script.Parent.GroundFx)
local HatchPose = require(script.Parent.HatchPose)
local Poses = require(script.Parent.Controllers.Poses)
local Sprites = require(script.Parent.Sprites)
local Suspense = require(script.Parent.Suspense)
local Ui = require(script.Parent.Ui)

local HatchAct = {}

-- Всё в системе корня: −Z — вперёд, на камеру; +X — вправо от него (на экране слева).
local AWAY = Vector3.new(0.93, 0, 0.36) -- куда отскакивает от яйца
local SCREEN = Vector3.new(-0.925, 0, -0.38) -- вправо на экране
local CHEAT, FACING = 0.42, 1.2 -- поворот к яйцу: вполоборота к камере и прямо на него
local GAP = 3.1 -- от скорлупы до рыбака
local START, HIGH = 3, 2.3 -- откуда прыгает за рыбой и на какую высоту
local MEET = 0.5 -- на какой доле прыжка ладонь касается рыбы
HatchAct.BASE = 1.3 -- на такой высоте над землёй висит низ яйца

type Phase = {
	act: string,
	time: number?, -- nil — остаётся так, пока не скажут другое
	mood: string?,
	to: Vector3?,
	yaw: number?,
	height: number?, -- прыжок
	run: boolean?,
	hit: number?, -- приземлился: присел сильнее, пыль из-под ног
	enter: (() -> ())?,
	frame: ((u: number) -> ())?,
}

export type Options = {
	sound: (name: string, speed: number) -> (), -- whoosh, slam, step
	shake: (power: number) -> (),
}

export type Frame = { center: Vector3, bottom: number, high: number, wide: number }

export type Act = {
	state: HatchPose.State,
	-- Где сейчас яйцо (в мире), его радиус и высота. Зовётся каждый кадр.
	watch: (at: Vector3, radius: number, high: number) -> (),
	startle: () -> (), -- яйцо летит на него
	knock: (strong: number) -> (), -- толчок изнутри
	crack: () -> (), -- трещина
	tension: (k: number) -> (), -- доля времени до раскрытия
	-- Раскрылось: model — рыба, уже в полном размере, from — откуда вылетает.
	release: (model: Model, hold: FishHold.Hold, from: Vector3) -> (),
	step: (dt: number) -> (),
	-- Камера разбега и прыжка, в мире; nil — снимать общим планом по frame().
	shot: () -> (CFrame?, number),
	cuts: () -> number, -- сколько раз сменился кадр: число выросло — камеру ставим сразу, без перелёта
	-- Что должно быть в кадре, в мире: середина, низ, высота и ширина.
	frame: () -> Frame,
	caught: () -> boolean, -- рыба уже схвачена, он приземлился
	held: () -> boolean, -- и держит её в двух руках
	stop: () -> (),
}

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- nil — у персонажа нет скелета R15 (старый R6): сцена обходится без сценки.
function HatchAct.new(character: Model, root: BasePart, options: Options): Act?
	local rig = BodyRig.of(character)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not (rig and humanoid) then
		return nil
	end
	local state = HatchPose.new()
	local home = root.CFrame
	local ground = -humanoid.HipHeight - root.Size.Y / 2
	local shoulders = rig.Root.c0.Position.Y
		- rig.Root.c1.Position.Y
		+ rig.Waist.c0.Position.Y
		- rig.Waist.c1.Position.Y
		+ rig.RightShoulder.c0.Position.Y

	local queue: { Phase } = { { act = "stand" } }
	local phase, passed = queue[1], 0
	local from, yawFrom = Vector3.zero, 0
	local egg, radius, tall = home.Position, 2, 5
	local mode = "egg" -- egg, fish, held
	local tiltGoal: number, tiltSpeed: number, tiltAt: number = 0, 0, 0
	local shakeAt, shakes = 1.2, 0 -- когда головой быстро качнёт влево-вправо
	local hushed, proudAt = false, 0
	local display = CFrame.identity -- где висит рыба, в системе корня
	local popAt, popFrom = 0, Vector3.zero
	-- кадр: края вдоль экрана, верх и низ над землёй
	local lo, hi = -4.5, 2.5
	local top: number, bottom: number = 6, 0
	local fresh = true
	-- Своя камера разбега: где она и на сколько просела от последнего шага.
	local film: { cf: CFrame, fov: number }? = nil
	local cuts, blend, wide = 0, 0, 4
	local steps, dip, dipV, roll, rollV, punch = 0, 0, 0, 0, 0, 0
	local stopped = false

	local function world(at: Vector3): Vector3
		return home * at
	end

	-- Из-под ног при толчке и приземлении.
	local skip: { Instance } = { character }
	local function dust(power: number)
		local feet = world(Vector3.new(state.at.X, ground, state.at.Z))
		local under = GroundFx.land(feet, power, skip)
		Footsteps.hit(root, under.kind, 0.9 + 0.7 * power)
	end

	local function start(one: Phase)
		phase, passed = one, 0
		from, yawFrom = state.at, state.yaw
		HatchPose.set(state, one.act)
		if one.mood then
			state.mood = one.mood
		end
		if one.hit then
			HatchPose.kick(state, "hipY", 5 * one.hit)
			HatchPose.kick(state, "chestP", -3 * one.hit)
			dust(one.hit)
			options.shake(0.1 + 0.16 * one.hit)
			if one.hit > 0.7 then
				options.sound("slam", 1.5 - 0.35 * one.hit)
			end
			dipV -= 3 * one.hit
		end
		if one.enter then
			one.enter()
		end
	end

	local function play(list: { Phase })
		queue = list
		start(table.remove(queue, 1) :: Phase)
	end

	-- Место рядом с яйцом: чем оно больше, тем дальше.
	local function spot(): Vector3
		return AWAY * math.min(radius + GAP, 10.8)
	end

	local function hop(height: number, seconds: number, hit: number): { Phase }
		return {
			{ act = "dip", time = 0.09 },
			{
				act = "air",
				time = seconds,
				to = spot(),
				yaw = CHEAT,
				height = height,
				enter = function()
					options.sound("whoosh", 1.5)
				end,
			},
			{ act = "land", time = 0.24, hit = hit },
			{ act = "awe", mood = "wow" },
		}
	end

	local self = {} :: Act
	self.state = state

	self.watch = function(at: Vector3, size: number, high: number)
		egg, radius, tall = at, size, high
	end

	self.startle = function()
		GroundFx.ready(world(Vector3.new(state.at.X, ground, state.at.Z)), 12, skip)
		Poses.hatch[character] = state -- до этого тело ведёт прежняя поза
		local list = hop(1.7, 0.4, 0.9)
		table.insert(list, 1, { act = "brace", time = 0.2, mood = "fright" })
		play(list)
		-- Над головой вспыхивает «ой!»: короткие искры веером.
		local head = character:FindFirstChild("Head")
		if head and head:IsA("BasePart") then
			Sprites.pop(
				head.CFrame * CFrame.new(0, 1, 0),
				Vector3.one * 0.3,
				"glint",
				9,
				{ Color3.fromRGB(255, 236, 140), Ui.WHITE },
				{
					SpreadAngle = Vector2.new(75, 75),
					Speed = NumberRange.new(7, 11),
					Drag = 6,
					Lifetime = NumberRange.new(0.35, 0.6),
					Size = Sprites.swell(0.55),
				}
			)
		end
	end

	self.knock = function(strong: number)
		if phase.act ~= "awe" then
			return
		end
		HatchPose.kick(state, "chestP", 2.5 + 3 * strong)
		HatchPose.kick(state, "hipZ", 2 + 2 * strong)
		HatchPose.kick(state, "R", Vector3.new(-5, 9, 0) * (0.5 + 0.5 * strong))
		HatchPose.kick(state, "L", Vector3.new(5, 9, 0) * (0.5 + 0.5 * strong))
		tiltGoal = -tiltGoal
		tiltSpeed += (if tiltGoal > 0 then 3 else -3) * (0.6 + strong)
	end

	self.crack = function()
		local list = hop(0.9, 0.27, 0.55)
		list[1] = { act = "flinch", time = 0.15, mood = "fright" }
		play(list)
	end

	self.tension = function(k: number)
		state.shiver = 0.9 * Suspense.tremble(k)
		if k > Suspense.HUSH - 0.05 and not hushed and phase.act == "awe" then
			hushed = true
			play({ { act = "hush", mood = "hush" } })
		end
	end

	self.release = function(model: Model, hold: FishHold.Hold, popped: Vector3)
		mode = "fish"
		state.shiver = 0
		local arm = hold.arm
		-- Точка встречи: там окажется правая ладонь в верхней части прыжка.
		local at = AWAY * START * (1 - MEET)
		local yaw = FACING * (1 - smooth(MEET))
		local palm = Vector3.new(0, shoulders + HIGH + 0.05, 0)
			+ CFrame.Angles(0, yaw, 0) * (Vector3.new(0.55, 2.15, -0.25) * arm)
		display = CFrame.new(at + palm)
		popAt, popFrom = os.clock(), home:PointToObjectSpace(popped)
		local fish: HatchPose.Fish = {
			model = model,
			hold = hold,
			float = CFrame.new(popped),
			grab = 0,
			both = 0,
			bob = 0,
		}
		state.fish = fish
		local weight = math.clamp((hold.size.X * hold.size.Y * hold.size.Z) ^ (1 / 3) / 8, 0.15, 1)
		local caught = false
		wide = math.clamp(hold.size.X, 2, 9)
		play({
			{
				act = "blast",
				time = 0.34,
				mood = "shut",
				to = state.at * Vector3.new(1, 0, 1) + AWAY * 0.7,
				yaw = CHEAT,
			},
			{ act = "awe", time = 0.26, mood = "wow" },
			{
				act = "joy",
				time = 0.42,
				mood = "joy",
				to = state.at * Vector3.new(1, 0, 1) + AWAY * 2.6, -- отскочил для разбега
				height = 0.9,
			},
			{ act = "dip", time = 0.14, hit = 0.6 },
			{
				act = "run",
				time = math.clamp((state.at.Magnitude + 2.6 - START) / 11, 0.6, 0.95),
				to = AWAY * START,
				yaw = FACING,
				run = true,
				enter = function()
					cuts += 1
					blend, steps = 0, 0
					state.stride = 0
					film = { cf = CFrame.identity, fov = 66 }
				end,
			},
			{ act = "gather", time = 0.13, hit = 0.5 },
			{
				act = "reach",
				time = 0.66,
				to = Vector3.zero,
				yaw = 0,
				height = HIGH,
				enter = function()
					options.sound("whoosh", 1.1)
					options.shake(0.3)
					dust(1.1)
				end,
				frame = function(u: number)
					fish.grab = math.clamp((u - MEET + 0.12) / 0.2, 0, 1)
					if u >= MEET and not caught then
						caught = true
						options.sound("step", 1.5)
						options.shake(0.3 + 0.4 * weight)
						punch = 1
						local touch = world(display.Position)
						Sprites.ring(
							touch,
							workspace.CurrentCamera.CFrame.LookVector,
							4.5,
							Color3.fromRGB(255, 232, 150),
							0.4
						)
						Sprites.pop(
							CFrame.new(touch),
							Vector3.one * 0.6,
							"glint",
							14,
							{ Color3.fromRGB(255, 226, 120), Ui.WHITE },
							{
								SpreadAngle = Vector2.new(180, 180),
								Speed = NumberRange.new(5, 11),
								Drag = 4,
								Lifetime = NumberRange.new(0.4, 0.8),
								Size = Sprites.swell(0.5),
							}
						)
					end
				end,
			},
			{
				act = "clasp",
				time = 0.34,
				hit = 0.8 + 0.6 * weight,
				mood = "joy",
				enter = function()
					fish.grab = 1
					mode = "held"
					film = nil
					cuts += 1
					fresh = true
					options.shake(0.25 + 0.7 * weight)
				end,
			},
			{
				act = "proud",
				mood = "smile",
				enter = function()
					proudAt = state.clock
					state.shiver = if hold.over then 0.35 * weight else 0
				end,
			},
		})
	end

	local function gaze(t: number)
		local fish = state.fish
		if mode == "egg" then
			-- Головой быстро качает влево-вправо: не верит глазам.
			if t > shakeAt and phase.act == "awe" then
				shakes = 0.55
				shakeAt = t + 1.1 + math.random() * 0.7
			end
			local wag = math.sin(t * 24) * 0.42 * smooth(shakes / 0.25) * radius
			state.look = egg + home:VectorToWorldSpace(SCREEN * wag) + Vector3.new(0, 0.1 * tall, 0)
			return
		end
		if not fish then
			return
		end
		local body = fish.model:GetPivot().Position
		-- С рыбой в руках поглядывает то на неё, то на зрителя.
		local toCamera = phase.act == "proud" and (state.clock - proudAt) % 2.3 > 0.75
		if phase.run and passed < (phase.time or 0) * 0.8 then
			-- На бегу камера у самых ног: задранной головы не видно, поэтому смотрит вперёд.
			body = Vector3.new(
				body.X,
				math.min(body.Y, world(Vector3.new(0, shoulders + 0.9, 0)).Y),
				body.Z
			)
		end
		state.look = if toCamera then workspace.CurrentCamera.CFrame.Position else body
	end

	self.step = function(dt: number)
		if stopped then
			return
		end
		local t = state.clock
		-- Наверху прыжка время чуть тянется: видно, как ладонь берёт рыбу.
		local u = if phase.time then math.min(1, passed / phase.time) else 1
		local rate = if phase.act == "reach" and u > MEET - 0.08 and u < MEET + 0.1 then 0.3 else 1
		passed += dt * rate
		u = if phase.time then math.min(1, passed / phase.time) else math.min(1, passed / 0.3)
		local goal = phase.to
		if goal then
			local k = if phase.height or phase.run then u else smooth(u)
			local flat = (from * Vector3.new(1, 0, 1)):Lerp(goal, k)
			local up = if phase.height then 4 * phase.height * u * (1 - u) else 0
			state.at = flat + Vector3.new(0, up + from.Y * (1 - u), 0)
		else
			state.at *= Vector3.new(1, math.exp(-25 * dt), 1)
		end
		if phase.yaw then
			state.yaw = yawFrom + (phase.yaw - yawFrom) * smooth(u)
		end
		local running = if phase.run then 1 else 0
		state.run += (running - state.run) * (1 - math.exp(-22 * dt))
		if phase.run then
			state.stride += dt * 3.3
			-- Стопа встала: шаг слышно, из-под него летит, и камеру подбрасывает.
			local footfall = math.floor(state.stride * 2) + 1
			if footfall > steps then
				steps = footfall
				local side = if footfall % 2 == 1 then -1 else 1
				local way = home:VectorToWorldSpace(-AWAY.Unit)
				local foot = world(Vector3.new(state.at.X, ground, state.at.Z)) + way * 0.5
				local under = GroundFx.step(foot, way, 1.15, skip)
				Footsteps.hit(root, under.kind, 1.5)
				options.shake(0.22)
				dipV -= 4.4
				rollV += side * 0.75
			end
		end
		if phase.frame then
			phase.frame(u)
		end
		if phase.time and passed >= phase.time then
			local following = table.remove(queue, 1)
			if following then
				if phase.height then
					state.at *= Vector3.new(1, 0, 1)
				end
				start(following)
			end
		end

		-- Наклоны головы: рывком на новую сторону, с перелётом.
		shakes = math.max(0, shakes - dt)
		if t > tiltAt then
			tiltAt = t + 0.45 + math.random() * 0.7
			local side = if tiltGoal > 0 then -1 else 1
			tiltGoal = side
				* (
					if phase.act == "awe"
							or phase.act == "hush"
							or phase.act == "proud"
						then 0.08 + math.random() * 0.13
						else 0.02
				)
			if phase.act == "awe" then
				-- Пританцовывает на полусогнутых.
				HatchPose.kick(state, "hipY", 1.6)
				HatchPose.kick(state, "hipX", side * 1.1)
				HatchPose.kick(state, "R", Vector3.new(0, 2.5, 0))
				HatchPose.kick(state, "L", Vector3.new(0, 2.5, 0))
			end
		end
		local slice = math.min(dt, 0.05)
		tiltSpeed += ((tiltGoal - state.tilt) * 260 - tiltSpeed * 17) * slice
		state.tilt += tiltSpeed * slice

		-- Рыба: выскочила из скорлупы, повисла и покачивается, ждёт.
		local fish = state.fish
		if fish then
			local s = os.clock() - popAt
			local k = 1 - (1 - math.clamp(s / 0.55, 0, 1)) ^ 3
			local at = popFrom:Lerp(display.Position, k)
				+ Vector3.new(0, math.sin(k * math.pi) * 0.9 + math.sin(s * 3.1) * 0.14 * k, 0)
			-- Показывается вполоборота, а к прыжку разворачивается так, как ляжет в руки.
			local turned = smooth((s - 1) / 0.5)
			local show = CFrame.Angles(0, -0.42 + math.sin(s * 1.6) * 0.45, 0)
			local ready = fish.hold.at.Rotation
			fish.float = home
				* (CFrame.new(at) * show:Lerp(ready, turned) * CFrame.new(-fish.hold.belly.middle))
			if mode == "held" then
				fish.both = math.min(1, fish.both + dt / 0.36)
			end
			if phase.act == "proud" then
				-- Подкидывает её на руках: сначала сильно, потом тише.
				local p = state.clock - proudAt
				fish.bob = math.abs(math.sin(p * 5)) * 0.3 * math.exp(-0.9 * p)
			end
		end
		gaze(t)
		HatchPose.step(state, dt)
		HatchPose.emote(character, state, dt)

		-- Камера разбега.
		local slack = math.min(dt, 0.04)
		dipV += (-dip * 520 - dipV * 20) * slack
		dip += dipV * slack
		rollV += (-roll * 420 - rollV * 17) * slack
		roll += rollV * slack
		punch *= math.exp(-7 * dt)
		if film then
			local floor = Vector3.new(0, ground, 0)
			local way = -AWAY.Unit
			local level = state.at * Vector3.new(1, 0, 1)
			if phase.act ~= "run" or u > 0.6 then
				blend = math.min(1, blend + dt / 0.34)
			end
			local k = smooth(blend)
			-- Летит перед ним у самых досок…
			local eyeRun = level + way * 5.8 + floor + Vector3.new(0, 1.75, -1.7)
			local aimRun = level + floor + Vector3.new(0, 3.05, 0)
			-- …а под рыбой останавливается и задирает голову.
			local eyeJump = floor
				+ way * (1.6 + 0.4 * wide)
				+ Vector3.new(0, 0.95, -(3.4 + 0.45 * wide))
			local chest = state.at + floor + Vector3.new(0, 3.4, 0)
			local aimJump = chest:Lerp(display.Position, 0.46)
			local cf = CFrame.lookAt(
				world(eyeRun:Lerp(eyeJump, k)),
				world(aimRun:Lerp(aimJump, k)),
				home.UpVector
			)
			film.cf = cf
				* CFrame.Angles(0, 0, roll + 0.07 * (1 - k) - 0.05 * k)
				* CFrame.new(0, dip, 0)
			film.fov = 66 + 8 * k - 9 * punch
		end

		-- Кадр.
		local wantLo, wantHi, wantTop, wantLow = -4.5, 2.5, 6.4, 0.9
		local me = state.at:Dot(SCREEN)
		if mode == "egg" then
			wantLo, wantHi = -(math.min(radius + GAP, 10.8) + 2.3), radius + 0.4
			wantTop = math.max(6.2, HatchAct.BASE + tall + 0.3)
			wantLow = -0.2
		else
			local hold = (fish :: HatchPose.Fish).hold
			local half = hold.size.X / 2
			if mode == "fish" then
				local x = display.Position:Dot(SCREEN)
				wantLo = math.min(me - 1.8, x - half)
				wantHi = math.max(me + 1.8, x + half)
				wantTop = display.Position.Y - ground + hold.size.Y
				wantLow = -0.2
			else
				wantLow = 1.7
				wantHi = math.max(2.2, half + 0.3)
				wantLo = -wantHi
				if hold.over then
					wantTop = shoulders + 2.25 * hold.arm - ground + hold.size.Y
					wantLow = 1.6
				end
			end
		end
		local k = if fresh then 1 else 1 - math.exp(-5.5 * dt)
		fresh = false
		lo += (wantLo - lo) * k
		hi += (wantHi - hi) * k
		top += (wantTop - top) * k
		bottom += (wantLow - bottom) * k
	end

	self.shot = function(): (CFrame?, number)
		if film then
			return film.cf, film.fov
		end
		return nil, 0
	end

	self.cuts = function()
		return cuts
	end

	self.frame = function()
		local center = world(SCREEN * (lo + hi) / 2)
		local floor = home.Position.Y + ground
		return {
			center = Vector3.new(center.X, 0, center.Z),
			bottom = floor + bottom,
			high = top - bottom,
			wide = hi - lo,
		}
	end

	self.caught = function()
		return mode == "held"
	end

	self.held = function()
		return mode == "held" and phase.act == "proud"
	end

	self.stop = function()
		stopped = true
		state.on = false
		state.fish = nil
		HatchPose.calm(character, state)
	end
	return self
end

return HatchAct
