--!strict
-- Что в бухте мешает птицам: здания, арка, аквариумы, фонари и кроны — коробками, скалы и рельеф —
-- лучом, вертолёт, корабли и дирижабль — движущимися шарами, а в бою ещё и Кракен.
-- Модели мира лучам не видны (Skins выключает CanQuery), поэтому коробки собираются из деталей,
-- которые отвечают за столкновения, и из габаритов деревьев.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")

local BirdSky = {}

type Box = { back: CFrame, half: Vector3, at: Vector3, r: number }
type Mover = {
	at: Vector3,
	v: Vector3,
	r: number,
	seen: number,
	where: () -> Vector3?,
}

local boxes: { Box } = {}
local movers: { Mover } = {}

local HARBOR = { "Waterfront", "Aquariums", "Pier", "Scenery", "SeaProps" }
local DEN, DEN_RADIUS = Vector3.new(0, 22, -50), 52 -- Кракен над люком

local rocks = RaycastParams.new()
rocks.FilterType = Enum.RaycastFilterType.Include
rocks.IgnoreWater = true

local function addBox(at: CFrame, size: Vector3)
	table.insert(boxes, {
		back = at:Inverse(),
		half = size / 2,
		at = at.Position,
		r = size.Magnitude / 2,
	})
end

local function collect()
	table.clear(boxes)
	local harbor = workspace:FindFirstChild("Harbor")
	if not harbor then
		return
	end
	for _, name in HARBOR do
		local folder = harbor:FindFirstChild(name)
		for _, inst in if folder then folder:GetDescendants() else {} do
			if inst:IsA("BasePart") then
				local s = inst.Size
				local top = inst.Position.Y + s.Y / 2
				local big = math.max(s.X, s.Y, s.Z) > 2.5 and top > 4 and inst.CanCollide
				if big or inst.Name == "Flag" or inst.Name == "Bulb" then
					addBox(inst.CFrame, s)
					if inst.Name == "Beam" then
						-- Под аркой гирлянда, фонари и люди: проём для птиц закрыт.
						addBox(
							inst.CFrame * CFrame.new(0, -inst.Position.Y / 2, 0),
							Vector3.new(s.X, inst.Position.Y, 1)
						)
					end
				end
			end
		end
	end
	-- Кроны и плавучий скарб — по габаритам модели; крона к краям редеет.
	for _, name in { "Scenery", "Nature", "SeaProps" } do
		local folder = harbor:FindFirstChild(name)
		for _, inst in if folder then folder:GetDescendants() else {} do
			if not inst:IsA("Model") or inst.Name:sub(1, 5) ~= "Skin_" then
				continue
			end
			local at, size = inst:GetBoundingBox()
			local green = inst.Name:find("palm") or inst.Name:find("tree") or inst.Name:find("pine")
			if green then
				addBox(at * CFrame.new(0, size.Y * 0.25, 0), size * Vector3.new(0.8, 0.5, 0.8))
			elseif name == "SeaProps" and size.Magnitude < 40 and at.Y < 20 then
				addBox(at, size)
			end
		end
	end
end

local function addMover(r: number, where: () -> Vector3?)
	table.insert(movers, { at = Vector3.zero, v = Vector3.zero, r = r, seen = 0, where = where })
end

function BirdSky.start()
	local crags: { Instance } = { workspace.Terrain }
	rocks.FilterDescendantsInstances = crags
	local function addCrag(inst: Instance)
		table.insert(crags, inst)
		rocks.FilterDescendantsInstances = crags
	end
	for _, inst in CollectionService:GetTagged("Crag") do
		addCrag(inst)
	end
	CollectionService:GetInstanceAddedSignal("Crag"):Connect(addCrag)

	local function addRoute(inst: Instance)
		if inst:IsA("Model") then
			local size = inst:GetExtentsSize()
			addMover(math.max(size.X, size.Z) / 2, function()
				return if inst:IsDescendantOf(workspace) then inst:GetPivot().Position else nil
			end)
		end
	end
	for _, inst in CollectionService:GetTagged("SeaRoute") do
		addRoute(inst)
	end
	CollectionService:GetInstanceAddedSignal("SeaRoute"):Connect(addRoute)
	-- Самолёт с баннером и дирижабль длинные: по шару на каждый кусок.
	local function addFlight(inst: Instance)
		if not inst:IsA("Model") then
			return
		end
		local function num(name: string, default: number): number
			local value = inst:GetAttribute(name)
			return if typeof(value) == "number" then value else default
		end
		local r = num("Girth", 12)
		for z = num("Fore", 0), num("Aft", 0), r * 1.5 do
			addMover(r, function()
				return if inst:IsDescendantOf(workspace)
					then inst:GetPivot():PointToWorldSpace(Vector3.new(0, 0, z))
					else nil
			end)
		end
	end
	for _, inst in CollectionService:GetTagged("SkyFlight") do
		addFlight(inst)
	end
	CollectionService:GetInstanceAddedSignal("SkyFlight"):Connect(addFlight)
	-- Вертолёт с винтом (Controllers/Helicopter).
	local hull: BasePart? = nil
	addMover(16, function()
		if not hull or not hull:IsDescendantOf(workspace) then
			local folder = workspace:FindFirstChild("Helicopter")
			local model = folder and folder:FindFirstChild("Skin_heli_body")
			hull = if model then model:FindFirstChildWhichIsA("BasePart", true) else nil
		end
		return if hull then hull.Position else nil
	end)
	addMover(DEN_RADIUS, function()
		return if BirdSky.storm() then DEN else nil
	end)

	collect()
	-- Мир мог ещё догружаться.
	task.delay(6, collect)
	task.delay(25, collect)
