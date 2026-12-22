--!strict
-- Живая вода в аквариумах: лучи света сверху (тег AquariumInside), покачивание водорослей
-- (тег SeaSway). Всё только на клиенте и только рядом с камерой.
-- Лучи — это Beam без картинки: мягкие края дают градиенты прозрачности.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local AquariumFx = {}

local RAYS = 5
local RAY_RANGE = 150
local SWAY_RANGE = 90
local STEP = 1 / 30 -- тридцати кадров достаточно для медленного движения
local LIGHT = Color3.fromRGB(190, 240, 255)

type Ray = { top: Attachment, bottom: Attachment, beam: Beam, x: number, z: number, phase: number }
type Kelp = { model: Model, base: CFrame, offset: CFrame, phase: number }
type Tank = { part: BasePart, rays: { Ray }, on: boolean }

local function makeRays(part: BasePart): Tank
	local rays: { Ray } = {}
	local half = part.Size / 2
	for i = 1, RAYS do
		local top = Instance.new("Attachment")
		local bottom = Instance.new("Attachment")
		local x = (i - (RAYS + 1) / 2) / RAYS * half.X * 1.7
		local z = (if i % 2 == 0 then 0.4 else -0.25) * half.Z
		top.Position = Vector3.new(x, half.Y, z)
		bottom.Position = Vector3.new(x * 0.8, -half.Y, z)
		local beam = Instance.new("Beam")
		beam.Attachment0 = top
		beam.Attachment1 = bottom
		beam.Width0 = 1.6 + (i % 3) * 0.7
		beam.Width1 = 4 + (i % 2) * 2
		beam.FaceCamera = true
		beam.Segments = 1
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Color = ColorSequence.new(LIGHT)
		beam.Transparency = NumberSequence.new(1)
		beam.Enabled = false
		top.Parent = part
		bottom.Parent = part
		beam.Parent = part
		rays[i] = { top = top, bottom = bottom, beam = beam, x = x, z = z, phase = i * 1.9 }
	end
	return { part = part, rays = rays, on = false }
end

function AquariumFx.start()
	local tanks: { [Instance]: Tank } = {}
	local kelp: { [Instance]: Kelp } = {}

	local function addTank(inst: Instance)
		if inst:IsA("BasePart") and not tanks[inst] then
			tanks[inst] = makeRays(inst)
		end
	end
	local function addKelp(inst: Instance)
		if inst:IsA("Model") then
			-- Качаем вокруг основания куста, а не вокруг середины.
			local box, size = inst:GetBoundingBox()
			local base = box * CFrame.new(0, -size.Y / 2, 0)
			kelp[inst] = {
				model = inst,
				base = base,
				offset = base:ToObjectSpace(inst:GetPivot()),
				phase = base.X * 0.7 + base.Z * 0.4,
			}
		end
	end
	for _, inst in CollectionService:GetTagged("AquariumInside") do
		addTank(inst)
	end
	for _, inst in CollectionService:GetTagged("SeaSway") do
		addKelp(inst)
	end
	CollectionService:GetInstanceAddedSignal("AquariumInside"):Connect(addTank)
	CollectionService:GetInstanceAddedSignal("SeaSway"):Connect(addKelp)
	CollectionService:GetInstanceRemovedSignal("AquariumInside"):Connect(function(inst)
		tanks[inst] = nil
	end)
	CollectionService:GetInstanceRemovedSignal("SeaSway"):Connect(function(inst)
		kelp[inst] = nil
	end)

	local elapsed = 0
	RunService.Heartbeat:Connect(function(dt)
		elapsed += dt
		local camera = workspace.CurrentCamera
		if elapsed < STEP or not camera then
			return
		end
		elapsed = 0
		local eye = camera.CFrame.Position
		local t = os.clock()
		for _, tank in tanks do
			local near = (tank.part.Position - eye).Magnitude < RAY_RANGE
			if near ~= tank.on then
				tank.on = near
				for _, ray in tank.rays do
					ray.beam.Enabled = near
				end
			end
			if near then
				local half = tank.part.Size / 2
				for _, ray in tank.rays do
					local drift = math.sin(t * 0.23 + ray.phase) * half.X * 0.16
					ray.top.Position = Vector3.new(ray.x + drift * 0.4, half.Y, ray.z)
					ray.bottom.Position = Vector3.new(ray.x * 0.8 + drift, -half.Y, ray.z)
					-- Каждый луч медленно разгорается и гаснет, к дну сходит на нет.
					local glow = 0.86 + 0.07 * math.sin(t * 0.6 + ray.phase * 2)
					ray.beam.Transparency = NumberSequence.new({
						NumberSequenceKeypoint.new(0, glow),
						NumberSequenceKeypoint.new(0.6, glow + (1 - glow) * 0.4),
						NumberSequenceKeypoint.new(1, 1),
					})
				end
			end
		end
		for _, k in kelp do
			if (k.base.Position - eye).Magnitude < SWAY_RANGE then
				local lean = CFrame.Angles(
					math.sin(t * 0.9 + k.phase) * 0.07,
					0,
					math.cos(t * 0.7 + k.phase) * 0.06
				)
				k.model:PivotTo(k.base * lean * k.offset)
			end
		end
	end)
end

return AquariumFx
