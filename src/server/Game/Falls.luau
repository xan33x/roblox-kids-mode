--!strict
-- Водопады лагуны. Дальний падает ровным занавесом, ближний — порогами: со скалы на полку, там
-- валун делит поток надвое, правая струя ещё раз разбивается о нижнюю ступень.
-- Каждая струя — несколько слоёв лент с разной скоростью. У подножия плотные брызги, капли, пена
-- кругами и водяная пыль. Приём — из официального урока Roblox про водопады.
-- Скала ближнего водопада — art/harbor/lagoon.py (lagoon_falls): y = 0 — кромка, −Z — к воде.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Skins = require(ReplicatedStorage.Shared.Skins)

local Bay = require(script.Parent.Bay)
local Kit = require(script.Parent.Kit)

local Falls = {}

-- Текстуры Roblox из того же урока.
local CASCADE = "rbxassetid://16808804567"
local SPLASH = "rbxassetid://16829556885"
local DROPS = "rbxassetid://17082061238"
local WHITE = "rbxassetid://16808075391"
local RIPPLES = "rbxassetid://16811365086"
local MIST = "rbxassetid://16830667309"
local RAINBOW = "rbxassetid://16828911033"

local function range(a: number, b: number): NumberRange
	return NumberRange.new(a, b)
end

-- Кривая значений: { время, значение }, …
local function curve(...: { number }): NumberSequence
	local keys = {}
	for _, key in { ... } do
		table.insert(keys, NumberSequenceKeypoint.new(key[1], key[2]))
	end
	return NumberSequence.new(keys)
end

local function invisible(parent: Instance, name: string, size: Vector3, cf: CFrame): Part
	return Kit.part({
		Name = name,
		Size = size,
		CFrame = cf,
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = parent,
	})
end

type Jet = {
	from: Vector3,
	to: Vector3,
	wide0: number,
	wide1: number,
	bulge: number, -- насколько струя вылетает вперёд
}

-- Слои струи: от сплошной воды к белым прядям, каждый быстрее и ближе к зрителю.
type Layer =
	{ wide: number, tile: number, speed: number, clear: number, near: number, color: Color3 }
local LAYERS: { Layer } = {
	{
		wide = 1,
		tile = 34,
		speed = 0.55,
		clear = 0.12,
		near = 0,
		color = Color3.fromRGB(150, 196, 212),
	},
	{
		wide = 0.92,
		tile = 26,
		speed = 0.95,
		clear = 0.15,
		near = 0.5,
		color = Color3.fromRGB(214, 236, 244),
	},
	{
		wide = 0.62,
		tile = 17,
		speed = 1.4,
		clear = 0.3,
		near = 1,
		color = Color3.fromRGB(255, 255, 255),
	},
}

local function jet(anchor: Part, shape: Jet)
	local out = shape.to - shape.from
	local drop = out.Magnitude
	local flat = Vector3.new(out.X, 0, out.Z)
	local ahead = if flat.Magnitude > 0.1 then flat.Unit else -Vector3.zAxis
	for i, layer in LAYERS do
		local shift = Vector3.new(math.sin(i * 2.4) * shape.wide0 * 0.08, 0, -0.12 * i)
		local a = Kit.create("Attachment", {
			Position = shape.from + shift,
			Axis = (ahead - Vector3.yAxis * 0.2).Unit,
			Parent = anchor,
		})
		local b = Kit.create("Attachment", {
			Position = shape.to + shift,
			Axis = -Vector3.yAxis,
			Parent = anchor,
		})
		Kit.create("Beam", {
			Attachment0 = a,
			Attachment1 = b,
			CurveSize0 = shape.bulge,
			CurveSize1 = drop * 0.45,
			Width0 = shape.wide0 * layer.wide,
			Width1 = shape.wide1 * layer.wide,
			Texture = CASCADE,
			TextureMode = Enum.TextureMode.Static,
			TextureLength = layer.tile,
			TextureSpeed = layer.speed,
			Transparency = curve(
				{ 0, 0.55 },
				{ 0.08, layer.clear },
				{ 0.85, layer.clear },
				{ 1, 0.5 }
			),
			Color = ColorSequence.new(layer.color),
			LightInfluence = 1,
			LightEmission = 0.12,
			FaceCamera = true,
			ZOffset = layer.near,
			Segments = 14,
			Parent = anchor,
		})
	end
end

type Spray = { at: Vector3, wide: number, power: number, water: boolean }

