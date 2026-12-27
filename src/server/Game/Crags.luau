--!strict
-- Лепные скалы лагуны поверх рельефа: стены с пластами и трещинами, морская игла, валуны у воды.
-- Модели — art/harbor/lagoon.py (lagoon_*). Рельеф за ними красит такой же камень (SeaWall), поэтому
-- стыка не видно. Место каждой стены считается по формулам Game/Bay: в момент постройки
-- рельеф ещё не отвечает на лучи.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Skins = require(ReplicatedStorage.Shared.Skins)

local Bay = require(script.Parent.Bay)
local Kit = require(script.Parent.Kit)

local Crags = {}

local WATER = Config.Harbor.WaterLevel

-- Стены: { откуда смотрим (x, z), куда (x, z), модель, масштаб, утопить в стену (меньше 0 — выдвинуть), поднять }.
local WALLS: { { any } } = {
	-- Правый берег (x < 0): у пляжа, между пещерой и водопадом, за водопадом.
	{ Vector2.new(-60, 26), Vector2.new(-1, 0), "lagoon_cliff_b", 0.9, -4, 0 },
	{ Vector2.new(-60, 92), Vector2.new(-1, 0), "lagoon_cliff_a", 0.8, -4, 0 },
	{ Vector2.new(-30, 176), Vector2.new(-1, 0.1), "lagoon_cliff_a", 1, -4, 0 },
	-- Левый берег: до арки и за ней.
	{ Vector2.new(60, 24), Vector2.new(1, 0), "lagoon_cliff_b", 0.95, -4, 0 },
	{ Vector2.new(60, 84), Vector2.new(1, 0), "lagoon_cliff_a", 0.9, -4, 0 },
	{ Vector2.new(60, 108), Vector2.new(1, 0), "lagoon_cliff_b", 1, -4, 0 },
	-- Дальний берег: его видно с пирса прямо за заливом.
	{ Vector2.new(-10, 300), Vector2.new(-0.75, 0.66), "lagoon_cliff_a", 1.15, -4, 0 },
	{ Vector2.new(20, 330), Vector2.new(0.42, 0.9), "lagoon_cliff_a", 1.2, -4, 0 },
	{ Vector2.new(60, 340), Vector2.new(0.6, 0.8), "lagoon_cliff_b", 1.3, -4, 0 },
	{ Vector2.new(-20, 230), Vector2.new(-1, 0.05), "lagoon_cliff_b", 1.25, -4, 0 },
}

-- Стоят в воде сами: { x, z, модель, масштаб, поворот, насколько утоплены }.
local LOOSE: { { number | string } } = {
	{ Bay.NEEDLE.X, Bay.NEEDLE.Y, "lagoon_stack", 0.92, 40, 0 },
	{ -84, 142, "lagoon_stack", 0.34, 200, 2 },
	{ -92, 108, "lagoon_rocks", 0.7, 70, 1 },
	{ 112, 74, "lagoon_rocks", 0.8, 250, 1 },
	{ 96, 116, "lagoon_rocks", 0.62, 130, 1 },
	{ -124, 40, "lagoon_rocks", 0.85, 100, 1.2 },
	{ 46, 146, "lagoon_rocks", 0.6, 10, 1.6 },
}

local FAR = 200 -- z, дальше которого берег только видно

-- Гнездо чаек на полке правого берега, над пещерой (высота полки замерена в Studio).
local NEST, NEST_SCALE = CFrame.new(-137.2, 19.1, 49.4) * CFrame.Angles(0, 0.6, 0), 1.2
-- Куда садится птица: на край и внутрь, к яйцам.
local NEST_SPOTS = { Vector3.new(1.5, 1.22, 1.2), Vector3.new(-0.9, 0.8, -0.9) }

local function nest(folder: Instance)
	if not Skins.place("bird_nest", NEST, folder, NEST_SCALE) then
		return
	end
	for _, spot in NEST_SPOTS do
		local perch =
			Kit.body(folder, NEST * CFrame.new(spot * NEST_SCALE), Vector3.new(0.4, 0.1, 0.4))
		perch.Name = "NestPerch"
		perch.CanCollide = false
		perch:SetAttribute("Nest", true)
		CollectionService:AddTag(perch, "BirdPerch")
	end
	Kit.body(folder, NEST * CFrame.new(0, 0.7, 0), Vector3.new(5, 1.4, 5))
