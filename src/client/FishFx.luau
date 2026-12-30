--!strict
-- Сияние редкостей и искры мутаций: свет, частицы и кайма на рыбе. Только у клиента.
-- Common–Rare без сияния: чем реже рыба, тем заметнее она издалека.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Sprites = require(script.Parent.Sprites)
local Ui = require(script.Parent.Ui)
local VoxFx = require(script.Parent.VoxFx)

local FishFx = {}

local SPARK, SMOKE, FIRE = Sprites.Id.glint, Sprites.Id.mote, Sprites.Id.ember

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

export type Handle = { destroy: () -> (), enable: (on: boolean) -> () }

-- Сила сияния: light — яркость, spark — искр в секунду, aura — дымка цвета редкости.
type Glow = { color: Color3, light: number, spark: number, aura: number, texture: string }
local GLOW: { [string]: Glow } = {
	epic = { color = rgb(178, 104, 255), light = 0.9, spark = 5, aura = 0, texture = SPARK },
	legendary = { color = rgb(255, 190, 60), light = 1.4, spark = 10, aura = 3, texture = SPARK },
	mythic = { color = rgb(255, 84, 150), light = 1.8, spark = 13, aura = 6, texture = SPARK },
	secret = { color = rgb(214, 226, 255), light = 2.2, spark = 18, aura = 8, texture = SPARK },
	monster = { color = rgb(255, 58, 40), light = 2.8, spark = 16, aura = 10, texture = FIRE },
}
-- Частицы мутаций. rise — всплывают (+) или падают (−), haze — ещё и дымка этого цвета.
type Aura = {
	color: ColorSequence,
	light: Color3,
	spark: number,
	texture: string,
	rise: number,
	size: number,
	haze: Color3?,
}
local function two(a: Color3, b: Color3): ColorSequence
	return ColorSequence.new(a, b)
end
local MUTATION: { [string]: Aura } = {
	silver = {
		color = two(rgb(255, 255, 255), rgb(190, 206, 230)),
		light = rgb(220, 230, 245),
		spark = 7,
		texture = SPARK,
		rise = 0,
		size = 0.09,
	},
	gold = {
		color = two(rgb(255, 240, 160), rgb(255, 180, 40)),
		light = rgb(255, 205, 90),
		spark = 12,
		texture = SPARK,
		rise = 0,
		size = 0.11,
	},
	frost = {
		color = two(rgb(255, 255, 255), rgb(170, 228, 255)),
		light = rgb(160, 225, 255),
		spark = 12,
		texture = SPARK,
		rise = -0.35,
		size = 0.07,
		haze = rgb(200, 238, 255),
	},
	ember = {
		color = two(rgb(255, 220, 110), rgb(255, 70, 20)),
		light = rgb(255, 120, 40),
		spark = 16,
		texture = FIRE,
		rise = 0.7,
		size = 0.13,
	},
	toxic = {
		color = two(rgb(200, 255, 120), rgb(70, 200, 40)),
		light = rgb(130, 255, 80),
		spark = 11,
		texture = SPARK,
		rise = 0.45,
		size = 0.1,
		haze = rgb(110, 230, 60),
	},
	diamond = {
		color = two(rgb(255, 255, 255), rgb(130, 226, 255)),
		light = rgb(150, 230, 255),
		spark = 18,
		texture = SPARK,
		rise = 0,
		size = 0.14,
	},
	shadow = {
		color = two(rgb(150, 110, 220), rgb(40, 24, 70)),
		light = rgb(120, 80, 200),
		spark = 8,
		texture = SPARK,
		rise = 0.3,
		size = 0.08,
		haze = rgb(30, 20, 48),
	},
	rainbow = {
		color = ColorSequence.new({
			ColorSequenceKeypoint.new(0, rgb(255, 90, 110)),
			ColorSequenceKeypoint.new(0.3, rgb(255, 220, 80)),
			ColorSequenceKeypoint.new(0.6, rgb(90, 240, 150)),
			ColorSequenceKeypoint.new(1, rgb(120, 130, 255)),
		}),
		light = rgb(255, 150, 230),
		spark = 20,
		texture = SPARK,
		rise = 0.1,
		size = 0.12,
	},
	galaxy = {
		color = two(rgb(255, 255, 255), rgb(190, 130, 255)),
		light = rgb(170, 110, 255),
		spark = 22,
		texture = SPARK,
		rise = 0,
		size = 0.09,
		haze = rgb(110, 60, 220),
	},
	abyssal = {
		color = two(rgb(120, 210, 255), rgb(20, 50, 140)),
		light = rgb(70, 130, 255),
		spark = 15,
		texture = SPARK,
		rise = -0.2,
		size = 0.11,
		haze = rgb(10, 26, 70),
	},
}

