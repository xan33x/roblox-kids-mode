--!strict
-- Свечение и эффект у каждого плюша: свой цвет света и свои частицы по характеру
-- (посыпка у Мишки-Глазурьки, пар у Чайника, снежинки у Пингвина-Вафли...).
-- Чем выше редкость, тем ярче свет и гуще частицы. У тени — только слабый свет.
-- Текстуры частиц — встроенные в Roblox (rbxasset), загружать ничего не нужно.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local PlushFx = {}

local TEXTURE = {
	sparkle = "rbxasset://textures/particles/sparkles_main.dds",
	puff = "rbxasset://textures/particles/smoke_main.dds",
	flame = "rbxasset://textures/particles/fire_main.dds",
}

type Style = "sparkle" | "puff" | "flame"

type Look = {
	light: Color3,
	colors: { Color3 },
	style: Style,
	speed: number, -- скорость частиц, студов в секунду
	rate: number, -- частиц в секунду у обычного плюша
	size: number,
	spread: number, -- разлёт в градусах
	fall: boolean?, -- падают вниз (снег, перья)
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Свой вид у каждого персонажа. Плюш без записи получает вид по цвету редкости.
local LOOKS: { [string]: Look } = {
	glazurka = { -- посыпка на глазури
		light = rgb(255, 150, 200),
		colors = { rgb(255, 120, 180), rgb(120, 230, 210), rgb(255, 230, 120) },
		style = "sparkle",
		speed = 1.5,
		rate = 3,
		size = 0.35,
		spread = 60,
	},
	nosok = { -- мягкие голубые клубочки
		light = rgb(140, 190, 255),
		colors = { rgb(170, 210, 255), rgb(230, 240, 255) },
		style = "puff",
		speed = 0.8,
		rate = 2,
		size = 0.6,
		spread = 40,
	},
	chainik = { -- пар из носика
		light = rgb(255, 230, 200),
		colors = { rgb(255, 255, 255), rgb(230, 240, 250) },
		style = "puff",
		speed = 2.5,
		rate = 3,
		size = 0.7,
		spread = 15,
	},
	keks = { -- тёплые крошки
		light = rgb(255, 190, 120),
		colors = { rgb(255, 200, 130), rgb(220, 140, 80) },
		style = "sparkle",
		speed = 1.2,
		rate = 2,
		size = 0.3,
		spread = 70,
	},
	podushka = { -- пёрышки медленно падают
		light = rgb(230, 220, 255),
		colors = { rgb(255, 255, 255), rgb(235, 225, 255) },
		style = "puff",
		speed = 0.6,
		rate = 2,
		size = 0.45,
		spread = 80,
		fall = true,
	},
	hinkal = { -- быстрые красные искры ниндзя
		light = rgb(255, 90, 90),
		colors = { rgb(255, 70, 70), rgb(255, 255, 255) },
		style = "sparkle",
		speed = 4,
		rate = 4,
		size = 0.3,
		spread = 100,
	},
	ogurchik = { -- зелёные огни диджея
		light = rgb(110, 255, 140),
		colors = { rgb(90, 255, 120), rgb(60, 220, 255), rgb(255, 80, 220) },
		style = "sparkle",
		speed = 2,
		rate = 4,
		size = 0.4,
		spread = 90,
	},
	tapok = { -- искры скорости
		light = rgb(255, 230, 90),
		colors = { rgb(255, 240, 100), rgb(255, 160, 40) },
		style = "sparkle",
		speed = 3.5,
		rate = 4,
		size = 0.3,
		spread = 120,
	},
	yozhik = { -- разноцветная посыпка пончика
		light = rgb(255, 170, 120),
		colors = { rgb(255, 90, 140), rgb(90, 200, 255), rgb(255, 230, 90), rgb(140, 255, 120) },
		style = "sparkle",
		speed = 1.5,
		rate = 3,
		size = 0.35,
		spread = 80,
	},
	baton = { -- золотые блики клинка
		light = rgb(255, 215, 140),
		colors = { rgb(255, 230, 160), rgb(255, 255, 255) },
		style = "sparkle",
		speed = 2,
		rate = 3,
		size = 0.45,
		spread = 50,
	},
	kot = { -- фиолетовый вихрик пыли
		light = rgb(190, 140, 255),
		colors = { rgb(200, 160, 255), rgb(150, 130, 200) },
		style = "puff",
		speed = 1.5,
		rate = 3,
		size = 0.5,
		spread = 120,
	},
	marmelad = { -- космические звёздочки
		light = rgb(150, 130, 255),
		colors = { rgb(120, 110, 255), rgb(255, 120, 230), rgb(120, 230, 255) },
		style = "sparkle",
		speed = 1.2,
		rate = 4,
		size = 0.45,
		spread = 180,
	},
	syrnik = { -- золотая аура
		light = rgb(255, 200, 80),
		colors = { rgb(255, 220, 110), rgb(255, 170, 60) },
		style = "flame",
		speed = 1.5,
		rate = 4,
		size = 0.8,
		spread = 25,
	},
	pingvin = { -- снежинки
		light = rgb(170, 230, 255),
		colors = { rgb(255, 255, 255), rgb(180, 230, 255) },
		style = "sparkle",
		speed = 1,
		rate = 4,
		size = 0.4,
		spread = 160,
		fall = true,
	},
	-- Снежная долина
	lisenok = { -- леденцовые искорки, красно-белые
		light = rgb(255, 120, 120),
		colors = { rgb(255, 80, 90), rgb(255, 255, 255) },
		style = "sparkle",
		speed = 1.8,
		rate = 4,
		size = 0.35,
		spread = 90,
	},
	tyulen = { -- пломбирные снежинки
		light = rgb(200, 235, 255),
		colors = { rgb(255, 255, 255), rgb(190, 225, 255) },
		style = "sparkle",
		speed = 0.9,
		rate = 4,
		size = 0.4,
		spread = 160,
		fall = true,
	},
	sovenok = { -- мягкий снег и голубые огоньки
		light = rgb(160, 200, 255),
		colors = { rgb(220, 235, 255), rgb(140, 180, 255) },
		style = "puff",
		speed = 0.7,
		rate = 3,
		size = 0.5,
		spread = 140,
		fall = true,
	},
	olen = { -- пряничные золотые искры
		light = rgb(255, 190, 110),
		colors = { rgb(255, 200, 120), rgb(255, 245, 210), rgb(220, 120, 60) },
		style = "sparkle",
		speed = 1.5,
		rate = 4,
		size = 0.45,
		spread = 120,
	},
	-- Облачный остров
	kotenok = { -- облачные пушинки
		light = rgb(225, 215, 255),
		colors = { rgb(255, 255, 255), rgb(225, 215, 255) },
		style = "puff",
		speed = 0.8,
		rate = 3,
		size = 0.7,
		spread = 120,
	},
	edinorozhek = { -- сахарные блёстки
		light = rgb(255, 170, 240),
		colors = { rgb(255, 160, 230), rgb(200, 170, 255), rgb(255, 255, 255) },
		style = "sparkle",
		speed = 1.6,
		rate = 5,
		size = 0.4,
		spread = 150,
	},
	pegasik = { -- радужный шлейф
		light = rgb(170, 220, 255),
		colors = {
			rgb(255, 120, 130),
			rgb(255, 210, 110),
			rgb(140, 240, 150),
			rgb(120, 190, 255),
			rgb(190, 140, 255),
		},
		style = "sparkle",
		speed = 2.2,
		rate = 5,
		size = 0.4,
		spread = 70,
	},
	kit = { -- звёздное небо
		light = rgb(120, 140, 255),
		colors = { rgb(255, 245, 170), rgb(140, 160, 255), rgb(255, 255, 255) },
		style = "sparkle",
		speed = 1,
		rate = 6,
		size = 0.5,
		spread = 180,
	},
	drakon = { -- радужный зефирный блеск
		light = rgb(255, 140, 220),
		colors = {
			rgb(255, 110, 150),
			rgb(255, 200, 100),
			rgb(150, 255, 150),
			rgb(120, 200, 255),
			rgb(200, 140, 255),
		},
		style = "sparkle",
		speed = 2,
		rate = 5,
		size = 0.5,
		spread = 180,
	},
}

local function colorSequence(colors: { Color3 }): ColorSequence
	if #colors == 1 then
		return ColorSequence.new(colors[1])
	end
	local keys = {}
	for i, color in colors do
		table.insert(keys, ColorSequenceKeypoint.new((i - 1) / (#colors - 1), color))
	end
	return ColorSequence.new(keys)
end

local function lookFor(plushId: string): Look
	local look = LOOKS[plushId]
	if look then
		return look
	end
	local color = Config.Rarities[Config.PlushById[plushId].rarity].color
	return {
		light = color,
		colors = { color, Color3.new(1, 1, 1) },
		style = "sparkle",
		speed = 1.5,
		rate = 3,
		size = 0.35,
		spread = 70,
	}
end

-- Вешает свет и частицы на шар плюша. Модель плюша приварена к шару,
-- поэтому эффекты двигаются вместе с ним: на полке, в руках и в зоне.
function PlushFx.attach(part: BasePart, plushId: string, ghost: boolean)
	local look = lookFor(plushId)
	local order = Config.Rarities[Config.PlushById[plushId].rarity].order -- 1..5

	local light = Instance.new("PointLight")
	light.Name = "PlushGlow"
	light.Color = look.light
	light.Shadows = false
	light.Range = if ghost then 5 else 6 + order
	light.Brightness = if ghost then 0.3 else 0.6 + order * 0.35
	light.Parent = part

	if ghost then
		return
	end

	local attachment = Instance.new("Attachment")
	attachment.Name = "PlushFxPoint"
	attachment.Parent = part

	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "PlushFx"
	emitter.Texture = TEXTURE[look.style]
	emitter.Color = colorSequence(look.colors)
	emitter.LightEmission = if look.style == "puff" then 0.3 else 1
	emitter.LightInfluence = if look.style == "puff" then 0.6 else 0
	emitter.Rate = look.rate * (1 + (order - 1) * 0.5)
	emitter.Lifetime = NumberRange.new(1.2, 2)
	emitter.Speed = NumberRange.new(look.speed * 0.7, look.speed)
	emitter.SpreadAngle = Vector2.new(look.spread, look.spread)
	emitter.EmissionDirection = if look.fall then Enum.NormalId.Bottom else Enum.NormalId.Top
	emitter.Acceleration = if look.fall then Vector3.new(0, -0.5, 0) else Vector3.new(0, 0.3, 0)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-60, 60)
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.2, look.size * (1 + order * 0.1)),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Parent = attachment

	-- Легендарные и мифические: второй слой — мягкое сияние вокруг.
	if order >= 4 then
		local aura = Instance.new("ParticleEmitter")
		aura.Name = "PlushAura"
		aura.Texture = TEXTURE.flame
		aura.Color = ColorSequence.new(look.light)
		aura.LightEmission = 1
		aura.LightInfluence = 0
		aura.Rate = 6
		aura.Lifetime = NumberRange.new(0.8, 1.2)
		aura.Speed = NumberRange.new(0.3, 0.6)
		aura.SpreadAngle = Vector2.new(180, 180)
		aura.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.6),
			NumberSequenceKeypoint.new(1, 2.4),
		})
		aura.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.75),
			NumberSequenceKeypoint.new(1, 1),
		})
		aura.Parent = attachment
	end
end

return PlushFx
