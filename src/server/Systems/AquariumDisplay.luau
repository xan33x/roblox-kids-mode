--!strict
-- Аквариум игрока: доход на табличке над входом и рыбы за стеклом (раздел 3.5).
-- В баке видны все рыбы аквариума. Редкие намного крупнее (Fishing.girth); набралось много гигантов —
-- все вместе становятся чуть меньше, чтобы не плавать друг в друге.
-- Кто не плавает, сидит на песке или ходит по дну (Shared/FishHabits). Рыбу строит Shared/FishModel.
-- Сервер выбирает места и дорожки и кладёт их в атрибуты, двигает клиент (Controllers/AquariumSwim):
-- рыбы помечены тегом. Все координаты — от середины бака на земле, вход в сторону −Z.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local FishHabits = require(ReplicatedStorage.Shared.FishHabits)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Format = require(ReplicatedStorage.Shared.Format)
local Types = require(ReplicatedStorage.Shared.Types)
local Aquariums = require(script.Parent.Parent.Game.Aquariums)
local Harbor = require(script.Parent.Harbor)
local PlayerData = require(script.Parent.PlayerData)

local AquariumDisplay = {}

local TAG = "AquariumFish"
local MOST = 13 -- величина самой крупной рыбы, пока ей не тесно
local ROOM = 62 -- на столько общей величины рыб бак рассчитан: больше — все сжимаются
local LEAST = 0.6 -- но не сильнее

-- Видимый размер рыбы: растёт с редкостью и размером.
local function displaySize(fish: Types.CaughtFish): number
	return Fishing.girth(fish.id, fish.size, MOST)
end

-- Во сколько раз сжать всех, чтобы им хватило места.
local function crowd(fishList: { Types.CaughtFish }): number
	local total = 0
	for _, fish in fishList do
		total += displaySize(fish)
	end
	return math.clamp(math.sqrt(ROOM / math.max(total, 1)), LEAST, 1)
end

local function swimmers(fishList: { Types.CaughtFish }): { Types.CaughtFish }
	local sorted: { Types.CaughtFish } = table.clone(fishList)
	table.sort(sorted, function(a: Types.CaughtFish, b: Types.CaughtFish)
		return a.income > b.income
	end)
	return sorted
end

local S = Config.Harbor.Aquarium.Size
local HX, HZ = S.X / 2, S.Z / 2
local FLOOR, SURFACE = FishHabits.FLOOR, FishHabits.SURFACE
local DEPTH = SURFACE - FLOOR
local TOP_OF_DECOR = 8.5 -- ниже этого рыбы плавают перед украшениями, а не сквозь них

-- Поза: модель нарисована стоя, а на дне звезда лежит, пингвин в воде вытянут вперёд.
local POSES: { [string]: CFrame } = {
	flat = CFrame.Angles(math.rad(80), 0, 0),
	prone = CFrame.Angles(math.rad(-68), 0, 0),
}

type Resident = {
	model: Model,
	habit: FishHabits.Habit,
	lo: Vector3, -- углы тела относительно точки поворота, уже в позе
	hi: Vector3,
	radius: number, -- круг, который житель занимает на дне
}

local function between(a: number, b: number): number
	return a + (b - a) * math.random()
end

-- Размеры тела вокруг точки поворота. Модель при этом стоит в pose у начала координат.
local function bounds(model: Model): (Vector3, Vector3)
	local lo: Vector3, hi: Vector3 = Vector3.one * math.huge, Vector3.one * -math.huge
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			local cf, half = inst.CFrame, inst.Size / 2
			local reach = Vector3.new(
				math.abs(cf.RightVector.X) * half.X
					+ math.abs(cf.UpVector.X) * half.Y
					+ math.abs(cf.LookVector.X) * half.Z,
				math.abs(cf.RightVector.Y) * half.X
					+ math.abs(cf.UpVector.Y) * half.Y
					+ math.abs(cf.LookVector.Y) * half.Z,
				math.abs(cf.RightVector.Z) * half.X
					+ math.abs(cf.UpVector.Z) * half.Y
					+ math.abs(cf.LookVector.Z) * half.Z
			)
			lo = lo:Min(cf.Position - reach) :: Vector3
			hi = hi:Max(cf.Position + reach) :: Vector3
		end
	end
	if lo.X > hi.X then
		return -Vector3.one, Vector3.one -- пустая модель
	end
	return lo, hi
end

