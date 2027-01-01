--!strict
-- Дорога поплавка под водой (Controllers/Cast): удар о воду, нырок вместе с камерой и погружение.
--   plunge — поплавок падает, камера взлетает над ним и летит следом отвесно вниз, в самую пену.
--   play   — тот же кадр продолжается под водой: ещё полсекунды отвесно вниз, потом камера отъезжает,
--            поднимает взгляд и поворачивает влево, а дымка расходится и открывает ущелье. На воротах
--            секций она наклоняется и подаётся вперёд, поплавок делает бочку, а за ним всю дорогу
--            вьётся двойная спираль пузырей. У дна всё стихает, снизу выплывает гнездо.
-- Море гавани и ущелье (client/DiveScene) стоят в разных местах. Подмена — в миг, когда объектив
-- проходит сквозь пену у поверхности: plunge отдаёт play положение камеры относительно поплавка
-- (Shot), и движение не прерывается ни на кадр.

local BandFx = require(script.Parent.BandFx)
local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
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
local SINK = 0.55 -- секунд под водой до начала маршрута: поплавок ещё только разгоняется
local HOLD, INTRO = 0.3, 2.1 -- сколько камера летит отвесно и сколько потом отъезжает с поворотом
local LEFT = 1.75 -- на столько она поворачивает влево, радиан
local FOAM = { Color3.fromRGB(255, 255, 255), Color3.fromRGB(196, 240, 255) }

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

-- Кадр: поплавок в точке прицела, камера смотрит на него по курсу yaw с наклоном pitch.
export type Shot = {
	yaw: number,
	pitch: number,
	dist: number,
	fov: number,
	spin: number, -- поворот поплавка относительно курса камеры
	rope: Vector3, -- куда от поплавка уходит леска, если курс камеры — ноль
}

local function frameOf(at: Vector3, yaw: number, pitch: number, dist: number): CFrame
	local turn = CFrame.Angles(0, yaw, 0) * CFrame.Angles(pitch, 0, 0)
	return turn + at - turn.LookVector * dist
end

DiveRide.frame = frameOf

-- Пузыри поднимаются во весь экран: объектив ушёл под воду.
local function wipe(bits: Frame, count: number)
	local size = bits.AbsoluteSize
	ScreenBits.burst(bits, Vector2.new(size.X / 2, size.Y * 1.05), {
		sprite = "bubble",
		count = count,
		colors = FOAM,
		size = { 10, 64 },
		speed = { 1100, 2300 },
		life = { 0.4, 0.8 },
		clear = 0.35,
		angle = 90,
		spread = 12,
		drag = 0.7,
		area = Vector2.new(size.X * 1.1, size.Y * 0.3),
	})
end

-- Пена: мягкие хлопья и пузыри. Видна сразу в полный размер, поэтому годится и по ту, и по эту
-- сторону поверхности. Хлопья голубые и не светятся: белая вспышка читалась бы как склейка.
local SUDS = { Color3.fromRGB(70, 138, 176), Color3.fromRGB(116, 178, 206) }
local function foam(at: Vector3, size: Vector3, count: number, up: number, life: number)
	local frame = CFrame.new(at)
	Sprites.pop(frame, size, "mote", count, SUDS, {
		Speed = NumberRange.new(up * 0.6, up * 1.3),
		SpreadAngle = Vector2.new(30, 30),
		Drag = 0.6,
		Lifetime = NumberRange.new(life * 0.6, life),
		LightEmission = 0,
		Size = Sprites.keys({ { 0, 1.5, 0.7 }, { 1, 2.8, 0.9 } }),
		Transparency = Sprites.keys({ { 0, 0.62 }, { 0.35, 0.72 }, { 1, 1 } }),
	})
	Sprites.pop(frame, size, "bubble", count * 2, FOAM, {
		Speed = NumberRange.new(up * 0.8, up * 1.9),
		SpreadAngle = Vector2.new(24, 24),
		Drag = 0.5,
		Lifetime = NumberRange.new(life * 0.7, life * 1.5),
		LightEmission = 0.3,
		Size = Sprites.keys({ { 0, 0.16, 0.12 }, { 1, 0.26, 0.16 } }),
		Transparency = Sprites.keys({ { 0, 0.3 }, { 0.6, 0.45 }, { 1, 1 } }),
	})
