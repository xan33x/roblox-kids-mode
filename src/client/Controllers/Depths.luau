--!strict
-- «Голубая дыра» перед пирсом: провал в дне, куда падает крючок (Config.Harbor.BlueHole). Рельеф
-- вырезает сервер (Game/Bay), а здесь — то, что внутри: стены и уступы первого биома, как в сцене
-- погружения, и далеко на дне гнездо со светящимся яйцом. Нырнул — видно, откуда берутся яйца.
-- Вниз не пускает течение: из дыры бьют пузыри и мягко выносят пловца наверх. Подсказка над дырой
-- говорит, что глубже достаёт только удочка.
-- Всё это есть только у клиента и только пока камера рядом: телефону лишнее рисовать незачем.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local AquariumSwim = require(script.Parent.AquariumSwim)
local Config = require(ReplicatedStorage.Shared.Config)
local Egg = require(script.Parent.Parent.Egg)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Ui = require(script.Parent.Parent.Ui)

local Depths = {}

local H = Config.Harbor
local HOLE = H.BlueHole
local WATER = H.WaterLevel
local FLOOR = Vector3.new(HOLE.X, HOLE.Floor, HOLE.Z)
local RANGE = 120 -- дальше камеры дыру не рисуем
-- Течение: начинается у кромки и к полу барьера становится сильнее пловца.
local CURRENT = { top = -15, bottom = -25, speed = 30 }

local HINT = -7 -- нырнул над дырой глубже — подсказка про удочку

local function overHole(at: Vector3): boolean
	return Vector2.new(at.X - HOLE.X, at.Z - HOLE.Z).Magnitude < HOLE.Radius + 4
end

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function ghost(parent: Instance, props: { [string]: any }): BasePart
	props.Anchored = true
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	props.CastShadow = false
	props.Transparency = props.Transparency or 1
	props.Parent = parent
	return Ui.new("Part", props)
end

-- Сюда почти не доходит солнце: светлый песок уступов иначе светится.
local function dim(model: Instance)
	for _, inst in model:GetDescendants() do
		if inst:IsA("SurfaceAppearance") then
			inst.Color = rgb(150, 158, 160)
		end
	end
end

-- Модель из сцены погружения стоит лицом к середине дыры.
local function ring(
	name: string,
	parent: Instance,
	a: number,
	out: number,
	y: number,
	scale: number
)
	local at = Vector3.new(HOLE.X + math.cos(a) * out, y, HOLE.Z + math.sin(a) * out)
	local middle = Vector3.new(HOLE.X, y, HOLE.Z)
	local model =
		Skins.place(name, CFrame.lookAt(at, middle) * CFrame.Angles(0, math.pi, 0), parent, scale)
	for _, part in if model then model:GetDescendants() else {} do
		if part:IsA("BasePart") then
			part.CastShadow = false
		end
	end
	if model then
		dim(model)
	end
end

local function build(folder: Folder): Egg.Egg
	-- Два яруса стен вперемежку, между ними уступы с живностью.
	for tier = 0, 1 do
		for i = 0, 5 do
			local a = (i + tier * 0.5) * math.pi / 3
			ring(
				if (i + tier) % 2 == 0 then "dive_cliff_pier_a" else "dive_cliff_pier_b",
				folder,
				a,
				HOLE.Radius + 3 + (i % 2) * 1.5,
				-44 - tier * 26,
				0.62
			)
		end
	end
	for i, spot in { { 0.4, -31 }, { 2.3, -40 }, { 4.2, -35 }, { 5.4, -50 }, { 1.5, -56 } } do
		ring(
			if i % 2 == 0 then "dive_shelf_pier_a" else "dive_shelf_pier_b",
			folder,
			spot[1],
			HOLE.Radius - 1,
			spot[2],
			0.7
		)
	end
	-- Дно: гнездо, яйцо и обломок корабля рядом.
	local nest =
		Skins.place("dive_nest_pier", CFrame.new(FLOOR + Vector3.new(0, 6, 0)), folder, 1.15)
	if nest then
		dim(nest)
	end
	Skins.place(
		"tank_wreck",
		CFrame.new(FLOOR + Vector3.new(-13, 4, 8)) * CFrame.Angles(0.1, 0.8, 0.14),
		folder,
		1.1
	)
	local lamp = ghost(folder, { Size = Vector3.one, Position = FLOOR + Vector3.new(0, 14, 0) })
	Ui.new("PointLight", {
		Color = rgb(255, 226, 150),
		Range = 30,
		Brightness = 0.45,
		Shadows = false,
		Parent = lamp,
	})
	-- Свет от яйца столбом поднимается к кромке: по нему видно, куда глубоко.
	local low = Ui.new("Attachment", { Position = Vector3.new(0, -6, 0), Parent = lamp })
	local high = Ui.new("Attachment", { Position = Vector3.new(0, 44, 0), Parent = lamp })
	Ui.new("Beam", {
		Attachment0 = low,
		Attachment1 = high,
		Width0 = 9,
		Width1 = 20,
		FaceCamera = true,
		LightEmission = 0.4,
		LightInfluence = 0,
		Color = ColorSequence.new(rgb(255, 236, 170), rgb(120, 220, 240)),
		Transparency = NumberSequence.new(0.86, 1),
		Parent = lamp,
	})

	-- Течение: столб пузырей со дна и пенная муть у кромки.
	local vent = ghost(folder, {
		Size = Vector3.new(HOLE.Radius * 1.3, 0.2, HOLE.Radius * 1.3),
		Position = Vector3.new(HOLE.X, -46, HOLE.Z),
	})
	Ui.new("ParticleEmitter", {
		Texture = H.Aquarium.Textures.Bubble,
		Rate = 30,
		Lifetime = NumberRange.new(2.2, 3),
		Speed = NumberRange.new(11, 16),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(6, 6),
		Shape = Enum.ParticleEmitterShape.Cylinder,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		LightInfluence = 0.4,
		Size = NumberSequence.new(0.35, 1.1),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.2, 0.25),
			NumberSequenceKeypoint.new(0.85, 0.35),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = vent,
	})
	Ui.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/smoke_main.dds",
		Rate = 9,
		Lifetime = NumberRange.new(2.4, 3.4),
		Speed = NumberRange.new(7, 11),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(8, 8),
		Shape = Enum.ParticleEmitterShape.Cylinder,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-20, 20),
		Color = ColorSequence.new(rgb(150, 226, 240)),
		LightInfluence = 0.6,
		Size = NumberSequence.new(4, 10),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.3, 0.86),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Parent = vent,
	})
	return Egg.build(folder, 1)