local function prepare(fish: Types.CaughtFish, squeeze: number): Resident
	local habit = FishHabits.of(fish.id)
	local model = FishModel.create(fish.id, displaySize(fish) * squeeze, fish.mutation)
	local pose = POSES[habit.style] or CFrame.identity
	model:PivotTo(pose)
	local lo, hi = bounds(model)
	-- Титан не должен торчать из воды, а житель дна — занимать полбака.
	local body = hi - lo
	local swims = habit.move == "swim"
	local k = math.min(
		1,
		(if swims then DEPTH * 0.72 else 11) / math.max(body.Y, 0.1),
		(if swims then 21 else 12.5) / math.max(body.X, body.Z, 0.1)
	)
	if k < 1 then
		model:ScaleTo(model:GetScale() * k)
		model:PivotTo(pose)
		lo, hi = bounds(model)
	end
	model:SetAttribute("Pose", pose)
	model:SetAttribute("Lo", lo)
	model:SetAttribute("Hi", hi)
	model:SetAttribute("Move", habit.move)
	model:SetAttribute("Style", habit.style)
	return {
		model = model,
		habit = habit,
		lo = lo,
		hi = hi,
		radius = math.max(hi.X - lo.X, hi.Z - lo.Z) * 0.45,
	}
end

-- Свободно ли место: не у входа, не в камнях, не на соседе. taken — X, Z и радиус в Y.
local function free(taken: { Vector3 }, x: number, z: number, r: number): boolean
	if math.abs(x) > HX - 1.5 - r or math.abs(z) > HZ - 1.5 - r then
		return false
	end
	if math.abs(x) < 4.5 + r and z < -HZ + 9 + r then
		return false -- дорожка от двери
	end
	for _, other in taken do
		if (other.X - x) ^ 2 + (other.Z - z) ^ 2 < (other.Y + r) ^ 2 then
			return false
		end
	end
	return true
end

-- Насколько просторно в точке: расстояние до ближайшего соседа минус обе ширины. Меньше нуля — тесно.
local function gap(taken: { Vector3 }, x: number, z: number, r: number): number
	local least = math.huge
	for _, other in taken do
		least = math.min(least, math.sqrt((other.X - x) ^ 2 + (other.Z - z) ^ 2) - other.Y - r)
	end
	return least
end

-- Случайное свободное место. Тесно — соглашаемся стоять ближе друг к другу, а если и так не влезть
-- (много монстров), берём самое просторное из случайных.
local function findSpot(taken: { Vector3 }, r: number): (number, number)
	for squeeze = 0, 3 do
		local need = r * (1 - squeeze * 0.22)
		for _ = 1, 50 do
			local x, z = between(-HX, HX), between(-HZ, HZ * 0.7)
			if free(taken, x, z, need) then
				return x, z
			end
		end
	end
	local wide, deep = math.max(2, HX - 1.5 - r), math.max(2, HZ - 1.5 - r)
	local bestX, bestZ, best = 0, 0, -math.huge
	for _ = 1, 160 do
		local x, z = between(-wide, wide), between(-deep, deep * 0.8)
		local now = gap(taken, x, z, r)
		if now > best then
			bestX, bestZ, best = x, z, now
		end
	end
	return bestX, bestZ
end

-- Прямая дорожка от точки к точке нигде не задевает занятых мест.
local function clearWay(taken: { Vector3 }, a: Vector3, b: Vector3, r: number): boolean
	local steps = math.max(1, math.ceil((b - a).Magnitude / 1.5))
	for i = 1, steps do
		local p = a:Lerp(b, i / steps)
		if not free(taken, p.X, p.Z, r) then
			return false
		end
	end
	return true
end

local function settleSitter(one: Resident, taken: { Vector3 }, ground: (number, number) -> number)
	local x, z = findSpot(taken, one.radius)
	table.insert(taken, Vector3.new(x, one.radius, z))
	local at = Vector3.new(x, ground(x, z), z)
	-- Лицом примерно ко входу: оттуда на них и смотрят.
	local yaw = between(-0.9, 0.9)
	one.model:SetAttribute("At", at)
	one.model:SetAttribute("Yaw", yaw)
	return CFrame.new(at) * CFrame.Angles(0, yaw, 0) * CFrame.new(0, -one.lo.Y, 0)
end

local function settleWalker(one: Resident, taken: { Vector3 }, ground: (number, number) -> number)
	local r = one.radius * 0.85
	local x, z = findSpot(taken, r)
	local home = Vector3.new(x, 0, z)
	local at, count = home, 1
	one.model:SetAttribute("Way1", home)
	for _ = 1, 60 do
		if count >= 6 then
			break
		end
		local turn, far = between(0, 2 * math.pi), between(4, 11)
		local to = home + Vector3.new(math.cos(turn) * far, 0, math.sin(turn) * far)
		-- Обход замкнут: с любой точки должна быть дорога и дальше, и домой.
		if
			(to - at).Magnitude > 3.5
			and clearWay(taken, at, to, r)
			and clearWay(taken, to, home, r)
		then
			count += 1
			one.model:SetAttribute("Way" .. count, to)
			at = to
		end
	end
	-- Соседи по дну держатся в стороне от чужого дома.
	table.insert(taken, Vector3.new(x, one.radius, z))
	return CFrame.new(x, ground(x, z) - one.lo.Y, z)
end