end

-- Лучи солнца вокруг падающей камеры: от краёв экрана сходятся к темноте под поплавком и гаснут.
-- По ним видно, что внизу глубина, а не цветной фон. Рисуем на экране: лучи в мире съела бы дымка.
local SHAFTS = 11
local SUN, MOON = Color3.fromRGB(120, 214, 232), Color3.fromRGB(134, 134, 236)
type Shafts = { show: (power: number, t: number) -> (), destroy: () -> () }
local function shafts(parent: Frame): Shafts
	local night = tonumber(workspace:GetAttribute("NightLevel")) or 0
	local images: { ImageLabel } = {}
	for i = 1, SHAFTS do
		images[i] = Ui.new("ImageLabel", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			BackgroundTransparency = 1,
			Image = Sprites.Id.godray,
			ImageColor3 = SUN:Lerp(MOON, night),
			ImageTransparency = 1,
			ZIndex = 1,
			Parent = parent,
		})
	end
	return {
		show = function(power: number, t: number)
			local size = parent.AbsoluteSize
			local long = size.Magnitude * 0.52
			for i, image in images do
				local a = i / SHAFTS * math.pi * 2 + math.sin(t * 0.7 + i * 1.7) * 0.07
				local far = long * 0.5 + size.Y * (0.1 + 0.03 * (i % 3))
				local wide = long * (0.3 + 0.1 * (i % 3))
				image.Position = UDim2.new(0.5, math.cos(a) * far, 0.5, math.sin(a) * far)
				image.Size = UDim2.fromOffset(long, wide)
				image.Rotation = math.deg(a) + 180 -- яркий конец у края экрана
				local shine = power * (0.3 + 0.12 * math.sin(t * 1.6 + i * 2.1)) * (1 - 0.4 * night)
				image.ImageTransparency = 1 - shine
				image.Visible = power > 0.01
			end
		end,
		destroy = function()
			for _, image in images do
				image:Destroy()
			end
		end,
	}
end

-- Нырок --------------------------------------------------------------------------------------------

export type Plunge = {
	hook: Lure.Lure,
	land: Vector3, -- точка, где поплавок вошёл в воду
	speed: Vector3, -- с какой скоростью
	band: string,
	bits: Frame, -- слой частиц экрана
	tip: () -> Vector3, -- кончик удочки
}

-- Наклон камеры и расстояние до поплавка, с которыми она входит в воду. К ним приводит уже полёт
-- (Controllers/Cast), поэтому нырок — продолжение того же движения.
local STEEP, CLOSE = -1.42, 8.2
DiveRide.Steep, DiveRide.Close, DiveRide.Wide = STEEP, CLOSE, 84

