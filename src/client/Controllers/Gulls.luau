--!strict
-- Чайки над пирсом: кружат, машут крыльями и подолгу планируют. Только на клиенте.
-- Модели gull_body и gull_wing (art/harbor/scenery.py); пока их нет — простые фигуры.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Skins = require(ReplicatedStorage.Shared.Skins)

local Gulls = {}

local COUNT = 7
local RANGE = 420 -- дальше камеры чаек не двигаем
local SCALE = 1.5
local SHOULDER = Vector3.new(0.2, 0.12, -0.15) * SCALE
local FLIP = CFrame.Angles(0, 0, math.pi) -- левое крыло — это правое, повёрнутое вокруг оси полёта

type Limb = { move: (CFrame) -> () }
type Gull = {
	body: Limb,
	right: Limb,
	left: Limb,
	center: Vector3,
	radius: number,
	speed: number,
	phase: number,
}

local function sketch(size: Vector3, color: Color3, offset: CFrame, parent: Instance): Limb
	local part = Instance.new("Part")
	part.Size = size * SCALE
	part.Color = color
	part.Material = Enum.Material.SmoothPlastic
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	local mesh = Instance.new("SpecialMesh")
	mesh.MeshType = Enum.MeshType.Sphere
	mesh.Parent = part
	part.Parent = parent
	return {
		move = function(frame: CFrame)
			part.CFrame = frame * offset
		end,
	}
end

local function limb(
	name: string,
	size: Vector3,
	color: Color3,
	offset: CFrame,
	parent: Instance
): Limb
	local model = Skins.place(name, CFrame.identity, parent, SCALE)
	if model then
		-- Нулевая точка модели стояла в начале координат: запоминаем сдвиг опорной точки от неё.
		local pivot = model:GetPivot()
		return {
			move = function(frame: CFrame)
				model:PivotTo(frame * pivot)
			end,
		}
	end
	return sketch(size, color, offset, parent)
end

function Gulls.start()
	local folder = Instance.new("Folder")
	folder.Name = "Gulls"
	folder.Parent = workspace

	local white, grey = Color3.fromRGB(248, 248, 246), Color3.fromRGB(176, 186, 198)
	local gulls: { Gull } = {}
	for i = 1, COUNT do
		local function wing(): Limb
			return limb(
				"gull_wing",
				Vector3.new(2.5, 0.12, 0.75),
				grey,
				CFrame.new(1.25 * SCALE, 0, 0),
				folder
			)
		end
		gulls[i] = {
			body = limb("gull_body", Vector3.new(0.6, 0.6, 2.4), white, CFrame.identity, folder),
			right = wing(),
			left = wing(),
			center = Vector3.new(-90 + 30 * i, 26 + (i * 7) % 19, 24 + (i * 23) % 50),
			radius = 22 + (i * 11) % 26,
			speed = (if i % 2 == 0 then 1 else -1) * (0.2 + (i % 3) * 0.04),
			phase = i * 2.1,
		}
	end

	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		local t = os.clock()
		for _, g in gulls do
			if (g.center - eye).Magnitude > RANGE then
				continue
			end
			local a = t * g.speed + g.phase
			local at = g.center
				+ Vector3.new(
					math.cos(a) * g.radius,
					math.sin(t * 0.31 + g.phase) * 4,
					math.sin(a) * g.radius * 0.7
				)
			local dir = math.sign(g.speed)
			local ahead = Vector3.new(-math.sin(a) * g.radius, 0, math.cos(a) * g.radius * 0.7)
				* dir
			-- Несколько взмахов, потом планирование; в повороте чайка наклоняется внутрь круга.
			local effort = math.clamp(math.sin(t * 0.55 + g.phase * 3) * 2.2, 0, 1)
			local flap = math.sin(t * 9 + g.phase) * 0.62 * effort + 0.16
			local bob = -math.sin(t * 9 + g.phase) * 0.18 * effort
			local body = CFrame.lookAt(at, at + ahead)
				* CFrame.new(0, bob, 0)
				* CFrame.Angles(0, 0, -0.32 * dir)
			g.body.move(body)
			g.right.move(body * CFrame.new(SHOULDER) * CFrame.Angles(0, 0, flap))
			g.left.move(
				body
					* CFrame.new(-SHOULDER.X, SHOULDER.Y, SHOULDER.Z)
					* CFrame.Angles(0, 0, -flap)
					* FLIP
			)
		end
	end)
end

return Gulls