-- Цвет редкости для надписей и света: Secret в справочнике почти чёрный, его не видно.
function FishFx.color(rarityId: string): Color3
	if rarityId == "secret" then
		return rgb(225, 225, 240)
	end
	local rarity = Config.RarityById[rarityId]
	return if rarity then rarity.color else Color3.new(1, 1, 1)
end

local function bodyOf(model: Model): BasePart?
	local best: BasePart? = nil
	local volume = 0
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 then
			local v = part.Size.X * part.Size.Y * part.Size.Z
			if v > volume then
				best, volume = part, v
			end
		end
	end
	return best
end

local function puff(size: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.25, size),
		NumberSequenceKeypoint.new(1, 0),
	})
end

local function handle(made: { Instance }, toggles: { any }, show: VoxFx.Show?): Handle
	local shown = true
	return {
		destroy = function()
			for _, inst in made do
				inst:Destroy()
			end
			if show then
				show.destroy()
			end
		end,
		enable = function(on: boolean)
			if on ~= shown then
				shown = on
				for _, inst in toggles do
					inst.Enabled = on
				end
				if show then
					show.enable(on)
				end
			end
		end,
	}
end

-- outline — кайма по силуэту (дорогая, движок рисует их не больше трёх десятков);
-- rate — множитель частиц: в аквариуме меньше, в кадре катсцены больше.
function FishFx.attach(model: Model, outline: boolean?, rate: number?): Handle?
	local id = model:GetAttribute("FishId")
	local fish = if typeof(id) == "string" then Config.FishById[id] else nil
	local mutationId = model:GetAttribute("Mutation")
	local glow = if fish then GLOW[fish.rarity] else nil
	local mutation = if typeof(mutationId) == "string" then MUTATION[mutationId] else nil
	local body = bodyOf(model)
	local extents = model:GetExtentsSize()
	local size = math.max(extents.X, extents.Y, extents.Z)
	-- Полное шоу — только в кадре улова и над головой: в аквариуме рыб десяток.
	local show = if outline
		then VoxFx.attach(model, size, if rate and rate > 1 then 1 else 0.5)
		else nil
	if not body or not (glow or mutation or show or (typeof(id) == "string" and VoxFx.has(id))) then
		return show
	end
	local k = rate or 1
	local made: { Instance } = {}
	local toggles: { any } = {}

	local function emitter(props: { [string]: any })
		props.Shape = Enum.ParticleEmitterShape.Box
		props.ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume
		props.SpreadAngle = Vector2.new(180, 180)
		props.Parent = body
		local e = Ui.new("ParticleEmitter", props)
		table.insert(made, e)
		table.insert(toggles, e)
	end

	-- Пыль стихии рыбы: и в аквариуме, где полного шоу нет. В кадре улова её рисует само шоу.
	local bits, sprite = nil, "mote"
	if typeof(id) == "string" then
		bits, sprite = VoxFx.dust(id)
	end
	if bits and not show then
		local spin = if sprite == "bubble" or sprite == "mote" or sprite == "ember" then 0 else 70
		for i = 1, 2 do
			emitter({
				Texture = Sprites.Id[sprite],
				Color = ColorSequence.new(bits[i]:Lerp(Ui.WHITE, 0.3), bits[i]),
				LightEmission = if sprite == "leaf" or sprite == "petal" then 0.1 else 0.6,
				LightInfluence = 0,
				Rate = (1.6 + (if glow then glow.spark * 0.14 else 0)) * k,
				Lifetime = NumberRange.new(1.2, 2.2),
				Speed = NumberRange.new(0.2, 0.7),
				Acceleration = Vector3.new(0, size * 0.1, 0),
				Rotation = NumberRange.new(0, spin * 5),
				RotSpeed = NumberRange.new(-spin, spin),
				Transparency = Sprites.Soft,
				Size = puff(size * 0.05),
			})
		end
	end
	if glow and not bits then
		emitter({
			Texture = glow.texture,
			Color = ColorSequence.new(glow.color:Lerp(Color3.new(1, 1, 1), 0.45), glow.color),
			LightEmission = 1,
			LightInfluence = 0,
			Rate = glow.spark * k,
			Lifetime = NumberRange.new(0.7, 1.4),
			Speed = NumberRange.new(0.2, 0.9),
			Acceleration = Vector3.new(0, size * 0.18, 0),
			RotSpeed = NumberRange.new(-120, 120),
			Rotation = NumberRange.new(0, 360),
			Size = puff(size * 0.075),
		})
		if glow.aura > 0 then
			emitter({
				Texture = SMOKE,
				Color = ColorSequence.new(glow.color),
				LightEmission = 0.9,
				LightInfluence = 0,
				ZOffset = -size * 0.4,
				Rate = glow.aura * k,
				Lifetime = NumberRange.new(0.9, 1.5),
				Speed = NumberRange.new(0.1, 0.4),
				RotSpeed = NumberRange.new(-40, 40),
				Rotation = NumberRange.new(0, 360),
				Size = puff(size * 0.42),
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.4, 0.78),
					NumberSequenceKeypoint.new(1, 1),
				}),
			})
		end
	end
	if mutation then
		emitter({
			Texture = mutation.texture,
			Color = mutation.color,
			LightEmission = 1,
			LightInfluence = 0,
			Rate = mutation.spark * k,
			Lifetime = NumberRange.new(0.4, 0.95),
			Speed = NumberRange.new(0, 0.3),
			Acceleration = Vector3.new(0, size * mutation.rise, 0),
			RotSpeed = NumberRange.new(-200, 200),
			Rotation = NumberRange.new(0, 360),
			Size = puff(size * mutation.size * 0.8),
			ZOffset = size * 0.12,
		})
		if mutation.haze then
			emitter({
				Texture = SMOKE,
				Color = ColorSequence.new(mutation.haze),
				LightEmission = 0,
				LightInfluence = 0.3,
				Rate = 6 * k,
				Lifetime = NumberRange.new(0.8, 1.4),
				Speed = NumberRange.new(0.1, 0.5),
				Acceleration = Vector3.new(0, size * mutation.rise * 0.3, 0),
				RotSpeed = NumberRange.new(-40, 40),
				Rotation = NumberRange.new(0, 360),
				Size = puff(size * 0.36),
				Transparency = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 1),
					NumberSequenceKeypoint.new(0.4, 0.62),
					NumberSequenceKeypoint.new(1, 1),
				}),
			})
		end
	end
	if not (glow or mutation) then
		-- У обычной рыбы света нет, только пыль.
		return handle(made, toggles, show)
	end
	local light = Ui.new("PointLight", {
		Color = if mutation then mutation.light else (glow :: Glow).color,
		Brightness = if glow then glow.light else 0.9,
		Range = math.clamp(size * 2.2, 6, 26),
		Shadows = false,
		Parent = body,
	})
	-- В аквариуме рыб десяток: их лампы складывались в белое пятно и засвечивали всё вокруг.
	-- Там рыба светится слабо, только своим цветом на песке.
	if not outline then
		light.Brightness *= 0.12
		light.Range = math.clamp(size * 1.3, 4, 10)
	end
	table.insert(made, light)
	table.insert(toggles, light)
	if outline and glow and glow.aura > 0 then
		local edge = Ui.new("Highlight", {
			FillTransparency = 1,
			OutlineColor = glow.color,
			OutlineTransparency = 0.15,
			DepthMode = Enum.HighlightDepthMode.Occluded,
			Adornee = model,
			Parent = model,
		})
		table.insert(made, edge)
		table.insert(toggles, edge)
	end

	return handle(made, toggles, show)
end

return FishFx
