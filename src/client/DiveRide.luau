--!strict
-- Дорога поплавка под водой (Controllers/Cast): удар о воду, нырок вместе с камерой и погружение.
--   plunge — поплавок пробивает поверхность, камера ныряет за ним в настоящее море, вокруг столб
--            пузырей; пузыри закрывают кадр, и за ними уже ущелье (client/DiveScene) в том же ракурсе.
--   play   — камера у самого поплавка, потом рывком облетает его и отъезжает: видно всё ущелье. На
--            воротах секций она наклоняется и подаётся вперёд, поплавок делает бочку, а за ним всю
--            дорогу вьётся двойная спираль пузырей. У дна всё стихает, снизу выплывает гнездо.

local BandFx = require(script.Parent.BandFx)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local DiveMoods = require(script.Parent.DiveMoods)
local DiveScene = require(script.Parent.DiveScene)
local Egg = require(script.Parent.Egg)
local Fishing = require(game:GetService("ReplicatedStorage").Shared.Fishing)
local Lure = require(script.Parent.Lure)
local ScreenBits = require(script.Parent.ScreenBits)
local ScreenFx = require(script.Parent.ScreenFx)
local Sprites = require(script.Parent.Sprites)
local Ui = require(script.Parent.Ui)

local DiveRide = {}

local WATER = Config.Harbor.WaterLevel
local INTRO = 1.7 -- секунд камера облетает поплавок и отъезжает
local FOAM = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(196, 240, 255) }

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Нырок --------------------------------------------------------------------------------------------

export type Plunge = {
	hook: Lure.Lure,
	from: Vector3, -- где поплавок завис
	land: Vector3, -- точка на воде
	band: string,
	bits: Frame, -- слой частиц экрана
	cover: Frame,
	alive: () -> boolean,
	view: (frame: (dt: number) -> ()) -> (),
	fall: (at: Vector3, dt: number) -> (), -- комета летит до самой воды
	hit: () -> (),
}

-- Пузыри поднимаются во весь экран.
local function wipe(bits: Frame, count: number)
	local size = bits.AbsoluteSize
	ScreenBits.burst(bits, Vector2.new(size.X / 2, size.Y * 1.12), {
		sprite = "bubble",
		count = count,
		colors = FOAM,
		size = { 70, 330 },
		speed = { 1100, 2300 },
		life = { 0.55, 0.95 },
		angle = 90,
		spread = 12,
		drag = 0.7,
		area = Vector2.new(size.X * 1.1, size.Y * 0.3),
	})
end

local DROP, SINK = 0.24, 0.95 -- падает, тонет
function DiveRide.plunge(stage: Plunge)
	local camera = workspace.CurrentCamera
	local hook, land = stage.hook, stage.land
	local clock = 0
	local struck, under, covered = false, false, false
	local column: BasePart? = nil
	local eyeAt = camera.CFrame.Position
	local fog = DiveMoods.of(1, 1).fog
	stage.cover.BackgroundColor3 = fog:Lerp(Ui.WHITE, 0.25)

	stage.view(function(dt: number)
		clock += math.min(dt, 0.1)
		local t = clock - DROP
		local at: Vector3
		if t < 0 then
			local u = clock / DROP
			at = stage.from:Lerp(land, u * u)
			stage.fall(at, dt)
		else
			-- Вода тормозит: рывок вглубь и плавное скольжение.
			at = land
				- Vector3.new(0, 17 * (1 - math.exp(-2.1 * t)), 0)
				+ Vector3.new(math.sin(t * 9) * 0.35 * math.min(t * 3, 1), 0, 0)
		end
		hook.place(
			CFrame.new(at)
				* CFrame.Angles(
					0,
					math.pi + 9 * math.max(t, 0) * math.exp(-2 * math.max(t, 0)),
					0.12 * math.sin(clock * 11)
				),
			1
		)
		if t >= 0 and not struck then
			struck = true
			stage.hit()
			BandFx.splash(Vector3.new(land.X, WATER + 0.4, land.Z), stage.band)
			local part = Sprites.ghost(CFrame.new(at), Vector3.new(2.4, 1, 2.4))
			column = part
			for i, color in FOAM do
				Sprites.emitter(part, "bubble", {
					Rate = 90,
					Color = ColorSequence.new(color),
					Shape = Enum.ParticleEmitterShape.Sphere,
					ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
					SpreadAngle = Vector2.new(50, 50),
					Speed = NumberRange.new(3, 13),
					Acceleration = Vector3.new(0, 16, 0),
					Drag = 1.4,
					Lifetime = NumberRange.new(0.6, 1.3),
					Size = Sprites.swell(0.5 + 0.35 * i),
				})
			end
		end
		if column then
			column.Position = at + Vector3.new(0, 0.6, 0)
		end

		-- Камера: над водой чуть позади, потом ныряет вслед и оказывается сбоку и ниже.
		local dive = smooth((t - 0.04) / 0.4)
		local above = Vector3.new(land.X + 1.5, math.max(at.Y, WATER) + 5, land.Z - 13)
		local side = 0.9 * dive
		local below = at
			+ Vector3.new(math.sin(side) * 8.5, 2.2 - 2.6 * dive, -math.cos(side) * 8.5)
		local goal = above:Lerp(below, dive)
		eyeAt = eyeAt:Lerp(goal, 1 - math.exp(-(12 + 12 * dive) * dt))
		camera.CFrame = CFrame.lookAt(eyeAt, at + Vector3.new(0, 0.9 * (1 - dive), 0))
			* CFrame.Angles(0, 0, 0.16 * math.sin(math.clamp(t / SINK, 0, 1) * math.pi))
		camera.FieldOfView += (66 + 14 * dive - camera.FieldOfView) * (1 - math.exp(-9 * dt))
		if not under and eyeAt.Y < WATER then
			under = true
			wipe(stage.bits, 26) -- объектив ушёл под воду
			ScreenFx.shake(0.5)
		end
		if not covered and t > SINK - 0.34 then
			covered = true
			wipe(stage.bits, 52)
		end
		if covered then
			stage.cover.BackgroundTransparency = 1 - smooth((t - SINK + 0.26) / 0.22)
		end
	end)
	while stage.alive() and clock < DROP + SINK do
		task.wait()
	end
	if column then
		column:Destroy()
	end