-- Место падения. power — сила удара, water — внизу вода: по ней расходится пена.
local function spray(folder: Instance, frame: CFrame, spot: Spray)
	local k, wide = spot.power, spot.wide
	local base = invisible(
		folder,
		"WaterfallSpray",
		Vector3.new(wide, 0.6, math.max(1.5, wide * 0.4)),
		frame * CFrame.new(spot.at)
	)
	Kit.create("ParticleEmitter", { -- плотные всплески
		Texture = SPLASH,
		Rate = 10 + 2.2 * wide,
		Lifetime = range(0.3, 0.5),
		Speed = range(9 * k, 17 * k),
		SpreadAngle = Vector2.new(48, 48),
		Acceleration = Vector3.new(0, -42, 0),
		Rotation = range(0, 360),
		Size = curve({ 0, 1.6 * k }, { 1, 5.4 * k }),
		Transparency = curve({ 0, 0.5 }, { 0.3, 0.25 }, { 1, 1 }),
		LightEmission = 0.25,
		LightInfluence = 0.75,
		ZOffset = 1,
		Parent = base,
	})
	Kit.create("ParticleEmitter", { -- отдельные капли летят дальше
		Texture = DROPS,
		Rate = 6 + wide,
		Lifetime = range(0.35, 0.75),
		Speed = range(14 * k, 24 * k),
		SpreadAngle = Vector2.new(42, 42),
		Acceleration = Vector3.new(0, -46, 0),
		Rotation = range(0, 360),
		Size = curve({ 0, 1.4 * k }, { 1, 6.2 * k }),
		Transparency = curve({ 0, 0.4 }, { 0.6, 0.35 }, { 1, 1 }),
		LightEmission = 0.25,
		LightInfluence = 0.75,
		ZOffset = 1.5,
		Parent = base,
	})
	Kit.create("ParticleEmitter", { -- водяная пыль
		Texture = MIST,
		Rate = 3 + wide * 0.35,
		Lifetime = range(1.8, 3.4),
		Speed = range(3 * k, 8 * k),
		SpreadAngle = Vector2.new(50, 50),
		Drag = 1.2,
		Acceleration = Vector3.new(0, 1.2, 0),
		Rotation = range(0, 360),
		RotSpeed = range(-14, 14),
		Size = curve({ 0, 4 * k }, { 1, 14 * k }),
		Transparency = curve({ 0, 1 }, { 0.2, 0.8 }, { 1, 1 }),
		LightInfluence = 0.9,
		Parent = base,
	})
	if not spot.water then
		return
	end
	-- Белая вода у подножия и круги пены, которые уносит от струи.
	local pool = invisible(
		folder,
		"WaterfallFoam",
		Vector3.new(wide * 1.15, 0.2, wide * 0.7),
		frame * CFrame.new(spot.at + Vector3.new(0, 0.35, -wide * 0.2))
	)
	Kit.create("ParticleEmitter", {
		Texture = WHITE,
		Rate = 9 + wide,
		Lifetime = range(0.6, 1.1),
		Speed = range(0.4, 1.4),
		SpreadAngle = Vector2.new(80, 80),
		Rotation = range(0, 360),
		RotSpeed = range(-50, 50),
		Size = curve({ 0, 2.4 * k }, { 1, 6 * k }),
		Transparency = curve({ 0, 0.7 }, { 0.25, 0.3 }, { 1, 1 }),
		LightInfluence = 0.85,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Parent = pool,
	})
	Kit.create("ParticleEmitter", {
		Texture = RIPPLES,
		Rate = 4 + wide * 0.3,
		Lifetime = range(1.6, 2.8),
		Speed = range(0.02, 0.04),
		Rotation = range(0, 360),
		RotSpeed = range(-12, 12),
		Size = curve({ 0, 4 * k }, { 1, 19 * k }),
		Transparency = curve({ 0, 1 }, { 0.15, 0.45 }, { 0.6, 0.7 }, { 1, 1 }),
		LightInfluence = 0.9,
		Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
		Parent = pool,
	})
end

local function rainbow(folder: Instance, frame: CFrame, at: Vector3)
	local spot = invisible(folder, "WaterfallRainbow", Vector3.one, frame * CFrame.new(at))
	Kit.create("ParticleEmitter", {
		Texture = RAINBOW,
		Rate = 0.22,
		Lifetime = range(8, 9),
		Speed = range(0.01, 0.01),
		Size = NumberSequence.new(17),
		Transparency = curve({ 0, 1 }, { 0.4, 0.94 }, { 0.6, 0.94 }, { 1, 1 }),
		LightEmission = 0.6,
		LightInfluence = 1, -- ночью радуги нет
		Parent = spot,
	})
end