-- level — 0..1: рыбы расходятся по высоте, а не толпятся посередине. below — рост жителей дна:
-- над их головами и плавают.
local function settleSwimmer(one: Resident, level: number, below: number)
	local style = one.habit.style
	local body = one.hi - one.lo
	local long = math.max(body.X, body.Z) / 2
	local bottom, top = FLOOR + 1.4 - one.lo.Y, SURFACE - 0.9 - one.hi.Y
	if top < bottom then
		bottom, top = (top + bottom) / 2, (top + bottom) / 2
	end
	if style == "low" then
		top = math.min(top, bottom + 2)
	else
		bottom = math.min(bottom + below * 0.6, (bottom + top) / 2)
	end
	local rise = math.min((top - bottom) * 0.24, 1.9)
	local y = bottom + rise + (top - bottom - 2 * rise) * level
	-- Пока рыба ниже украшений, она держится перед ними.
	local low = y - rise + one.lo.Y < TOP_OF_DECOR
	local reachX = math.max(4, (if low then 18.5 else HX - 1.2) - long)
	local front, back = -HZ + 1.2 + long, (if low then 8 else HZ - 1.2) - long
	local reachZ = math.max(2, (back - front) / 2)
	local slow = style == "hover"
	local wide = reachX * between(if slow then 0.3 else 0.62, if slow then 0.5 else 1)
	local deep = reachZ * between(if slow then 0.4 else 0.6, if slow then 0.7 else 1)
	local at = Vector3.new(
		between(-1, 1) * (reachX - wide),
		y,
		(front + back) / 2 + between(-1, 1) * (reachZ - deep)
	)
	one.model:SetAttribute("At", at)
	one.model:SetAttribute("SwimX", wide)
	one.model:SetAttribute("SwimZ", deep)
	one.model:SetAttribute("SwimRise", rise)
	one.model:SetAttribute("SwimPath", math.random(1, 3))
	one.model:SetAttribute("SwimDir", if math.random() < 0.5 then -1 else 1)
	return CFrame.new(at)
end

local function populate(fishList: { Types.CaughtFish }, info: Types.AquariumInfo, folder: Folder)
	local dunes = Aquariums.dunes()
	local function ground(x: number, z: number): number
		return FishHabits.floor(x, z, dunes)
	end
	-- Середина бака на земле: у зоны Inside те же оси.
	local frame = info.inside.CFrame * CFrame.new(0, -(FLOOR + SURFACE) / 2, 0)
	local taken = Aquariums.obstacles()
	local residents: { Resident } = {}
	local swimming, below = 0, 0
	local squeeze = crowd(fishList)
	for _, fish in fishList do
		local one = prepare(fish, squeeze)
		table.insert(residents, one)
		if one.habit.move == "swim" then
			swimming += 1
		else
			below = math.max(below, one.hi.Y - one.lo.Y)
		end
	end
	-- Сначала сидячие: дорожки остальных обходят их стороной.
	local order: { [string]: number } = { sit = 1, walk = 2, swim = 3 }
	table.sort(residents, function(a: Resident, b: Resident)
		return order[a.habit.move] < order[b.habit.move]
	end)
	local nth = 0
	for _, one in residents do
		local place: CFrame
		if one.habit.move == "sit" then
			place = settleSitter(one, taken, ground)
		elseif one.habit.move == "walk" then
			place = settleWalker(one, taken, ground)
		else
			nth += 1
			place = settleSwimmer(one, (nth - between(0.25, 0.75)) / swimming, below)
		end
		local model = one.model
		model:SetAttribute("Tank", frame)
		model:SetAttribute("Dunes", dunes)
		model:PivotTo(frame * place * (POSES[one.habit.style] or CFrame.identity))
		CollectionService:AddTag(model, TAG)
		model.Parent = folder
	end
end

local shown: { [Player]: string } = {} -- какие рыбы уже плавают: те же — не пересоздаём

local function refresh(player: Player)
	local info = Harbor.aquariumOf(player)
	local profile = PlayerData.get(player)
	if not info or not profile then
		return
	end
	local folder = info.model:FindFirstChild("Fish")
	local swims = swimmers(profile.fish)
	local ids = {}
	for _, fish in swims do
		table.insert(ids, fish.uid)
	end
	local key = table.concat(ids, " ")
	if not folder or shown[player] ~= key then
		shown[player] = key
		if folder then
			folder:Destroy()
		end
		local newFolder = Instance.new("Folder")
		newFolder.Name = "Fish"
		newFolder.Parent = info.model
		populate(swims, info, newFolder)
	end

	info.sign.Text = "+$" .. Format.big(PlayerData.totalIncome(profile)) .. "/s"
end

local function clear(player: Player)
	shown[player] = nil
	local info = Harbor.aquariumOf(player)
	if not info then
		return
	end
	local folder = info.model:FindFirstChild("Fish")
	if folder then
		folder:Destroy()
	end
end

function AquariumDisplay.start()
	PlayerData.Changed:Connect(refresh)
	-- Harbor освобождает аквариум при выходе; чистим раньше него.
	Players.PlayerRemoving:Connect(clear)
end

return AquariumDisplay
