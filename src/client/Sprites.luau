--!strict
-- Свои мягкие спрайты частиц (art/ui/water.py) вместо стандартных искр и дыма Roblox: пузырь, пылинка,
-- блик, лист, лепесток, снежинка, уголёк, осколок, монета, молния, кольцо, лучи. Все белые (кроме
-- монеты), цвет даёт тот, кто рисует. Одно правило на все: появляется плавно, живёт и плавно тает.

local ContentProvider = game:GetService("ContentProvider")
local Debris = game:GetService("Debris")

local Ui = require(script.Parent.Ui)

local Sprites = {}

local function id(n: number): string
	return "rbxassetid://" .. string.format("%d", n)
end

Sprites.Id = {
	bubble = id(83165672442454),
	mote = id(122182709227085),
	streak = id(72930877298467),
	ring = id(90816327501428),
	glint = id(117337786995489),
	flake = id(92659735199896),
	ember = id(116312999070856),
	leaf = id(94338766523029),
	petal = id(74906877118541),
	coin = id(75855450170972),
	shard = id(86896242520076),
	caustic = id(129994486272421),
	ribbon = id(130856689053344),
	godray = id(119905305495381),
	halo = id(126155017562510),
	bolt = id(99604302285605),
	note = id(114801527602813),
	heart = id(101578153299945),
	-- Листы 4 × 4 из-под ног (art/harbor/ground.py), рисует client/GroundFx.
	ground_wood = id(127543105516312),
	ground_stone = id(80914300622617),
	ground_sand = id(88431514493306),
	ground_grass = id(100611393059810),
	ground_water = id(139742060766202),
	ground_dust = id(134662386509412), -- 8 × 8, клуб пыли по кадрам
} :: { [string]: string }

-- Кривая из пар { время, значение }.
function Sprites.keys(list: { { number } }): NumberSequence
	local out = {}
	for i, key in list do
		out[i] = NumberSequenceKeypoint.new(key[1], key[2], key[3] or 0)
	end
	return NumberSequence.new(out)
end

-- Плавно вырос, подержался, растаял: размер и прозрачность частиц.
function Sprites.swell(size: number): NumberSequence
	return Sprites.keys({
		{ 0, 0 },
		{ 0.18, size, size * 0.3 },
		{ 0.6, size * 0.85, size * 0.25 },
		{ 1, 0 },
	})
end
Sprites.Soft = Sprites.keys({ { 0, 1 }, { 0.15, 0.1 }, { 0.65, 0.25 }, { 1, 1 } })

-- Источник частиц с нашими настройками: sprite — имя картинки, остальное — свойства ParticleEmitter.
function Sprites.emitter(
	parent: Instance,
	sprite: string,
	props: { [string]: any }
): ParticleEmitter
	local base: { [string]: any } = {
		Texture = Sprites.Id[sprite],
		LightEmission = 0.7,
		LightInfluence = 0,
		Transparency = Sprites.Soft,
		Size = Sprites.swell(0.4),
	}
	for key, value in props do
		base[key] = value
	end
	base.Parent = parent
	return Ui.new("ParticleEmitter", base)
end

local function ghost(at: CFrame, size: Vector3, parent: Instance?): BasePart
	return Ui.new("Part", {
		Name = "Sprites",
		Size = size,
		CFrame = at,
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = parent or workspace,
	})
end
Sprites.ghost = ghost

-- Разовый залп: count частиц каждого цвета из точки или объёма, потом всё убирается само.
function Sprites.pop(
	at: CFrame,
	size: Vector3,
	sprite: string,
	count: number,
	colors: { Color3 },
	props: { [string]: any },
	parent: Instance?
): BasePart
	local holder = ghost(at, size, parent)
	local life = props.Lifetime or NumberRange.new(0.6, 1.1)
	for i, color in colors do
		local mine = table.clone(props)
		mine.Lifetime = life
		mine.Enabled = false
		mine.Color = mine.Color or ColorSequence.new(color:Lerp(Ui.WHITE, 0.45), color)
		if size.Magnitude > 1 then
			mine.Shape = mine.Shape or Enum.ParticleEmitterShape.Box
			mine.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		end
		Sprites.emitter(holder, sprite, mine)
			:Emit(math.floor(count * i / #colors) - math.floor(count * (i - 1) / #colors))
	end
	Debris:AddItem(holder, life.Max + 0.2)
	return holder
end

-- Кольцо, что распахивается и тает: лежит поперёк way.
function Sprites.ring(at: Vector3, way: Vector3, size: number, color: Color3, seconds: number)
	local up = if math.abs(way.Unit.Y) > 0.95 then Vector3.xAxis else Vector3.yAxis
	Sprites.pop(CFrame.lookAlong(at, way, up), Vector3.one * 0.2, "ring", 1, { color }, {
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		EmissionDirection = Enum.NormalId.Front,
		SpreadAngle = Vector2.zero,
		Speed = NumberRange.new(0.05),
		Lifetime = NumberRange.new(seconds),
		Brightness = 1.6,
		Size = Sprites.keys({ { 0, size * 0.12 }, { 0.3, size * 0.7 }, { 1, size } }),
		Transparency = Sprites.keys({ { 0, 0.1 }, { 0.45, 0.35 }, { 1, 1 } }),
	})
end

-- Скачать всё заранее: залп длится полсекунды, ждать картинку некогда.
function Sprites.warm()
	local list = {}
	for _, image in Sprites.Id do
		table.insert(list, Ui.new("ImageLabel", { Image = image }))
	end
	ContentProvider:PreloadAsync(list)
	for _, label in list do
		label:Destroy()
	end
end

return Sprites
