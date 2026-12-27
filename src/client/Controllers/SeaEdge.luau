--!strict
-- Край моря, куда можно доплыть (Config.Harbor.PlayArea.maxZ): дальше заминировано. Стена там
-- невидимая, а понятно это по виду: на воде верёвка с поплавками, на дне щиты с миной, за ними на
-- цепях висят сами мины и мигают. Подплыл — подсказка на экране. Знаков над водой нет: их убрал
-- владелец. Модели щита и мины — art/harbor/mines.py; нет моделей — остаются наброски.
-- Всё только у клиента и только пока камера рядом. Риф и водоросли за краем ставит Game/Reef.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AquariumSwim = require(script.Parent.AquariumSwim)
local Config = require(ReplicatedStorage.Shared.Config)
local Skins = require(ReplicatedStorage.Shared.Skins)
local SwimHint = require(script.Parent.Parent.SwimHint)
local Ui = require(script.Parent.Parent.Ui)

local SeaEdge = {}

local H = Config.Harbor
local WATER = H.WaterLevel
local EDGE = H.PlayArea.maxZ
local LEFT, RIGHT = -88, 92 -- между скалами залива
local FLOOR = -28 -- дно у края почти ровное
local SEEN = 150 -- дальше от края не рисуем
local WARN = 11 -- за столько студов до стены — подсказка
local BLINK = 1.6 -- секунд между вспышками мины: реже раза в секунду
local M = Enum.Material

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local IRON, RUST, RED = rgb(48, 54, 66), rgb(122, 72, 52), rgb(255, 60, 48)
local YELLOW, INK, WOOD = rgb(255, 206, 40), rgb(26, 24, 30), rgb(120, 82, 50)

-- Мины: x, глубина середины, z. Ближние к стене видно и сквозь густую воду.
local MINES = {
	Vector3.new(-80, 6, 119),
	Vector3.new(-68, 14, 117),
	Vector3.new(-55, 4, 118),
	Vector3.new(-43, 11, 121),
	Vector3.new(-30, 17, 117),
	Vector3.new(-18, 5, 118),
	Vector3.new(-6, 13, 120),
	Vector3.new(7, 7, 117),
	Vector3.new(19, 16, 119),
	Vector3.new(31, 4, 118),
	Vector3.new(44, 12, 117),
	Vector3.new(57, 6, 120),
	Vector3.new(69, 15, 118),
	Vector3.new(82, 8, 119),
}

type Props = { [string]: any }
local function piece(parent: Instance, props: Props): Part
	props.Anchored = true
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	props.CastShadow = false
	props.TopSurface = Enum.SurfaceType.Smooth
	props.BottomSurface = Enum.SurfaceType.Smooth
	props.Parent = parent
	return Ui.new("Part", props)
end

-- Цилиндр от точки до точки.
local function rod(parent: Instance, from: Vector3, to: Vector3, d: number, props: Props): Part
	props.Shape = Enum.PartType.Cylinder
	props.Size = Vector3.new((to - from).Magnitude, d, d)
	props.CFrame = CFrame.lookAt((from + to) / 2, to) * CFrame.Angles(0, math.pi / 2, 0)
	return piece(parent, props)
end

type Mine = {
	model: Model,
	base: CFrame,
	phase: number,
	lamp: BasePart,
	light: PointLight,
	lit: boolean,
}

-- Рога и поясок: набросок, пока нет модели.
local function sketchMine(model: Model, at: Vector3, size: number)
	rod(model, at - Vector3.new(0, 0.28, 0), at + Vector3.new(0, 0.28, 0), size + 0.18, {
		Color = RUST,
		Material = M.CorrodedMetal,
	})
	-- Рога: кольцом вокруг и по одному на верхних и нижних боках.
	for i = 1, 10 do
		local ring = if i <= 6 then 0.12 elseif i % 2 == 0 then 0.8 else -0.75
		local a = (if i <= 6 then i / 6 else i / 4) * math.pi * 2 + 0.4
		local flat = math.cos(ring)
		local out = Vector3.new(math.cos(a) * flat, math.sin(ring), math.sin(a) * flat)
		rod(model, at + out * size * 0.44, at + out * (size * 0.5 + 0.75), 0.52, {
			Color = if i % 2 == 0 then RED else IRON:Lerp(Color3.new(1, 1, 1), 0.25),
			Material = M.Metal,
		})
	end
