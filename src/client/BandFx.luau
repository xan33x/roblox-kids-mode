--!strict
-- Шесть зон полосы броска (Config.Cast.Bands) — шесть стихий. Попал в зону — она отзывается трижды:
--   на полосе зона вспыхивает и рассыпается своими частицами (tap),
--   поплавок летит и ныряет в своей ауре (aura): пузырьки, листья, волны, ток, пламя, звёзды,
--   в воду он бьёт своим всплеском (splash).
-- Чем выше зона, тем гуще аура. Цвета зоны — три: тёмный, свой и светлый; лишних не добавляем.

local ScreenBits = require(script.Parent.ScreenBits)
local Sprites = require(script.Parent.Sprites)
local Ui = require(script.Parent.Ui)

local BandFx = {}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

export type Look = {
	text: string,
	color: Color3, -- свой цвет: надпись, свет, лента
	deep: Color3,
	pale: Color3,
	image: string, -- плитка полосы (art/ui/meter.py)
	tile: number,
	power: number, -- 0…1: насколько пышно
	ribbons: { Color3 }, -- три ленты вокруг поплавка в полёте
}

local LOOKS: { [string]: Look } = {
	soft = {
		text = "OKAY!",
		color = rgb(150, 226, 224),
		deep = rgb(74, 160, 176),
		pale = rgb(224, 252, 248),
		image = "rbxassetid://135846084666853",
		tile = 96,
		power = 0.4,
		ribbons = { rgb(150, 226, 224), rgb(110, 200, 214), rgb(196, 244, 238) },
	},
	good = {
		text = "GOOD!  CASH ×1.1",
		color = rgb(130, 232, 96),
		deep = rgb(38, 156, 92),
		pale = rgb(226, 255, 170),
		image = "rbxassetid://93596508043620",
		tile = 92,
		power = 0.52,
		ribbons = { rgb(130, 232, 96), rgb(56, 190, 110), rgb(206, 250, 130) },
	},
	great = {
		text = "GREAT!  +1 DIE",
		color = rgb(84, 200, 255),
		deep = rgb(26, 104, 232),
		pale = rgb(220, 248, 255),
		image = "rbxassetid://129370942213889",
		tile = 92,
		power = 0.66,
		ribbons = { rgb(84, 200, 255), rgb(40, 130, 250), rgb(180, 238, 255) },
	},
	super = {
		text = "SUPER!  +1 DIE",
		color = rgb(184, 130, 255),
		deep = rgb(98, 62, 220),
		pale = rgb(255, 238, 180),
		image = "rbxassetid://91676628676823",
		tile = 84,
		power = 0.78,
		ribbons = { rgb(184, 130, 255), rgb(120, 84, 250), rgb(255, 230, 140) },
	},
	epic = {
		text = "EPIC!  GOLD DIE",
		color = rgb(255, 184, 52),
		deep = rgb(240, 108, 24),
		pale = rgb(255, 244, 178),
		image = "rbxassetid://103399320855307",
		tile = 84,
		power = 0.9,
		ribbons = { rgb(255, 184, 52), rgb(255, 122, 36), rgb(255, 232, 130) },
	},
	perfect = {
		text = "PERFECT!  GOLD DIE",
		color = rgb(255, 128, 222),
		deep = rgb(150, 92, 255),
		pale = rgb(255, 255, 255),
		image = "rbxassetid://107982439547954",
		tile = 80,
		power = 1,
		ribbons = { rgb(255, 112, 196), rgb(255, 214, 82), rgb(88, 214, 255) },
	},
}

function BandFx.look(id: string): Look
	return LOOKS[id] or LOOKS.soft
end

-- Что летит у зоны: в кадре (world) и на экране (screen).
type Kind = {
	sprite: string,
	colors: { Color3 },
	size: number, -- студов
	spin: boolean?,
	aim: boolean?, -- вытянуты по полёту
	rise: number, -- плюс — всплывают
	rate: number,
	flat: boolean?, -- цвет картинки не разгораем: лист и монета остаются собой
}
local KINDS: { [string]: { Kind } } = {
	soft = {
		{ sprite = "bubble", colors = { rgb(224, 252, 250) }, size = 0.4, rise = 5, rate = 9 },
		{ sprite = "mote", colors = { rgb(150, 226, 224) }, size = 0.28, rise = 1, rate = 8 },
	},
	good = {
		{
			sprite = "leaf",
			colors = { rgb(130, 232, 96), rgb(206, 250, 130), rgb(56, 190, 110) },
			size = 0.55,
			spin = true,
			rise = -2,
			rate = 16,
			flat = true,
		},
		{ sprite = "mote", colors = { rgb(226, 255, 170) }, size = 0.26, rise = 1, rate = 12 },
	},
	great = {
		{
			sprite = "bubble",
			colors = { rgb(200, 244, 255), rgb(120, 214, 255) },
			size = 0.5,
			rise = 6,
			rate = 18,
		},
		{ sprite = "mote", colors = { rgb(84, 200, 255) }, size = 0.42, rise = 0, rate = 18 },
	},
	super = {
		{
			sprite = "bolt",
			colors = { rgb(255, 238, 180), rgb(196, 150, 255) },
			size = 1.15,
			spin = true,
			rise = 0,
			rate = 10,
		},
		{ sprite = "mote", colors = { rgb(184, 130, 255) }, size = 0.42, rise = 0, rate = 26 },
	},
	epic = {
		{
			sprite = "ember",
			colors = { rgb(255, 214, 96), rgb(255, 134, 40) },
			size = 0.72,
			rise = 9,
			rate = 26,
		},
		{ sprite = "glint", colors = { rgb(255, 244, 178) }, size = 0.6, rise = 1, rate = 12 },
	},
	perfect = {
		{
			sprite = "glint",
			colors = {
				rgb(255, 150, 214),
				rgb(255, 226, 120),
				rgb(130, 226, 255),
				rgb(190, 160, 255),
			},
			size = 0.85,
			spin = true,
			rise = 1,
			rate = 34,
		},
		{ sprite = "mote", colors = { rgb(255, 255, 255) }, size = 0.34, rise = 2, rate = 18 },
	},
}

