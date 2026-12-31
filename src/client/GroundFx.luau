--!strict
-- Что летит из-под ног: щепки и пыль с досок, песок с пляжа, травинки с землёй, каменная крошка,
-- капли с мокрого причала. Поверхность узнаём лучом под стопой, цвет пыли берём у неё же.
-- Картинки — art/harbor/ground.py: клуб пыли из симуляции (64 кадра) и листы по 16 разных кусочков,
-- каждая частица берёт свой. Звук шага — той же поверхности (Controllers/Footsteps).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Footsteps = require(script.Parent.Controllers.Footsteps)
local Sprites = require(script.Parent.Sprites)
local Ui = require(script.Parent.Ui)

local GroundFx = {}

local GRAVITY = Vector3.new(0, -46, 0)
local WET = Config.Harbor.WaterLevel + 6 -- выше причал уже сухой

type Ground = { at: Vector3, color: Color3, kind: string }

-- Что под точкой. skip — персонаж и всё, что в сцене поставлено для него.
function GroundFx.under(point: Vector3, skip: { Instance }): Ground
	local params = RaycastParams.new()
	params.FilterDescendantsInstances = skip
	params.IgnoreWater = true
	params.RespectCanCollide = true
	local hit = workspace:Raycast(point + Vector3.new(0, 1.5, 0), Vector3.new(0, -7, 0), params)
	if not hit then
		return { at = point, color = Color3.fromRGB(214, 200, 176), kind = "stone" }
	end
	local color = if hit.Instance:IsA("Terrain")
		then workspace.Terrain:GetMaterialColor(hit.Material)
		else (hit.Instance :: BasePart).Color
	return { at = hit.Position, color = color, kind = Footsteps.kind(hit.Material) }
end

local STILL = {
	FlipbookLayout = Enum.ParticleFlipbookLayout.Grid4x4,
	FlipbookMode = Enum.ParticleFlipbookMode.Loop,
	FlipbookFramerate = NumberRange.new(0),
	FlipbookStartRandom = true,
	LightEmission = 0,
	LightInfluence = 1,
	Rotation = NumberRange.new(0, 360),
}

local function with(props: { [string]: any }): { [string]: any }
	local all = table.clone(STILL) :: { [string]: any }
	for key, value in props do
		all[key] = value
	end
	return all
end

-- Кусочки не тают в воздухе: летят, падают и лишь в самом конце пропадают.
local SOLID = Sprites.keys({ { 0, 0 }, { 0.8, 0 }, { 1, 1 } })

local function flat(color: Color3): ColorSequence
	return ColorSequence.new(color)
end

type Kick = {
	from: CFrame, -- низ, вверх — нормаль; летит вдоль +Y
	area: Vector3,
	spread: Vector2,
	power: number,
}

local function bits(kick: Kick, sprite: string, count: number, props: { [string]: any })
	local p = kick.power
	local base = with({
		Acceleration = GRAVITY,
		Drag = 0.6,
		Speed = NumberRange.new(7 * p, 17 * p),
		SpreadAngle = kick.spread,
		EmissionDirection = Enum.NormalId.Top,
		Lifetime = NumberRange.new(0.45, 0.85),
		RotSpeed = NumberRange.new(-620, 620),
		Transparency = SOLID,
		Color = flat(Ui.WHITE),
	})
	for key, value in props do
		base[key] = value
	end
	Sprites.pop(kick.from, kick.area, sprite, math.floor(count + 0.5), { Ui.WHITE }, base)
end

-- Клуб: выдавило из-под стопы, расползается по земле и редеет.
local function dust(kick: Kick, count: number, color: Color3, size: number, solid: number)
	-- В кадре клуб сам растёт и стелется по нижнему краю. Вплотную к земле движок частицы
	-- растворяет, поэтому клуб чуть приподнят и сдвинут к зрителю.
	local wide = size * 1.7
	local at = CFrame.new(kick.from.Position + Vector3.new(0, wide * 0.5 + 0.1, 0))
	Sprites.pop(
		at,
		kick.area * Vector3.new(1.6, 0, 1.6),
		"ground_dust",
		math.floor(count + 0.5),
		{ color },
		{
			FlipbookLayout = Enum.ParticleFlipbookLayout.Grid8x8,
			FlipbookMode = Enum.ParticleFlipbookMode.OneShot,
			LightEmission = 0,
			LightInfluence = 1,
			Color = flat(color),
			ZOffset = 1.2,
			EmissionDirection = Enum.NormalId.Front,
			SpreadAngle = Vector2.new(180, 0),
			Speed = NumberRange.new(0.3 * kick.power, 1.6 * kick.power),
			Drag = 2.5,
			Lifetime = NumberRange.new(0.7, 1.15),
			Rotation = NumberRange.new(-5, 5),
			Size = Sprites.keys({ { 0, wide, wide * 0.15 }, { 1, wide * 1.1, wide * 0.15 } }),
			Transparency = Sprites.keys({ { 0, 1 - solid }, { 0.6, 1 - solid * 0.85 }, { 1, 1 } }),
		}
	)
end

local function sized(a: number, b: number): NumberSequence
	return Sprites.keys({ { 0, (a + b) / 2, (b - a) / 2 }, { 1, (a + b) / 2, (b - a) / 2 } })
end