end

-- Погружение ---------------------------------------------------------------------------------------

export type Ride = {
	hook: Lure.Lure,
	egg: Egg.Egg,
	size: number, -- размер яйца
	nest: DiveScene.Nest,
	bottom: number, -- где дно останавливается, студов под поплавком
	aura: BandFx.Aura,
	cover: Frame,
	zone: number,
	depth: number,
	seconds: number,
	alive: () -> boolean,
	view: (frame: (dt: number) -> ()) -> (),
	enter: (zone: number, section: number, big: boolean) -> (),
	meters: (depth: number) -> (),
	near: () -> (), -- почти приехали: лишнее с экрана убрать
	gifts: (clock: number, at: Vector3) -> (),
}

-- Возвращает поворот яйца: дальше его крутит следующая сцена.
function DiveRide.play(stage: Ride): number
	local camera = workspace.CurrentCamera
	local hook, seconds = stage.hook, stage.seconds
	local tall = stage.egg.height * stage.size
	local clock, turn = 0, 0
	local ground = -120
	local punch, kick, lean = 0, 0, 1 -- ворота: толчок камеры, бочка поплавка, в какую сторону
	local close = false

	DiveScene.route({
		up = false,
		depth = stage.depth,
		zone = stage.zone,
		seconds = seconds,
		entered = function(zone, section, big)
			punch = math.max(punch, if big then 1 else 0.5)
			kick = 1
			lean = -lean
			stage.enter(zone, section, big)
		end,
	})
	stage.enter(1, 1, true)

	-- Двойная спираль пузырей: два источника кружат вокруг поплавка, вода уносит след вверх.
	local swirls: { BasePart } = {}
	local emitters: { ParticleEmitter } = {}
	for i = 1, 2 do
		local part = Sprites.ghost(CFrame.new(DiveScene.Origin), Vector3.one * 0.2)
		swirls[i] = part
		emitters[i] = Sprites.emitter(part, "bubble", {
			Rate = 46,
			Color = ColorSequence.new(FOAM[i]),
			SpreadAngle = Vector2.new(4, 4),
			EmissionDirection = Enum.NormalId.Top,
			Speed = NumberRange.new(24),
			Lifetime = NumberRange.new(0.75, 1),
			Size = Sprites.keys({ { 0, 0.3 }, { 0.4, 0.85, 0.25 }, { 1, 0.2 } }),
		})
	end

	stage.view(function(dt: number)
		dt = math.min(dt, 0.1)
		clock = math.min(clock + dt, seconds)
		local t = clock
		local u, rush = Fishing.rush(t / seconds, stage.zone)
		stage.meters(if u >= 1 then stage.depth else Fishing.depthAt(stage.depth, u))
		if not close and t > seconds - 0.8 then
			close = true
			stage.near()
		end
		local settle = smooth((t - seconds + 1.3) / 1.3) -- 0 — летим, 1 — висим на месте
		local open = math.clamp(t / INTRO, 0, 1)
		local out = 1 - (1 - open) ^ 3
		punch *= math.exp(-3.4 * dt)
		kick = math.max(0, kick - dt / 0.7)

		local base = 45 + 29 * rush + 80 * (1 - out)
		local speed = DiveScene.step(dt, base * (1 - settle), t)
		DiveScene.mood(1 - math.exp(-5.5 * dt))
		ground = -120 + (stage.bottom + 120) * smooth((t - seconds + 1.7) / 1.7)
		turn += dt * 0.5
		stage.nest.place(ground)
		stage.egg.place(
			CFrame.new(DiveScene.Origin + Vector3.new(0, ground + tall / 2 - 0.5, 0))
				* CFrame.Angles(0, turn, math.sin(os.clock() * 1.7) * 0.05),
			stage.size
		)

		-- Поплавок рыщет, как рыба против течения; на воротах — бочка.
		local free = 1 - settle
		local sway = Vector3.new(
			math.sin(t * 1.7) * 1.7 + math.sin(t * 3.1) * 0.5,
			math.sin(t * 2.3) * 0.8 - 1.1 * punch,
			math.sin(t * 1.2) * 1.1 * free
		)
		local at = DiveScene.Origin + sway * (out * 0.8 + 0.2) * (1 - settle * 0.6)
		local drift = (math.cos(t * 1.7) * 1.7 + math.cos(t * 3.1) * 0.9) * free
		local spin = smooth(1 - kick) * math.pi * 2
		hook.place(
			CFrame.new(at)
				* CFrame.Angles(
					0.12 * math.sin(t * 2.1) * free,
					math.pi + math.sin(t * 1.4) * 0.8 * free + (if kick > 0 then spin * lean else 0),
					-0.11 * drift + math.sin(t * 9) * 0.05 * free
				),
			(1.15 + 0.75 * out) * (1 - settle) + settle -- издалека крупнее, у яйца — под его размер
		)
		stage.aura.flow(math.abs(speed) * 0.5)
		stage.aura.power(0.35 + 0.65 * free)

		for i, part in swirls do
			local a = t * 7.5 + i * math.pi
			local radius = 1.9 + 0.5 * math.sin(t * 2)
			part.Position = at + Vector3.new(math.cos(a) * radius, 1.2, math.sin(a) * radius)
			emitters[i].Speed = NumberRange.new(math.clamp(math.abs(speed) * 0.42, 6, 52))
			emitters[i].Rate = 46 * free
		end

		-- Камера: облёт и отъезд, дальше медленный полукруг; ворота подталкивают её вперёд.
		local angle = -1.2 * (1 - out) + math.sin(t * 0.55) * 0.17 * free
		local radius = 8.5 + (33 - 8.5) * smooth(open) - 5.5 * punch - 6 * settle
		local rise = -2.6 * (1 - out) + 5 * out * (1 - settle) + settle
		local eye = DiveScene.Origin
			+ Vector3.new(math.sin(angle) * radius, rise, math.cos(angle) * radius)
			+ Vector3.new(math.noise(t * 7, 1), math.noise(t * 7, 5), 0) * 0.22 * free
		local target = DiveScene.Origin
			+ sway * (0.75 * (1 - out) + 0.2)
			+ Vector3.new(0, -1.6 * out * free - 5.5 * settle, 0)
		local roll = 0.2 * (1 - out) + 0.13 * punch * lean - 0.012 * drift
		camera.CFrame = CFrame.lookAt(eye, target) * CFrame.Angles(0, 0, roll)
		-- Рывок в начале и на воротах: угол обзора шире, ко дну сужается.
		camera.FieldOfView = 70
			+ math.min(rush, 9) * out * free
			+ 16 * (1 - out)
			+ 8 * punch
			- 15 * settle
		stage.gifts(t, at)
	end)
	stage.cover.BackgroundTransparency = 0
	game:GetService("TweenService")
		:Create(stage.cover, TweenInfo.new(0.32), { BackgroundTransparency = 1 })
		:Play()
	while stage.alive() and clock < seconds do
		task.wait()
	end
	for _, part in swirls do
		part:Destroy()
	end
	return turn
end

return DiveRide