-- Цвета для экрана: свой, светлый и тёмный.
function BandFx.colors(id: string): { Color3 }
	local out = {}
	for _, color in KINDS[id][1].colors do
		table.insert(out, color)
	end
	return out
end

-- Тап: из маркера вылетает залп своей стихии. at — точка внутри parent.
function BandFx.tap(parent: Instance, at: Vector2, id: string)
	local look, kind = BandFx.look(id), KINDS[id][1]
	local power = look.power
	ScreenBits.burst(parent, at, {
		sprite = "ring",
		count = 1,
		colors = { look.color },
		size = { 420 * power, 420 * power },
		speed = { 0, 0 },
		life = { 0.5, 0.5 },
	})
	ScreenBits.burst(parent, at, {
		sprite = kind.sprite,
		count = math.floor(8 + 20 * power ^ 2),
		colors = kind.colors,
		size = { 20 + 10 * power, 34 + 28 * power },
		speed = { 180, 420 + 420 * power },
		life = { 0.6, 1.15 },
		drag = 3,
		gravity = if kind.rise > 3 then -260 else 320,
		spin = if kind.spin then 260 else nil,
	})
	ScreenBits.burst(parent, at, {
		sprite = "mote",
		count = math.floor(6 + 12 * power),
		colors = { look.pale, look.color },
		size = { 12, 26 },
		speed = { 260, 760 },
		life = { 0.4, 0.8 },
		drag = 4,
	})
end

export type Aura = {
	power: (k: number) -> (), -- 0 — погасла, 1 — вовсю
	flow: (up: number) -> (), -- вода несёт частицы вверх (минус — вниз), студов в секунду²
	destroy: () -> (),
}

-- Аура на детали part: едет вместе с ней, хвост остаётся в воздухе или в воде.
function BandFx.aura(part: BasePart, id: string): Aura
	local list: { { emitter: ParticleEmitter, kind: Kind, share: number } } = {}
	for _, kind in KINDS[id] do
		for _, color in kind.colors do
			table.insert(list, {
				kind = kind,
				share = 1 / #kind.colors,
				emitter = Sprites.emitter(part, kind.sprite, {
					Name = "Aura",
					Color = if kind.flat
						then ColorSequence.new(color)
						else ColorSequence.new(color:Lerp(Ui.WHITE, 0.4), color),
					LightEmission = if kind.flat then 0.1 else 0.75,
					Brightness = if kind.flat then 1.15 else 1.6,
					Shape = Enum.ParticleEmitterShape.Sphere,
					ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
					SpreadAngle = Vector2.new(180, 180),
					Speed = NumberRange.new(1, 3.4),
					Drag = 1.2,
					Acceleration = Vector3.new(0, kind.rise, 0),
					Lifetime = NumberRange.new(0.5, 1),
					Size = Sprites.swell(kind.size),
					Rotation = if kind.spin
						then NumberRange.new(0, 360)
						else NumberRange.new(-14, 14),
					RotSpeed = if kind.spin then NumberRange.new(-190, 190) else NumberRange.new(0),
					Rate = 0,
				}),
			})
		end
	end
	return {
		power = function(k: number)
			for _, item in list do
				item.emitter.Rate = item.kind.rate * item.share * k
			end
		end,
		flow = function(up: number)
			for _, item in list do
				item.emitter.Acceleration = Vector3.new(0, item.kind.rise + up, 0)
			end
		end,
		destroy = function()
			for _, item in list do
				item.emitter:Destroy()
			end
		end,
	}
end

-- Удар о воду: корона из частиц зоны, кольца по воде и столбик света.
function BandFx.splash(at: Vector3, id: string)
	local look = BandFx.look(id)
	local power = look.power
	local up = CFrame.lookAlong(at, Vector3.yAxis, Vector3.zAxis)
	Sprites.ring(at + Vector3.new(0, 0.2, 0), Vector3.yAxis, 20 + 22 * power, look.color, 0.8)
	task.delay(0.09, function()
		Sprites.ring(at + Vector3.new(0, 0.3, 0), Vector3.yAxis, 12 + 14 * power, look.pale, 0.7)
	end)
	for _, kind in KINDS[id] do
		Sprites.pop(
			up,
			Vector3.new(2, 2, 0.4),
			kind.sprite,
			math.floor((if kind.sprite == "mote" then 16 else 26) * (0.5 + power)),
			kind.colors,
			{
				EmissionDirection = Enum.NormalId.Front,
				SpreadAngle = Vector2.new(80, 80), -- в стороны: сверху пикирует камера
				Speed = NumberRange.new(12, 24 + 14 * power),
				Acceleration = Vector3.new(0, -44, 0),
				Drag = 0.8,
				Lifetime = NumberRange.new(0.7, 1.35),
				LightEmission = if kind.flat then 0.1 else 0.55,
				Brightness = if kind.flat then 1.1 else 1.25,
				Size = Sprites.swell(kind.size * 1.5), -- камера летит сквозь них: крупнее — белый экран
				Rotation = NumberRange.new(0, if kind.spin then 360 else 0),
				RotSpeed = NumberRange.new(
					if kind.spin then -240 else 0,
					if kind.spin then 240 else 0
				),
			}
		)
	end
end

function BandFx.images(): { string }
	local list = {}
	for _, look in LOOKS do
		table.insert(list, look.image)
	end
	return list
end

return BandFx
