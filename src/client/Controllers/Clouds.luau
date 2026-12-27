--!strict
-- Пухлые облака: модели nature_cloud_a…c (art/harbor/nature.py) медленно плывут над заливом
-- и за скалами. Только на клиенте, теней не дают. Перед солнцем облако тает, чтобы не закрыть
-- его блики; в грозу Кракена все темнеют и густеют. Нет моделей — остаются обычные облака неба (Game/World, setupLighting).

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Skins = require(ReplicatedStorage.Shared.Skins)

local Clouds = {}

local STEP = 0.1 -- секунд между сдвигами: облако далеко, рывков не видно
local EDGE = 620 -- за этим краем облако появляется с другой стороны
local FADE = 130 -- на таком пути у края тает и проявляется
local WIND = 2.2 -- студов в секунду
local SUN = math.rad(9) -- просвет вокруг солнца
local GLOOM = Color3.fromRGB(92, 102, 128) -- цвет туч

-- { модель, x, высота, z, масштаб, поворот }. Ширина модели около 15 (у третьей 10).
local SKY: { { any } } = {
	-- над заливом и за его дальними скалами
	{ "a", -430, 176, 300, 7, 0.2 },
	{ "b", -230, 196, 470, 9, -0.3 },
	{ "c", -90, 158, 390, 7, 0.4 },
	{ "a", 60, 206, 540, 9.5, 3.3 },
	{ "b", 220, 172, 420, 7.5, 2.9 },
	{ "c", 370, 190, 330, 9, 0.1 },
	{ "a", 540, 214, 500, 9, -0.2 },
	-- за скалами по бокам
	{ "c", -330, 150, 60, 7, 1.2 },
	{ "b", 340, 162, 90, 7, 1.8 },
	-- перед горами
	{ "b", -400, 168, -285, 7.5, 0.1 },
	{ "c", -160, 190, -300, 8, -0.2 },
	{ "a", 110, 172, -290, 6.5, 0.3 },
	{ "b", 390, 194, -300, 8, 3.1 },
}

type Cloud = {
	part: BasePart,
	offset: CFrame, -- от места облака до детали
	x: number,
	y: number,
	z: number,
	wide: number,
	speed: number,
	skin: SurfaceAppearance?,
	shown: number,
}

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

function Clouds.start()
	local folder = Instance.new("Folder")
	folder.Name = "SkyClouds"
	local clouds: { Cloud } = {}
	for i, item in SKY do
		local model = Skins.place("nature_cloud_" .. item[1], CFrame.identity, folder, item[5])
		if not model then
			continue
		end
		for _, inst in model:GetDescendants() do
			if inst:IsA("BasePart") then
				inst.CastShadow = false
				table.insert(clouds, {
					part = inst,
					offset = CFrame.Angles(0, item[6], 0) * inst.CFrame,
					x = item[2],
					y = item[3],
					z = item[4],
					wide = inst.Size.Magnitude / 2,
					skin = inst:FindFirstChildOfClass("SurfaceAppearance"),
					speed = WIND * (0.75 + (i * 5 % 7) / 12),
					shown = -1,
				})
			end
		end
	end
	if #clouds == 0 then
		folder:Destroy()
		return
	end
	folder.Parent = workspace

	local parts: { BasePart }, frames: { CFrame } = {}, {}
	for i, cloud in clouds do
		parts[i] = cloud.part
		frames[i] = CFrame.identity
	end
	local since = STEP
	local high = workspace.Terrain:FindFirstChildOfClass("Clouds")
	local cover, dense = if high then high.Cover else 0, if high then high.Density else 0
	local gloom = -1
	RunService.Heartbeat:Connect(function(dt: number)
		since += dt
		if since < STEP then
			return
		end
		local eye, sun = workspace.CurrentCamera.CFrame.Position, Lighting:GetSunDirection()
		local storm = Lighting:GetAttribute("Storm")
		local wild = if typeof(storm) == "number" then storm else 0
		if math.abs(wild - gloom) > 0.02 or (wild == 0 and gloom ~= 0) then
			gloom = wild
			if high then
				high.Cover = cover + (0.86 - cover) * wild
				high.Density = dense + (0.8 - dense) * wild
			end
			for _, cloud in clouds do
				local color = Color3.new(1, 1, 1):Lerp(GLOOM, wild)
				if cloud.skin then
					cloud.skin.Color = color
				else
					cloud.part.Color = color
				end
			end
		end
		for i, cloud in clouds do
			cloud.x += cloud.speed * since
			if cloud.x > EDGE then
				cloud.x -= EDGE * 2
			end
			local at = Vector3.new(cloud.x, cloud.y, cloud.z)
			frames[i] = CFrame.new(at) * cloud.offset
			local way = at - eye
			local far = math.max(way.Magnitude, 1)
			local apart = math.acos(math.clamp(way:Dot(sun) / far, -1, 1))
			local reach = SUN + math.atan(cloud.wide / far)
			local shown = smooth((EDGE - math.abs(cloud.x)) / FADE)
				-- Солнца за тучами нет, расступаться не перед чем.
				* math.max(wild, smooth((apart - reach) / SUN + 0.4))
			if math.abs(shown - cloud.shown) > 0.01 then
				cloud.shown = shown
				cloud.part.Transparency = 1 - shown
			end
		end
		since = 0
		workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
	end)
end

return Clouds