end

local function mine(folder: Instance, spot: Vector3, phase: number): Mine
	local at = Vector3.new(spot.X, WATER - spot.Y, spot.Z)
	local model = Ui.new("Model", { Name = "Mine", Parent = folder })
	local size = 4.4
	local ball = piece(model, {
		Name = "Ball",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * size,
		Position = at,
		Color = IRON,
		Material = M.Metal,
	})
	model.PrimaryPart = ball
	if Skins.place("sea_mine", CFrame.new(at), model) then
		ball.Transparency = 1
	else
		sketchMine(model, at, size)
	end
	local lamp = piece(model, {
		Name = "Lamp",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 1.1,
		Position = at + Vector3.new(0, size * 0.52, 0),
		Color = RED,
		Material = M.Neon,
	})
	local light = Ui.new("PointLight", {
		Color = RED,
		Range = 9,
		Brightness = 0,
		Shadows = false,
		Parent = lamp,
	})
	-- Цепь стоит отдельно от мины: та качается, а груз на дне нет.
	rod(folder, at - Vector3.new(0, size * 0.45, 0), Vector3.new(at.X, FLOOR, at.Z), 0.26, {
		Name = "Chain",
		Color = IRON,
		Material = M.DiamondPlate,
	})
	piece(folder, {
		Name = "Sinker",
		Size = Vector3.new(2.2, 1.6, 2.2),
		Position = Vector3.new(at.X, FLOOR + 0.3, at.Z),
		Color = IRON,
		Material = M.Concrete,
	})
	return {
		model = model,
		base = CFrame.new(at) * CFrame.Angles(0, phase * 3, 0),
		phase = phase,
		lamp = lamp,
		light = light,
		lit = false,
	}
end

-- Щит с миной: читается и без слов. Лицом к берегу (−Z).
local function board(folder: Instance, at: CFrame, wide: number)
	local tall = wide * 0.62
	piece(folder, {
		Name = "Rim",
		Size = Vector3.new(wide + 0.5, tall + 0.5, 0.3),
		CFrame = at * CFrame.new(0, 0, 0.1),
		Color = INK,
		Material = M.SmoothPlastic,
	})
	local face = piece(folder, {
		Name = "Board",
		Size = Vector3.new(wide, tall, 0.3),
		CFrame = at,
		Color = YELLOW,
		Material = M.SmoothPlastic,
	})
	local gui = Ui.new("SurfaceGui", {
		Face = Enum.NormalId.Front,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 40,
		LightInfluence = 0.25,
		MaxDistance = 160,
		Parent = face,
	})
	-- Мина: круг с рогами.
	local mark = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.33),
		Size = UDim2.fromScale(0.4, 0.4),
		SizeConstraint = Enum.SizeConstraint.RelativeYY,
		BackgroundTransparency = 1,
		Parent = gui,
	})
	for i = 1, 4 do
		Ui.new("Frame", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromScale(1.35, 0.17),
			Rotation = i * 45,
			BackgroundColor3 = INK,
			BorderSizePixel = 0,
			Parent = mark,
		})
	end
	local disk = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = INK,
		BorderSizePixel = 0,
		ZIndex = 2,
		Parent = mark,
	})
	Ui.round(disk, UDim.new(0.5, 0))
	local eye = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(0.36, 0.36),
		BackgroundColor3 = RED,
		BorderSizePixel = 0,
		ZIndex = 3,
		Parent = disk,
	})
	Ui.round(eye, UDim.new(0.5, 0))
	Ui.new("TextLabel", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.79),
		Size = UDim2.fromScale(0.92, 0.33),
		BackgroundTransparency = 1,
		FontFace = Ui.HEAVY,
		TextScaled = true,
		TextColor3 = INK,
		Text = "DANGER! MINES",
		Parent = gui,
	})
end

