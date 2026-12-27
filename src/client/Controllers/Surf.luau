--!strict
-- Прибой на пляже. Берег собран из лоскутов внахлёст, у каждого своя волна: накатила, постояла и
-- ушла, а песок за ней остался мокрым и медленно сохнет. Сила, скорость, рисунок пены и паузы
-- каждый раз другие, поэтому кромка всё время разная.
-- Щиты стоят на месте, по ним едет картинка (Texture.OffsetStudsV): так дёшево и для телефона.
-- Картинки — art/harbor/shore.py: сверху край волны, снизу пусто.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Beach = require(ReplicatedStorage.Shared.Beach)
local Config = require(ReplicatedStorage.Shared.Config)
local Ui = require(script.Parent.Parent.Ui)

local Surf = {}

local H = Config.Harbor
local FOAM = {
	"rbxassetid://110423420062330",
	"rbxassetid://112454009653838",
	"rbxassetid://120045266765360",
}
local WET = "rbxassetid://138499288663595"

local HALF = 128 -- пляж от скалы до скалы, в каждую сторону от пирса
local STRIDE = 19 -- между серединами лоскутов
local SAND, SEA = 10.4, 11 -- насколько щиты заходят на песок и на воду
local TILE = 22 -- картинка вдоль наката; длиннее обоих щитов вместе, поэтому повтора не видно
local LEAD = 0.17 / 2 * TILE -- пустое место в картинке перед краем волны
local RANGE = 170 -- дальше камеры волны стоят
local INLAND = 95 -- у аквариумов прибоя не разглядеть: там он ждёт
local STEP = 1 / 30

type Sheet = { sand: Texture, sea: Texture? }
type Patch = {
	x: number,
	lap: Sheet, -- мелкая рябь у кромки, видна всегда
	wave: Sheet,
	wet: Sheet,
	clock: number, -- время внутри нынешней волны
	rush: number,
	stay: number,
	back: number,
	rest: number,
	reach: number, -- докуда добегает, студов от кромки воды
	wetAt: number,
	damp: number, -- 1 — песок только что накрыло
	phase: number,
}

local rng = Random.new()

local function board(folder: Folder, x: number, wide: number, long: number, at: CFrame): Part
	return Ui.new("Part", {
		Name = "Surf",
		Size = Vector3.new(wide, 0.05, long),
		-- Разворот: верх картинки смотрит на сушу.
		CFrame = CFrame.new(x, 0, 0) * at * CFrame.Angles(0, math.pi, 0),
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = folder,
	})
end

local function paint(part: Part, image: string, wide: number, order: number): Texture
	return Ui.new("Texture", {
		Face = Enum.NormalId.Top,
		Texture = image,
		StudsPerTileU = wide,
		StudsPerTileV = TILE,
		Transparency = 1,
		ZIndex = order,
		Parent = part,
	})
end

-- Край волны встаёт в front студов от кромки воды (больше — выше по песку).
local function put(sheet: Sheet, front: number, shown: number)
	sheet.sand.OffsetStudsV = (LEAD - (SAND - front)) % TILE
	sheet.sand.Transparency = 1 - shown
	local sea = sheet.sea
	if sea then
		sea.OffsetStudsV = (LEAD + front) % TILE
		sea.Transparency = 1 - shown
	end
end

