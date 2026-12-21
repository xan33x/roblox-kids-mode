--!strict
-- Вид моря на клиенте:
--   цвет воды плавно меняется, когда камера улетает за поплавком в дальние зоны;
--   под водой и внутри аквариума — синий тон, мягкая даль и взвесь в воде;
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
-- Насколько сильно красит вода: в океане полностью, в аквариуме слабее — цвета рыб важнее.
local OCEAN, TANK = 1, 0.4

-- Зона под камерой: та же логарифмическая шкала, что у буйков.
local function zoneAt(z: number): number
	local B = H.Buoys
	local found = 1
	for i = 2, #Config.Zones do
		local start = B.StartZ + B.StudsPerDecade * math.log10(Config.Zones[i].distance / 100)
		if z >= start - 12 then
			found = i
		end
	end
	return found
end

local function inside(part: BasePart, point: Vector3): boolean
	local p = part.CFrame:PointToObjectSpace(point)
	local half = part.Size / 2
	return math.abs(p.X) < half.X and math.abs(p.Y) < half.Y and math.abs(p.Z) < half.Z
end

-- Прибой: клубы пены лежат на воде вдоль кромки, накатывают на песок и отходят.
-- Берег разбит на участки, работают только ближние к камере — так дешевле для телефона.
local function buildSurf(): (number, number) -> ()
	local half, length, near = 330, 60, 110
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
			Rate = 55,
			Lifetime = NumberRange.new(2.5, 4),
			Rotation = NumberRange.new(0, 360),
			LightInfluence = 0.8,
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1.8),
				NumberSequenceKeypoint.new(1, 4),
			}),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.25, 0.25),
				NumberSequenceKeypoint.new(0.6, 0.3),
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
	local terrain = workspace.Terrain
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
	local zone = 1
	local water = SeaColors.water(Config.Zones[1].water)

	RunService.RenderStepped:Connect(function(dt: number)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		surf(os.clock(), eye.X)

		zone = zoneAt(eye.Z)
		local goal = SeaColors.water(Config.Zones[zone].water)
		if goal ~= water then
			water = water:Lerp(goal, 1 - math.exp(-2.5 * dt))
			local left = math.abs(water.R - goal.R)
				+ math.abs(water.G - goal.G)
				+ math.abs(water.B - goal.B)
			if left < 0.004 then
				water = goal
			end
			terrain.WaterColor = water
			backing.Color = water
		end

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
		-- Непрозрачная плоскость нужна только тому, кто смотрит на океан с берега сквозь стекло:
		-- с пирса она прятала бы дно, а под водой стала бы потолком.
		backing.Transparency = if eye.Z < H.ShoreZ and target < OCEAN then 0 else 1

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