end

-- Подсказка тому, кто пытается нырнуть глубже: на экране, под полосой цели.
local function buildHint(): (visible: boolean) -> ()
	local gui = Ui.screen("DepthHint", 3)
	gui.IgnoreGuiInset = true
	local holder = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0),
		Position = UDim2.fromScale(0.5, 0.17),
		Size = UDim2.fromOffset(500, 96),
		BackgroundTransparency = 1,
		Visible = false,
		Parent = gui,
	})
	Ui.scaled(holder)
	local pop = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Parent = holder,
	})
	local scale = Ui.new("UIScale", { Parent = pop })
	Ui.icon("rod", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(48, 48),
		Size = UDim2.fromOffset(92, 92),
		Rotation = -8,
		Parent = pop,
	})
	for i, line in { "TOO DEEP TO SWIM!", "CAST YOUR ROD FROM THE PIER" } do
		Ui.label({
			Position = UDim2.fromOffset(100, if i == 1 then 8 else 54),
			Size = UDim2.fromOffset(396, if i == 1 then 44 else 30),
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = line,
			TextColor3 = if i == 1 then Ui.ACCENT else Ui.WHITE,
			Outline = if i == 1 then 4.5 else 3.5,
			Parent = pop,
		})
	end
	return function(visible)
		if holder.Visible == visible then
			return
		end
		holder.Visible = visible
		if visible then
			scale.Scale = 0.3
			TweenService:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 })
				:Play()
		end
	end
end

function Depths.start()
	local folder = Instance.new("Folder")
	folder.Name = "BlueHole"
	local egg: Egg.Egg? = nil
	local keeper: { model: Model, rig: FishModel.Rig }? = nil -- кто-то большой кружит в глубине
	local hint = buildHint()
	local pushed = 0 -- до какого времени показывать подсказку
	local me = Players.LocalPlayer
	local building = false

	local function rootNow(): BasePart?
		local character = me.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		return if root and root:IsA("BasePart") and not root.Anchored then root else nil
	end

	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		local near = not AquariumSwim.veiled
			and eye.Z > H.ShoreZ
			and (eye - Vector3.new(HOLE.X, WATER, HOLE.Z)).Magnitude < RANGE
		if near and not egg and not building then
			building = true
			task.spawn(function()
				egg = build(folder)
				if FishModel.has("sea_turtle") then
					local model = FishModel.create("sea_turtle", 9, nil)
					model.Parent = folder
					keeper = { model = model, rig = FishModel.rig(model) }
				end
			end)
		end
		folder.Parent = if near then workspace else nil
		local root = rootNow()
		if root and overHole(root.Position) and root.Position.Y < HINT then
			pushed = os.clock() + 2.5
		end
		hint(root ~= nil and os.clock() < pushed and not Ui.hasWindow())
		if not near then
			return
		end
		local t = os.clock()
		if egg then
			egg.place(
				CFrame.new(FLOOR + Vector3.new(0, 9 + math.sin(t * 1.1) * 0.4, 0))
					* CFrame.Angles(0, t * 0.5, math.sin(t * 1.7) * 0.05),
				1.3
			)
		end
		if keeper then
			local a = t * 0.22
			local at = Vector3.new(
				HOLE.X + math.cos(a) * 13,
				-44 + math.sin(t * 0.3) * 5,
				HOLE.Z + math.sin(a) * 13
			)
			keeper.model:PivotTo(CFrame.lookAlong(at, Vector3.new(-math.sin(a), 0, math.cos(a))))
			FishModel.animate(keeper.rig, t * 0.8)
		end
	end)

	-- Течение толкает вверх: у кромки еле-еле, глубже — сильнее, чем можно грести.
	RunService.Heartbeat:Connect(function()
		local root = rootNow()
		if not root then
			return
		end
		local at = root.Position
		if at.Y > CURRENT.top or at.Y < HOLE.Floor then
			return
		end
		if not overHole(at) then
			return
		end
		local k = math.clamp((CURRENT.top - at.Y) / (CURRENT.top - CURRENT.bottom), 0, 1)
		local speed = root.AssemblyLinearVelocity
		local push = CURRENT.speed * k * k
		if speed.Y < push then
			root.AssemblyLinearVelocity = Vector3.new(speed.X, push, speed.Z)
		end
	end)
end

return Depths