local function roll(patch: Patch)
	patch.clock = 0
	patch.rush = rng:NextNumber(1.5, 2.2)
	patch.stay = rng:NextNumber(0.1, 0.4)
	patch.back = rng:NextNumber(2.6, 3.8)
	patch.rest = rng:NextNumber(0.2, 2.4)
	-- Чаще слабые, изредка волна забегает далеко.
	patch.reach = 2.4 + 5.2 * rng:NextNumber() ^ 1.7
	local image = FOAM[rng:NextInteger(1, #FOAM)]
	patch.wave.sand.Texture = image
	if patch.wave.sea then
		patch.wave.sea.Texture = image
	end
end

local function build(folder: Folder): { Patch }
	local patches: { Patch } = {}
	local tilt = math.atan(Beach.SLOPE)
	local count = math.floor(HALF * 2 / STRIDE)
	for i = 0, count do
		local x = -HALF + i * HALF * 2 / count + rng:NextNumber(-3, 3)
		local wide = rng:NextNumber(34, 46)
		-- Соседние щиты на чуть разной высоте, чтобы не мерцали.
		local lift = 0.07 + 0.012 * (i % 3)
		local shore = CFrame.new(0, H.WaterLevel + lift, H.ShoreZ)
		local slope = board(
			folder,
			x,
			wide,
			SAND,
			shore * CFrame.Angles(tilt, 0, 0) * CFrame.new(0, 0, -SAND / 2)
		)
		local flat = board(folder, x, wide, SEA, shore * CFrame.new(0, 0, SEA / 2))
		local lap = FOAM[i % #FOAM + 1]
		local patch: Patch = {
			x = x,
			wet = { sand = paint(slope, WET, wide, 1) },
			lap = { sand = paint(slope, lap, wide, 2), sea = paint(flat, lap, wide, 2) },
			wave = { sand = paint(slope, FOAM[1], wide, 3), sea = paint(flat, FOAM[1], wide, 3) },
			clock = 0,
			rush = 0,
			stay = 0,
			back = 0,
			rest = 0,
			reach = 0,
			wetAt = 2,
			damp = 0.5,
			phase = rng:NextNumber(0, 6.28),
		}
		roll(patch)
		patch.clock = -rng:NextNumber(0, 5)
		table.insert(patches, patch)
	end
	return patches
end

local function step(patch: Patch, t: number, dt: number)
	patch.clock += dt
	local clock = patch.clock
	local front, shown = 0, 0
	if clock > patch.rush + patch.stay + patch.back + patch.rest then
		roll(patch)
	elseif clock > patch.rush + patch.stay then
		-- Уходит сначала нехотя, потом быстрее; пена тает на песке.
		local k = math.min((clock - patch.rush - patch.stay) / patch.back, 1)
		front = patch.reach * (1 - k ^ 1.5)
		shown = 1 - math.clamp((k - 0.3) / 0.7, 0, 1)
	elseif clock > 0 then
		local k = math.min(clock / patch.rush, 1)
		front = patch.reach * (1 - (1 - k) ^ 2.2)
		shown = math.min(k * 4, 1)
	end
	put(patch.wave, front, shown)

	local lap = 2 + 0.55 * math.sin(t * 0.9 + patch.phase) + 0.35 * math.sin(t * 0.37 + patch.x)
	put(patch.lap, lap, 0.92)

	-- Мокрый песок держит след самой дальней волны и сохнет от края.
	patch.wetAt = math.max(patch.wetAt - 0.16 * dt, 2.9)
	patch.damp = math.max(patch.damp - 0.07 * dt, 0.45)
	if shown > 0 and front > patch.wetAt - 0.6 then
		patch.wetAt = math.max(patch.wetAt, front + 0.15)
		patch.damp = math.min(patch.damp + 1.4 * dt, 1)
	end
	put(patch.wet, patch.wetAt, patch.damp)
end

function Surf.start()
	local folder = Instance.new("Folder")
	folder.Name = "Surf"
	local patches = build(folder)
	folder.Parent = workspace

	local since = 0
	RunService.Heartbeat:Connect(function(dt: number)
		since += dt
		local camera = workspace.CurrentCamera
		if since < STEP or not camera then
			return
		end
		local eye = camera.CFrame.Position
		if math.abs(eye.Z - H.ShoreZ) < INLAND and eye.Y < 200 then -- выше — сцена погружения
			local t = os.clock()
			for _, patch in patches do
				if math.abs(patch.x - eye.X) < RANGE then
					step(patch, t, math.min(since, 0.2))
				end
			end
		end
		since = 0
	end)
end

return Surf