-- Зовётся в тот кадр, когда поплавок коснулся воды. Возвращает кадр нырка: его зовут дальше, пока он
-- не вернёт, где камера вошла в воду.
function DiveRide.plunge(stage: Plunge): (dt: number) -> Shot?
	local camera = workspace.CurrentCamera
	local hook, land = stage.hook, stage.land
	local clock = 0
	local shot: Shot? = nil

	local top = Vector3.new(land.X, WATER + 0.4, land.Z)
	BandFx.splash(top, stage.band)
	foam(top, Vector3.new(15, 0.6, 15), 34, 5, 0.9)

	-- Откуда начинаем: прошлая сцена держала поплавок не в середине кадра, это сходит плавно.
	local look = camera.CFrame.LookVector
	local eye = camera.CFrame.Position
	local dist0 = math.max((land - eye):Dot(look), 4)
	local aside = eye + look * dist0 - land
	local pitch0 = math.asin(math.clamp(look.Y, -1, 1))
	local yaw0 = math.atan2(-look.X, -look.Z)
	yaw0 = yaw0 % (math.pi * 2) -- курс в море — около π
	local fov0 = camera.FieldOfView

	return function(dt: number): Shot?
		if shot then
			return shot
		end
		clock += math.min(dt, 0.05)
		local t = clock
		-- Вниз идёт с той же скоростью, что и в воздухе, а вперёд вода его не пускает.
		local sunk = 0.7 * (1 - math.exp(-t / 0.7))
		local slid = 0.2 * (1 - math.exp(-t / 0.2))
		local at = land
			+ Vector3.new(stage.speed.X * slid, stage.speed.Y * sunk, stage.speed.Z * slid)
		local spin = 5 * t
		hook.place(CFrame.new(at) * CFrame.Angles(0, math.pi + spin, 0), 1)

		-- Камера уже пикирует за ним: довести её до середины кадра и отвеса.
		local k = smooth(clock / 0.3)
		local yaw = yaw0 + (math.pi - yaw0) * k
		local pitch = pitch0 + (STEEP - pitch0) * k
		local dist = dist0 + (CLOSE - dist0) * k
		camera.CFrame = frameOf(at + aside * (1 - k), yaw, pitch, dist)
		camera.FieldOfView = fov0 + (DiveRide.Wide - fov0) * k
		local high = camera.CFrame.Position.Y - WATER
		if high < 0.7 then
			shot = {
				yaw = yaw,
				pitch = pitch,
				dist = dist,
				fov = camera.FieldOfView,
				spin = spin,
				rope = CFrame.Angles(0, -yaw, 0) * (stage.tip() - at),
			}
		end
		return shot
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
	shot: Shot, -- где была камера в миг, когда вошла в воду
	rope: Attachment, -- верхний конец лески
	bits: Frame,
	zone: number,
	depth: number,
	seconds: number,
	alive: () -> boolean,
	view: (frame: (dt: number) -> ()) -> (),
	enter: (zone: number, section: number, big: boolean) -> (),
	meters: (depth: number) -> (),
	open: () -> (), -- камера отъехала, пора показать надписи
	near: () -> (), -- почти приехали: лишнее с экрана убрать
	gifts: (clock: number, at: Vector3) -> (),
}