-- Русло от кромки до кромки: пенный поток по камню.
local function run(anchor: Part, from: Vector3, to: Vector3, wide: number)
	local a = Kit.create("Attachment", { Position = from, Parent = anchor })
	local b = Kit.create("Attachment", { Position = to, Parent = anchor })
	Kit.create("Beam", {
		Attachment0 = a,
		Attachment1 = b,
		Width0 = wide,
		Width1 = wide * 1.1,
		Texture = CASCADE,
		TextureMode = Enum.TextureMode.Static,
		TextureLength = 9,
		TextureSpeed = 0.9,
		Transparency = curve({ 0, 0.5 }, { 0.3, 0.15 }, { 1, 0.3 }),
		Color = ColorSequence.new(Color3.fromRGB(226, 242, 248)),
		LightInfluence = 1,
		FaceCamera = true,
		ZOffset = 0.6,
		Parent = anchor,
	})
end

-- Ближний: пороги. Места струй сняты лучами с модели lagoon_falls.
local STEPS: { Jet } = {
	{
		from = Vector3.new(-0.6, -0.8, 0.4),
		to = Vector3.new(-1.6, -26, -4),
		wide0 = 6.4,
		wide1 = 9,
		bulge = 5,
	},
	{
		from = Vector3.new(-5, -26.2, -8.6),
		to = Vector3.new(-6, -52, -15.5),
		wide0 = 4.4,
		wide1 = 7.4,
		bulge = 7,
	},
	{
		from = Vector3.new(5.4, -26.6, -9),
		to = Vector3.new(8.4, -41, -16.6),
		wide0 = 3,
		wide1 = 4.8,
		bulge = 6,
	},
	{
		from = Vector3.new(9.8, -41.2, -17.6),
		to = Vector3.new(10.6, -52, -22.5),
		wide0 = 4,
		wide1 = 6,
		bulge = 4,
	},
	{
		from = Vector3.new(1.4, -27.4, -11.6),
		to = Vector3.new(1, -52, -15),
		wide0 = 0.9,
		wide1 = 2.2,
		bulge = 2,
	},
}
local HITS: { Spray } = {
	{ at = Vector3.new(-1.6, -26, -5), wide = 6, power = 0.62, water = false },
	{ at = Vector3.new(8.4, -41, -17), wide = 4, power = 0.5, water = false },
	{ at = Vector3.new(-6, -52, -16.5), wide = 8, power = 1, water = true },
	{ at = Vector3.new(10.6, -52, -23.5), wide = 6, power = 0.72, water = true },
	{ at = Vector3.new(1, -52, -16), wide = 2.5, power = 0.45, water = true },
}

local function frameOf(fall: Bay.Fall): CFrame
	local out = Vector3.new(fall.outX, 0, fall.outZ)
	local lip = Vector3.new(fall.x, fall.top, fall.z) + out * 2.5
	return CFrame.lookAt(lip, lip + out)
end

local function curtain(folder: Instance, fall: Bay.Fall)
	local frame = frameOf(fall)
	local k = fall.top / 52.3 -- у модели 52,3 студа от кромки до пены
	Skins.place("nature_waterfall", frame, folder, k)
	local anchor = invisible(folder, "WaterfallStreams", Vector3.one, frame)
	for _, x in { -3.4, 0.2, 3.6 } do
		jet(anchor, {
			from = Vector3.new(x * k, -0.6, -1.5),
			to = Vector3.new(x * k * 1.15, -fall.top, -5.4 * k),
			wide0 = 4.4 * k,
			wide1 = 5.6 * k,
			bulge = 4,
		})
	end
	spray(folder, frame, {
		at = Vector3.new(0, -fall.top, -6 * k),
		wide = 13 * k,
		power = 1.5,
		water = true,
	})
end

function Falls.build(folder: Instance)
	for i, fall in Bay.FALLS do
		local frame = frameOf(fall)
		if i > 1 or not Skins.has("lagoon_falls") then
			curtain(folder, fall)
			continue
		end
		local anchor = invisible(folder, "WaterfallStreams", Vector3.one, frame)
		run(anchor, Vector3.new(-0.4, -0.5, 7), Vector3.new(-0.6, -0.9, 0.2), 4.6)
		run(anchor, Vector3.new(-1.6, -26, -3.6), Vector3.new(-5, -26.1, -8.6), 4)
		run(anchor, Vector3.new(0.6, -26.2, -3), Vector3.new(5.4, -26.5, -9), 2.6)
		run(anchor, Vector3.new(8.4, -40.8, -16.4), Vector3.new(9.8, -41, -17.8), 4.2)
		for _, shape in STEPS do
			jet(anchor, shape)
		end
		for _, spot in HITS do
			spray(folder, frame, spot)
		end
		rainbow(folder, frame, Vector3.new(-1, -40, -28))
	end
end

return Falls
