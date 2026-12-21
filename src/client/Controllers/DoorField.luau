--!strict
-- Силовое поле во входе аквариума (черновой прототип). Сервер ставит панели с тегом
-- AquariumDoorField; здесь при проходе любого персонажа поле вспыхивает: в точке касания
-- расходится круг, само поле на миг светлеет и плавно возвращается.
-- Всё только на клиенте: поле ни на что в игре не влияет, сеть не нагружается.
-- Чтобы заменить вид, достаточно переписать функции pulse и flash (и CONFIG).

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local DoorField = {}

local CONFIG = {
	Tag = "AquariumDoorField",
	IdleColor = Color3.fromRGB(90, 220, 255),
	FlashColor = Color3.fromRGB(235, 250, 255),
	FlashTime = 0.6, -- возврат к спокойному цвету
	PulseColor = Color3.fromRGB(150, 240, 255),
	PulseStart = 1.5, -- диаметр круга в момент касания
	PulseEnd = 7,
	PulseTime = 0.45,
	Depth = 1.6, -- насколько близко к плоскости поля считается касанием
	MaxDistance = 120, -- дальше поля не проверяем
	-- TODO: финальный вид — текстура сот (Texture на обе стороны панели, плавный сдвиг
	-- OffsetStudsV для мерцания), звук «вжух» при проходе.
}

local fields: { [BasePart]: { [Model]: boolean } } = {}

-- Расходящийся круг в точке касания.
local function pulse(field: BasePart, point: Vector3)
	local disc = Instance.new("Part")
	disc.Name = "DoorPulse"
	disc.Shape = Enum.PartType.Cylinder
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CanTouch = false
	disc.CastShadow = false
	disc.Material = Enum.Material.Neon
	disc.Color = CONFIG.PulseColor
	disc.Transparency = 0.2
	disc.Size = Vector3.new(0.1, CONFIG.PulseStart, CONFIG.PulseStart)
	-- Ось цилиндра — X; поворачиваем её по нормали поля.
	local normal = field.CFrame.LookVector
	disc.CFrame = CFrame.lookAt(point, point + normal) * CFrame.Angles(0, math.pi / 2, 0)
	disc.Parent = workspace
	local info = TweenInfo.new(CONFIG.PulseTime, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	TweenService:Create(disc, info, {
		Size = Vector3.new(0.1, CONFIG.PulseEnd, CONFIG.PulseEnd),
		Transparency = 1,
	}):Play()
	task.delay(CONFIG.PulseTime, function()
		disc:Destroy()
	end)
	-- TODO: финальный VFX — искры (ParticleEmitter) и искажение в точке входа.
end

-- Поле целиком на миг светлеет.
local function flash(field: BasePart)
	field.Color = CONFIG.FlashColor
	TweenService:Create(field, TweenInfo.new(CONFIG.FlashTime, Enum.EasingStyle.Sine), {
		Color = CONFIG.IdleColor,
	}):Play()
end

local function touch(field: BasePart, point: Vector3)
	-- Точка на плоскости поля, внутри проёма.
	local loc = field.CFrame:PointToObjectSpace(point)
	local half = field.Size / 2
	local x = math.clamp(loc.X, -half.X, half.X)
	local y = math.clamp(loc.Y, -half.Y, half.Y)
	pulse(field, field.CFrame:PointToWorldSpace(Vector3.new(x, y, 0)))
	flash(field)
end

local function step()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	for field, inside in fields do
		if (field.Position - eye).Magnitude > CONFIG.MaxDistance then
			continue
		end
		local half = field.Size / 2
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart")
			if not (character and root and root:IsA("BasePart")) then
				continue
			end
			local loc = field.CFrame:PointToObjectSpace(root.Position)
			local now = math.abs(loc.Z) < CONFIG.Depth
				and math.abs(loc.X) < half.X + 1
				and math.abs(loc.Y) < half.Y + 3
			if now and not inside[character] then
				touch(field, root.Position)
			end
			inside[character] = if now then true else nil
		end
	end
end

function DoorField.start()
	local function add(inst: Instance)
		if inst:IsA("BasePart") then
			inst.Color = CONFIG.IdleColor
			fields[inst] = {}
		end
	end
	for _, inst in CollectionService:GetTagged(CONFIG.Tag) do
		add(inst)
	end
	CollectionService:GetInstanceAddedSignal(CONFIG.Tag):Connect(add)
	CollectionService:GetInstanceRemovedSignal(CONFIG.Tag):Connect(function(inst)
		if inst:IsA("BasePart") then
			fields[inst] = nil
		end
	end)
	RunService.Heartbeat:Connect(step)
end

return DoorField