-- Где тут на самом деле песок: у щитов дно выше, чем у самого края.
local function ground(x: number, z: number): number
	local rule = RaycastParams.new()
	rule.FilterType = Enum.RaycastFilterType.Include
	rule.FilterDescendantsInstances = { workspace.Terrain }
	rule.IgnoreWater = true
	local hit = workspace:Raycast(Vector3.new(x, WATER - 4, z), Vector3.new(0, -40, 0), rule)
	return if hit then hit.Position.Y else FLOOR
end

local function build(folder: Folder): { Mine }
	-- Верёвка с поплавками на воде.
	local z = EDGE - 1.5
	rod(folder, Vector3.new(LEFT, WATER + 0.25, z), Vector3.new(RIGHT, WATER + 0.25, z), 0.22, {
		Name = "Rope",
		Color = rgb(240, 232, 210),
		Material = M.Fabric,
	})
	local count = 21
	for i = 0, count - 1 do
		piece(folder, {
			Name = "Float",
			Shape = Enum.PartType.Ball,
			Size = Vector3.one * 1.7,
			Position = Vector3.new(LEFT + (RIGHT - LEFT) * i / (count - 1), WATER + 0.3, z),
			Color = if i % 2 == 0 then RED else rgb(246, 246, 246),
			Material = M.SmoothPlastic,
		})
	end
	-- Щиты на дне: их видит тот, кто плывёт вдоль рифа.
	for i, x in H.MineSigns.x do
		local base = CFrame.new(x, ground(x, H.MineSigns.z) + 10.6, H.MineSigns.z)
			* CFrame.Angles(0, 0, (i % 3 - 1) * 0.07)
		if not Skins.place("mine_sign", base * CFrame.new(0, -11, 0), folder) then
			for _, side in { -2.6, 2.6 } do
				local top, low =
					base * Vector3.new(side, 1.6, 0.4), base * Vector3.new(side, -11.5, 0.4)
				rod(folder, low, top, 0.55, { Name = "Post", Color = WOOD, Material = M.Wood })
			end
			board(folder, base, 7)
		end
		Ui.new("PointLight", {
			Color = rgb(255, 226, 150),
			Range = 14,
			Brightness = 0.8,
			Shadows = false,
			Parent = piece(folder, {
				Name = "Glow",
				Size = Vector3.one * 0.2,
				Transparency = 1,
				CFrame = base * CFrame.new(0, 1, -4),
			}),
		})
	end
	local mines: { Mine } = {}
	for i, spot in MINES do
		mines[i] = mine(folder, spot, (i * 0.618) % 1)
	end
	return mines
end

function SeaEdge.start()
	local me = Players.LocalPlayer
	local folder = Instance.new("Folder")
	folder.Name = "SeaEdge"
	local mines: { Mine }? = nil
	local hint = SwimHint.build("alert", "DANGER! MINES!", "TURN BACK TO THE REEF")
	local warned = 0

	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		local near = not AquariumSwim.veiled and math.abs(eye.Z - EDGE) < SEEN
		if near and not mines then
			mines = build(folder)
		end
		folder.Parent = if near then workspace else nil
		local character = me.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if
			root
			and root:IsA("BasePart")
			and not root.Anchored
			and root.Position.Z > EDGE - WARN
			and root.Position.Y < WATER + 4
		then
			warned = os.clock() + 1.2
		end
		hint(os.clock() < warned and not Ui.hasWindow())
		if not near or not mines then
			return
		end
		local t = os.clock()
		for _, one in mines do
			local at = one.base.Position
			if (at - eye).Magnitude < 90 then
				-- Ходит на цепи, как маятник вверх ногами.
				local sway = CFrame.Angles(
					math.sin(t * 0.7 + one.phase * 20) * 0.09,
					0,
					math.cos(t * 0.6 + one.phase * 31) * 0.09
				)
				one.model:PivotTo(
					one.base * CFrame.new(math.sin(t * 0.7 + one.phase * 20) * 0.35, 0, 0) * sway
				)
			end
			local lit = (t / BLINK + one.phase) % 1 < 0.3
			if lit ~= one.lit then
				one.lit = lit
				one.lamp.Color = if lit then rgb(255, 120, 96) else rgb(96, 22, 24)
				one.light.Brightness = if lit then 1 else 0
			end
		end
	end)
end

return SeaEdge