local function scatter(ground: Ground, kick: Kick)
	local kind, p = ground.kind, kick.power
	local pale = ground.color:Lerp(Ui.WHITE, 0.45)
	if kind == "wood" then
		bits(kick, "ground_wood", 7 * p + 2, {
			Color = flat(Color3.fromRGB(240, 206, 162)),
			Size = sized(0.25, 0.7),
		})
		dust(kick, 1.5 * p + 1, Color3.fromRGB(232, 208, 174), 2.2 * p, 0.6)
	elseif kind == "sand" or kind == "deep" then
		-- Песок летит пластом и на лету рассыпается.
		bits(kick, "ground_sand", 9 * p + 3, {
			Color = flat(Color3.fromRGB(232, 184, 118)), -- темнее пляжа, как песок из-под верхнего слоя
			Size = Sprites.keys({ { 0, 0.9, 0.3 }, { 1, 2.6 * p, 0.6 } }),
			RotSpeed = NumberRange.new(-120, 120),
			Transparency = Sprites.keys({ { 0, 0 }, { 0.55, 0.15 }, { 1, 1 } }),
		})
		dust(kick, 2 * p + 1, Color3.fromRGB(250, 226, 184), 2.7 * p, 0.8)
	elseif kind == "grass" then
		bits(kick, "ground_grass", 9 * p + 2, {
			Size = sized(0.45, 0.95),
			Drag = 1.8,
			Acceleration = GRAVITY * 0.6,
			RotSpeed = NumberRange.new(-380, 380),
			Lifetime = NumberRange.new(0.6, 1.1),
		})
		dust(kick, p + 0.6, Color3.fromRGB(150, 122, 88), 1.7 * p, 0.35)
	elseif kind == "water" then
		bits(kick, "ground_water", 14 * p + 4, { Size = sized(0.3, 0.8) })
	elseif kind == "stone" then
		bits(kick, "ground_stone", 7 * p + 2, {
			Color = flat(ground.color:Lerp(Ui.WHITE, 0.25)),
			Size = sized(0.2, 0.55),
		})
		dust(kick, 1.6 * p + 1, pale, 2.2 * p, 0.6)
	else
		-- Стекло и пластик: крошить нечего, только пыль с подошв да отблеск.
		dust(kick, 1.5 * p + 1, Color3.fromRGB(226, 232, 238), 1.9 * p, 0.4)
	end
	-- Причал у самой воды мокрый: рядом с щепками летят брызги.
	if kind ~= "water" and (kind == "wood" or kind == "metal") and ground.at.Y < WET then
		bits(kick, "ground_water", 5 * p, {
			Size = sized(0.08, 0.26),
			Color = flat(Color3.fromRGB(196, 226, 240)),
			RotSpeed = NumberRange.new(0),
			Rotation = NumberRange.new(-35, 35),
		})
	end
end

-- Картинку, которой нет на экране, движок держит выгруженной, а первый шаг ждать не станет. Пока
-- рыбак глядит на яйцо, у его ног висят по одной почти невидимой частице каждого листа.
function GroundFx.ready(feet: Vector3, seconds: number, skip: { Instance })
	local ground = GroundFx.under(feet, skip)
	local kind = if ground.kind == "deep" then "sand" else ground.kind
	for _, sprite in { "ground_" .. kind, "ground_dust", "ground_water" } do
		if Sprites.Id[sprite] then
			local dusty = sprite == "ground_dust"
			local at = CFrame.new(ground.at + Vector3.new(0, 1, 0))
			Sprites.pop(at, Vector3.one * 0.2, sprite, 1, { Ui.WHITE }, {
				FlipbookLayout = if dusty
					then Enum.ParticleFlipbookLayout.Grid8x8
					else Enum.ParticleFlipbookLayout.Grid4x4,
				Speed = NumberRange.new(0),
				Lifetime = NumberRange.new(seconds),
				Size = NumberSequence.new(1.5),
				Transparency = NumberSequence.new(0.985),
				LightEmission = 0,
				LightInfluence = 1,
			})
		end
	end
end

-- Шаг: way — куда бежит. Из-под носка летит назад и вверх.
function GroundFx.step(foot: Vector3, way: Vector3, power: number, skip: { Instance }): Ground
	local ground = GroundFx.under(foot, skip)
	local across = way:Cross(Vector3.yAxis).Unit
	-- Двумя веерами по бокам: камера бежит впереди, и прямо за спиной ничего не видно.
	for _, side in { -1, 1 } do
		local back = (Vector3.yAxis * 1.15 - way.Unit * 0.45 + across * side * 0.75).Unit
		scatter(ground, {
			from = CFrame.lookAlong(
				ground.at + across * side * 0.35 + Vector3.new(0, 0.12, 0),
				way:Cross(back),
				back
			),
			area = Vector3.new(0.4, 0.1, 0.4),
			spread = Vector2.new(26, 26),
			power = power * 0.85,
		})
	end
	return ground
end

-- Приземлился или оттолкнулся: разлетается кругом из-под обеих ног.
function GroundFx.land(feet: Vector3, power: number, skip: { Instance }): Ground
	local ground = GroundFx.under(feet, skip)
	for _, side in { -1, 1 } do
		scatter(ground, {
			from = CFrame.new(ground.at + Vector3.new(0, 0.12, 0))
				* CFrame.Angles(0, 0, -side * math.rad(42)),
			area = Vector3.new(1, 0.1, 1.6),
			spread = Vector2.new(44, 34),
			power = power * 0.85,
		})
	end
	return ground
end

return GroundFx