end

function BirdSky.storm(): boolean
	local storm = Lighting:GetAttribute("Storm")
	return typeof(storm) == "number" and storm > 0.25
end

-- Место занято Кракеном.
function BirdSky.haunted(at: Vector3): boolean
	return BirdSky.storm() and (at - DEN).Magnitude < DEN_RADIUS + 6
end

function BirdSky.step(now: number)
	for _, one in movers do
		local at = one.where()
		if not at then
			one.seen = 0
			continue
		end
		local gap = now - one.seen
		if one.seen == 0 or gap > 1 or (at - one.at).Magnitude > 40 then
			one.v = Vector3.zero
		elseif gap > 0 then
			one.v = one.v:Lerp((at - one.at) / gap, 0.4)
		end
		one.at, one.seen = at, now
	end
end

-- Насколько близко к коробкам точка: true — ближе r.
function BirdSky.inside(at: Vector3, r: number): boolean
	for _, box in boxes do
		if (box.at - at).Magnitude < box.r + r then
			local p, h = box.back * at, box.half
			local dx = math.max(0, math.abs(p.X) - h.X)
			local dy = math.max(0, math.abs(p.Y) - h.Y)
			local dz = math.max(0, math.abs(p.Z) - h.Z)
			if dx * dx + dy * dy + dz * dz < r * r then
				return true
			end
		end
	end
	return false
end

-- Свободен ли прямой путь для птицы радиусом r.
function BirdSky.free(from: Vector3, to: Vector3, r: number): boolean
	local way = to - from
	local long = way.Magnitude
	if long < 0.1 then
		return true
	end
	if workspace:Spherecast(from, r, way, rocks) then
		return false
	end
	local dir = way / long
	for _, box in boxes do
		local along = math.clamp((box.at - from):Dot(dir), 0, long)
		local reach = box.r + r
		if (from + dir * along - box.at).Magnitude < reach then
			local first = math.max(0, along - reach)
			local last = math.min(long, along + reach)
			local h = box.half
			local steps = math.max(1, math.ceil((last - first) / 1.5))
			for i = 0, steps do
				local p = box.back * (from + dir * (first + (last - first) * i / steps))
				if
					math.abs(p.X) < h.X + r
					and math.abs(p.Y) < h.Y + r
					and math.abs(p.Z) < h.Z + r
				then
					return false
				end
			end
		end
	end
	return true
end

-- Куда уворачиваться от движущихся: сумма толчков (длина 0…1 на каждого) при скорости v.
function BirdSky.shove(at: Vector3, v: Vector3, seconds: number, margin: number): Vector3
	local push = Vector3.zero
	for _, one in movers do
		if one.seen == 0 then
			continue
		end
		local gap, slip = at - one.at, v - one.v
		local need = one.r + margin
		if gap.Magnitude > need + slip.Magnitude * seconds then
			continue
		end
		local speed = slip:Dot(slip)
		local t = if speed > 0.01 then math.clamp(-gap:Dot(slip) / speed, 0, seconds) else 0
		local miss = gap + slip * t
		if miss.Magnitude < need then
			local way = if miss.Magnitude > 0.1 then miss.Unit else Vector3.yAxis
			push += way * (1 - miss.Magnitude / need) + gap.Unit * 0.3
		end
	end
	return push
end

return BirdSky
