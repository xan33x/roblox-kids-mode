--!strict
-- Вид моря на клиенте:
--   под водой и внутри аквариума — синий тон, мягкая даль и взвесь в воде;
--   в море вода ещё и густая: дальше пары десятков студов всё тонет в синеве, а чем глубже, тем
--     темнее;
--   у берега накатывает пена прибоя.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local SeaColors = require(ReplicatedStorage.Shared.SeaColors)
local Ui = require(script.Parent.Parent.Ui)

local SeaView = {}

local H = Config.Harbor
local FOAM = "rbxasset://textures/particles/smoke_main.dds"
local WHITE = Color3.new(1, 1, 1)
local SURF_Y = 0.7
local BEHIND_GLASS = -34 -- отсюда вглубь суши море уже видно сквозь стёкла аквариумов
-- Насколько сильно красит вода: в океане полностью, в аквариуме слабее — цвета рыб важнее.
local OCEAN, TANK = 1, 0.4

-- Дымку под водой Roblox считает по самой воде Terrain: чем она прозрачнее, тем дальше видно. С
-- пирса вода прозрачная, а нырнул — густая. Над «Голубой дырой» чуть чище, чтобы видеть её дно.
local MURK = { reef = 0.06, hole = 0.17 }
local SHALLOW, ABYSS = Color3.fromRGB(12, 104, 136), Color3.fromRGB(8, 78, 118)

local function inside(part: BasePart, point: Vector3): boolean
	local p = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2
	return math.abs(p.X) < half.X and math.abs(p.Y) < half.Y and math.abs(p.Z) < half.Z
end

-- Прибой: клубы пены лежат на воде вдоль кромки, накатывают на песок и отходят.
-- Берег разбит на участки, работают только ближние к камере — так дешевле для телефона.
local function buildSurf(): (number, number) -> ()
	local half, length, near = 150, 60, 110
	local strips: { { part: BasePart, foam: ParticleEmitter, x: number } } = {}
	for x = -half + length / 2, half - length / 2, length do
		local part = Ui.new("Part", {
			Name = "Surf",
			Size = Vector3.new(length, 0.05, 2.6),
			Transparency = 1,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = workspace,
		})
		local foam = Ui.new("ParticleEmitter", {
			Texture = FOAM,
			Enabled = false,
			Shape = Enum.ParticleEmitterShape.Box,
			ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
			-- Частица перпендикулярна скорости, а скорость направлена вверх: клуб лежит плашмя.
			Orientation = Enum.ParticleOrientation.VelocityPerpendicular,
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.zero,
			Speed = NumberRange.new(0.02),
			LockedToPart = true,
			Rate = 26,
			Lifetime = NumberRange.new(2.5, 4),
			Rotation = NumberRange.new(0, 360),
			LightInfluence = 1,
			Color = ColorSequence.new(Color3.fromRGB(206, 220, 228)), -- чистый белый выгорал
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1.8),
				NumberSequenceKeypoint.new(1, 4),
			}),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.25, 0.58),
				NumberSequenceKeypoint.new(0.6, 0.64),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = part,
		})
		table.insert(strips, { part = part, foam = foam, x = x })
	end
	return function(t: number, eyeX: number)
		for _, strip in strips do
			local active = math.abs(strip.x - eyeX) < near
			strip.foam.Enabled = active
			if active then
				-- Ниже SURF_Y пену накрывают волны воды Terrain.
				local swing = math.sin(t * 0.6 + strip.x * 0.02)
				strip.part.Position =
					Vector3.new(strip.x, H.WaterLevel + SURF_Y, H.ShoreZ + 1 - 1.6 * swing)
			end
		end
	end
end

