--!strict
-- Плавание рыб в аквариумах: сервер ставит рыб неподвижно (тег AquariumFish),
-- клиент плавно водит их по кругу вокруг места появления. Движение только у себя
-- на экране, поэтому сеть не нагружается; дальние аквариумы не анимируются.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local AquariumSwim = {}

local TAG = "AquariumFish"
local MAX_DISTANCE = 140 -- дальше камеры рыбы стоят на месте (раздел 3.5, производительность)

type Swimmer = {
	root: BasePart,
	model: Model?,
	home: Vector3,
	radius: number,
	speed: number,
	phase: number,
}

function AquariumSwim.start()
	local swimmers: { [BasePart]: Swimmer } = {}

	local function add(inst: Instance)
		if not inst:IsA("BasePart") then
			return
		end
		local model = if inst.Parent and inst.Parent:IsA("Model") then inst.Parent :: Model else nil
		local radius = inst:GetAttribute("SwimRadius")
		swimmers[inst] = {
			root = inst,
			model = model,
			home = inst.Position,
			radius = if typeof(radius) == "number" then radius else 3,
			speed = 0.25 + math.random() * 0.35,
			phase = math.random() * math.pi * 2,
		}
	end
	for _, inst in CollectionService:GetTagged(TAG) do
		add(inst)
	end
	CollectionService:GetInstanceAddedSignal(TAG):Connect(add)
	CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(inst)
		if inst:IsA("BasePart") then
			swimmers[inst] = nil
		end
	end)

	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		local t = os.clock()
		for root, s in swimmers do
			if not root.Parent then
				swimmers[root] = nil
			elseif (camera.CFrame.Position - s.home).Magnitude <= MAX_DISTANCE then
				local a = t * s.speed + s.phase
				local pos = s.home
					+ Vector3.new(
						math.cos(a) * s.radius,
						math.sin(a * 1.7) * 0.6,
						math.sin(a) * s.radius
					)
				local ahead = s.home
					+ Vector3.new(math.cos(a + 0.1) * s.radius, 0, math.sin(a + 0.1) * s.radius)
				local cf = CFrame.lookAt(pos, Vector3.new(ahead.X, pos.Y, ahead.Z))
				if s.model then
					s.model:PivotTo(cf)
				else
					root.CFrame = cf
				end
			end
		end
	end)
end

return AquariumSwim