end

-- far — дальний берег: туда не дойти, поэтому ни столкновений, ни теней (их рисует и телефон).
local function place(folder: Instance, name: string, frame: CFrame, scale: number, far: boolean?)
	local model = Skins.place(name, frame, folder, scale)
	if not model then
		return
	end
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			-- Столкновения по форме скалы: в неё нельзя войти.
			inst.CanCollide = not far
			inst.CanQuery = not far
			inst.CastShadow = not far
		end
	end
end

-- Сколько студов от точки до подножия скалы по направлению.
local function reach(at: Vector3, dir: Vector3): number?
	for long = 0, 220, 1.5 do
		local hill = Bay.hill(at.X + dir.X * long, at.Z + dir.Z * long)
		if hill and hill.into > 0 then
			return long
		end
	end
	return nil
end

-- Стена напротив точки: пять замеров по ширине блока дают среднее место и сторону.
local function wall(from: Vector2, way: Vector2, half: number): CFrame?
	local dir = Vector3.new(way.X, 0, way.Y).Unit
	local side = Vector3.new(-dir.Z, 0, dir.X)
	local hits: { Vector3 } = {}
	for i = -2, 2 do
		local at = Vector3.new(from.X, 0, from.Y) + side * (i / 2 * half)
		local long = reach(at, dir)
		if long then
			table.insert(hits, at + dir * long)
		end
	end
	if #hits < 3 then
		return nil
	end
	local middle = Vector3.zero
	for _, at in hits do
		middle += at / #hits
	end
	local along = hits[#hits] - hits[1]
	along = if along.Magnitude > 4 then along.Unit else side
	-- Лицом к зрителю, а не в скалу.
	local out = Vector3.new(along.Z, 0, -along.X)
	if out:Dot(dir) > 0 then
		out = -out
	end
	middle += Vector3.new(0, WATER, 0)
	return CFrame.lookAt(middle, middle + out)
end

-- Возвращает занятые места (x, z, радиус): там не вешают лианы и не сажают кусты.
function Crags.build(folder: Instance): { Vector3 }
	local taken: { Vector3 } = {}
	for _, spot in WALLS do
		local scale: number = spot[4]
		local frame = wall(spot[1], spot[2], 17 * scale)
		if frame then
			local far = frame.Z > FAR
			place(folder, spot[3], frame * CFrame.new(0, spot[6], spot[5]), scale, far)
			for _, x in { -15, 0, 15 } do
				local at = frame * Vector3.new(x * scale, 0, 0)
				table.insert(taken, Vector3.new(at.X, at.Z, 9 * scale))
			end
		end
	end
	for _, spot in LOOSE do
		local x, z = spot[1] :: number, spot[2] :: number
		local scale = spot[4] :: number
		local frame = CFrame.new(x, WATER - (spot[6] :: number), z)
			* CFrame.Angles(0, math.rad(spot[5] :: number), 0)
		place(folder, spot[3] :: string, frame, scale)
	end
	-- Арка из двух половин: x модели — вдоль гребня от берега, середина в 33 студах от его начала.
	local dir = Vector3.new(Bay.ARCH.dir.X, 0, Bay.ARCH.dir.Y)
	local mid = Vector3.new(Bay.ARCH.from.X, WATER, Bay.ARCH.from.Y) + dir * 33
	local arch = CFrame.fromMatrix(mid, dir, Vector3.yAxis)
	for _, half in { "lagoon_arch_a", "lagoon_arch_b" } do
		place(folder, half, arch, 1)
	end
	-- Скала ближнего водопада: y = 0 модели — кромка.
	local fall = Bay.FALLS[1]
	local out = Vector3.new(fall.outX, 0, fall.outZ)
	local lip = Vector3.new(fall.x, fall.top, fall.z) + out * 2.5
	place(folder, "lagoon_falls", CFrame.lookAt(lip, lip + out), 1)
	table.insert(taken, Vector3.new(lip.X, lip.Z, 24))
	nest(folder)
	table.insert(taken, Vector3.new(NEST.X, NEST.Z, 6))
	return taken
end

return Crags