function SeaView.start()
	local harbor = workspace:WaitForChild("Harbor")
	local backing = workspace:WaitForChild("WaterBehindGlass") :: BasePart
	local tanks: { BasePart } = {}
	local function track(inst: Instance)
		if inst.Name == "Water" and inst:IsA("BasePart") then
			table.insert(tanks, inst)
		end
	end
	for _, inst in harbor:GetDescendants() do
		track(inst)
	end
	harbor.DescendantAdded:Connect(track)

	local grade = Ui.new("ColorCorrectionEffect", { Enabled = false, Parent = Lighting })
	local blur = Ui.new("BlurEffect", { Size = 0, Enabled = false, Parent = Lighting })
	local far = Ui.new("DepthOfFieldEffect", {
		FocusDistance = 12,
		InFocusRadius = 26,
		NearIntensity = 0,
		FarIntensity = 0,
		Enabled = false,
		Parent = Lighting,
	})
	-- Взвесь: мелкие светлые точки медленно всплывают вокруг камеры.
	local cloud = Ui.new("Part", {
		Name = "Plankton",
		Size = Vector3.new(44, 22, 44),
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = workspace,
	})
	local motes = Ui.new("ParticleEmitter", {
		Texture = FOAM,
		Enabled = false,
		Rate = 34,
		Lifetime = NumberRange.new(4, 7),
		Speed = NumberRange.new(0.2, 0.7),
		SpreadAngle = Vector2.new(180, 180),
		Color = ColorSequence.new(Color3.fromRGB(215, 245, 255)),
		LightEmission = 0.4,
		Size = NumberSequence.new(0.09),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.45),
			NumberSequenceKeypoint.new(0.7, 0.45),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = cloud,
	})

	local surf = buildSurf()
	local depth = 0
	local water = SeaColors.water(Config.Zones[1].water)

	local terrain = workspace.Terrain
	local clear: number? = nil -- прозрачность воды над поверхностью: вернуть, когда вынырнул
	local function murky(on: boolean, eye: Vector3)
		if not on then
			if clear then
				terrain.WaterTransparency = clear
				terrain.WaterColor = backing.Color -- её красит DayNight по времени суток
				clear = nil
			end
			return
		end
		clear = clear or terrain.WaterTransparency
		local B = H.BlueHole
		local out = Vector2.new(eye.X - B.X, eye.Z - B.Z).Magnitude - B.Radius
		local over = 1 - math.clamp(out / 8, 0, 1)
		local deep = math.clamp((H.WaterLevel - eye.Y) / 24, 0, 1)
		-- Ночью вода темнеет вместе с небом: яркость берём у общего света.
		local day = math.clamp(Lighting.OutdoorAmbient.G / 0.48, 0.3, 1)
		local color = SHALLOW:Lerp(ABYSS, deep)
		terrain.WaterColor = Color3.new(color.R * day, color.G * day, color.B * day)
		terrain.WaterTransparency = MURK.reef + (MURK.hole - MURK.reef) * over
	end

	RunService.RenderStepped:Connect(function(dt: number)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		surf(os.clock(), eye.X)

		local target = 0
		if eye.Z > H.ShoreZ and eye.Y < H.WaterLevel - 0.1 then
			target = OCEAN
		else
			for _, tank in tanks do
				if inside(tank, eye) then
					target = TANK
					break
				end
			end
		end
		murky(target == OCEAN, eye)
		-- Непрозрачная плоскость нужна только тому, кто смотрит на океан сквозь стекло аквариума:
		-- с пляжа и пирса она прятала бы дно, а под водой стала бы потолком.
		backing.Transparency = if eye.Z < BEHIND_GLASS and target < OCEAN then 0 else 1

		depth += (target - depth) * (1 - math.exp(-9 * dt))
		if target == 0 and depth < 0.01 then
			depth = 0
		end
		local under = depth > 0
		grade.Enabled = under
		blur.Enabled = under
		far.Enabled = under
		motes.Enabled = target > 0
		if under then
			local h, s = water:ToHSV()
			grade.TintColor = WHITE:Lerp(Color3.fromHSV(h, s * 0.42, 1), depth)
			grade.Contrast = 0.08 * depth
			grade.Brightness = -0.03 * depth
			-- В аквариуме только тон: рыб за стеклом должно быть видно чётко.
			local murk = math.max(0, (depth - TANK) / (OCEAN - TANK))
			blur.Size = 3 * murk
			far.FarIntensity = 0.55 * murk
			cloud.CFrame = CFrame.new(eye)
		end
	end)
end

return SeaView