-- Возвращает поворот яйца: дальше его крутит следующая сцена.
function DiveRide.play(stage: Ride): number
	local camera = workspace.CurrentCamera
	local hook, seconds = stage.hook, stage.seconds
	local tall = stage.egg.height * stage.size
	local clock, turn = -SINK, 0 -- маршрут начинается с нуля
	local ground = -120
	local course = -LEFT -- курс камеры в миг подмены: отсюда она поворачивает влево, до нуля
	local shot = stage.shot
	local opened = false
	local kick, lean = 0, 1 -- ворота: бочка поплавка, в какую сторону
	local close = false

	-- Скорость мира в секунду t: разогнались и плавно тормозим ко дну, без единой ступеньки.
	local function settleAt(t: number): number
		return smooth((t - seconds + 1.3) / 1.3) -- 0 — летим, 1 — висим на месте
	end
	local function pace(t: number): number
		local _, rush = Fishing.rush(t / seconds, stage.zone)
		local base = 60 + (29 * rush - 15) * smooth((t + SINK + 0.1) / 0.9)
		return base * (1 - settleAt(t))
	end
	DiveScene.route({
		up = false,
		depth = stage.depth,
		zone = stage.zone,
		seconds = seconds,
		pace = pace,
		entered = function(zone, section, big)
			-- Камера и скорость на воротах не меняются: спуск — одно цельное движение.
			if kick <= 0 then
				kick, lean = 1, -lean
			end
			stage.enter(zone, section, big)
		end,
	})
	local light = shafts(stage.bits)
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

	local function frame(dt: number)
		dt = math.min(dt, 0.1)
		clock = math.min(clock + dt, seconds)
		local t = clock
		local since = t + SINK -- секунд под водой
		local u, rush = Fishing.rush(t / seconds, stage.zone)
		if not opened and t > 0.25 then
			opened = true
			stage.open()
			stage.enter(1, 1, true)
		end
		if opened then
			stage.meters(if u >= 1 then stage.depth else Fishing.depthAt(stage.depth, u))
		end
		if not close and t > seconds - 0.8 then
			close = true
			stage.near()
		end
		local settle = settleAt(t)
		-- Отъезд, подъём взгляда и поворот влево идут вместе, одним движением.
		local open = math.clamp((since - HOLD) / INTRO, 0, 1)
		local out = open * open * open * (open * (open * 6 - 15) + 10)
		kick = math.max(0, kick - dt / 0.7)

		local speed = pace(t)
		DiveScene.step(dt, speed, t)
		-- Сначала вода темнеет, и только из темноты проступает ущелье.
		DiveScene.clear(smooth((since - 0.5) / 1.7), smooth(since / 0.65))
		light.show(smooth(since / 0.25) * (1 - smooth((since - 0.7) / 1.1)), since)
		DiveScene.mood(1 - math.exp(-(3.6 + 10 * (1 - out)) * dt))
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
			math.sin(t * 2.3) * 0.8,
			math.sin(t * 1.2) * 1.1 * free
		)
		local at = DiveScene.Origin + sway * out * (1 - settle * 0.6)
		local drift = (math.cos(t * 1.7) * 1.7 + math.cos(t * 3.1) * 0.9) * free
		local spin = smooth(1 - kick) * math.pi * 2
		hook.place(
			CFrame.new(at)
				* CFrame.Angles(
					0.12 * math.sin(t * 2.1) * free,
					math.pi
						+ math.sin(t * 1.4) * 0.8 * free * out
						+ (if kick > 0 then spin * lean else 0)
						+ (course - math.pi + shot.spin + 5 * since) * (1 - out),
					-0.11 * drift + math.sin(t * 9) * 0.05 * free
				),
			(1 + 0.9 * out) * (1 - settle) + settle -- издалека крупнее, у яйца — под его размер
		)
		stage.aura.flow(math.abs(speed) * 0.5)
		stage.aura.power(0.35 + 0.65 * free)

		for i, part in swirls do
			local a = t * 7.5 + i * math.pi
			local radius = 1.9 + 0.5 * math.sin(t * 2)
			part.Position = at + Vector3.new(math.cos(a) * radius, 1.2, math.sin(a) * radius)
			emitters[i].Speed = NumberRange.new(math.clamp(math.abs(speed) * 0.42, 6, 52))
			-- Пока камера летит отвесно, спираль прошла бы сквозь объектив.
			emitters[i].Rate = 46 * free * smooth((out - 0.35) / 0.4)
		end

		-- Камера: курс, наклон и расстояние от поплавка. Дальше медленный полукруг.
		local yaw = course * (1 - out) + math.sin(t * 0.55) * 0.17 * free * out
		local pitch = shot.pitch + (-0.2 - 0.04 * settle - shot.pitch) * out
		local dist = shot.dist + (33.6 - 6 * settle - shot.dist) * out
		local target = DiveScene.Origin
			+ sway * 0.2 * out
			+ Vector3.new(0, -1.6 * out * free - 5.5 * settle, 0)
			+ Vector3.new(math.noise(t * 7, 1), math.noise(t * 7, 5), 0) * 0.22 * free
		local roll = -0.012 * drift * out - 0.16 * math.sin(open * math.pi) -- наклон в поворот
		camera.CFrame = frameOf(target, yaw, pitch, dist) * CFrame.Angles(0, 0, roll)
		-- Леска уходила к пирсу, теперь — прямо вверх, к поверхности.
		stage.rope.WorldPosition = DiveScene.Origin
			+ (CFrame.Angles(0, course, 0) * shot.rope):Lerp(Vector3.new(0, 90, 6), out)
		-- Рывок в начале: угол обзора шире, ко дну сужается.
		camera.FieldOfView = 70
			+ math.min(rush, 9) * out * free
			+ (shot.fov - 70) * (1 - out)
			- 15 * settle
		if t >= 0 then
			stage.gifts(t, at)
		end
	end

	-- Подмена моря на ущелье: весь этот кадр — одна пена.
	DiveScene.clear(0, 0)
	DiveScene.show()
	foam(DiveScene.Origin + Vector3.new(0, 5, 0), Vector3.new(15, 7, 15), 34, 20, 0.7)
	wipe(stage.bits, 34)
	ScreenFx.shake(0.5)
	frame(0)
	stage.view(frame)
	while stage.alive() and clock < seconds do
		task.wait()
	end
	for _, part in swirls do
		part:Destroy()
	end
	light.destroy()
	return turn
end

return DiveRide
