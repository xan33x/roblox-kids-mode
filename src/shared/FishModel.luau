--!strict
-- Рыба для показа: в аквариуме, над головой игрока и на карточке улова.
-- Есть src/shared/FishModels/<id>.rbxm — берётся она, иначе набросок фигуры (Shared/FishSketch).
-- Модель смотрит в −Z; тело — все сетки, кроме глаз (<Имя>Eyes): мутация красит только тело.
-- Рыба из кубиков (art/voxel): <Имя>, <Имя>Glow и серое <Имя>Clay. Серое тело встаёт вместо первых
-- двух только у мутанта: красится целиком, и на нём видны и рисунок, и каждый кубик.
-- У мутанта своя кожа: рисунок чешуи убираем, вид дают цвет и материал самой детали.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local FishSketch = require(ReplicatedStorage.Shared.FishSketch)
local Fishing = require(ReplicatedStorage.Shared.Fishing)
local Types = require(ReplicatedStorage.Shared.Types)

local FishModel = {}

-- Во сколько раз длина рыбы больше её «величины».
local LENGTH = 1.6
local SWING = 4.5 -- взмахи хвоста, радиан в секунду

type Look = { color: Color3, material: Enum.Material, shine: number }

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local LOOKS: { [string]: Look } = {
	silver = { color = rgb(168, 180, 204), material = Enum.Material.Foil, shine = 0.16 },
	gold = { color = rgb(255, 182, 34), material = Enum.Material.Foil, shine = 0.2 },
	frost = { color = rgb(150, 212, 250), material = Enum.Material.Glacier, shine = 0.06 },
	ember = { color = rgb(255, 124, 52), material = Enum.Material.CrackedLava, shine = 0 },
	toxic = { color = rgb(112, 240, 60), material = Enum.Material.SmoothPlastic, shine = 0.08 },
	diamond = { color = rgb(136, 230, 255), material = Enum.Material.Glass, shine = 0.38 },
	shadow = { color = rgb(26, 20, 42), material = Enum.Material.SmoothPlastic, shine = 0.1 },
	rainbow = { color = rgb(255, 90, 200), material = Enum.Material.Foil, shine = 0.14 },
	galaxy = { color = rgb(82, 42, 190), material = Enum.Material.Foil, shine = 0.26 },
	abyssal = { color = rgb(18, 48, 110), material = Enum.Material.Metal, shine = 0.34 },
}

-- На кубиках рисунок материала мельчит, а тёмные цвета съедают грани: этим мутациям свой вид.
local VOXEL: { [string]: Look } = {
	gold = { color = rgb(255, 170, 0), material = Enum.Material.SmoothPlastic, shine = 0.03 },
	frost = { color = rgb(160, 226, 255), material = Enum.Material.Ice, shine = 0.1 },
	ember = { color = rgb(255, 84, 12), material = Enum.Material.Neon, shine = 0 },
	shadow = { color = rgb(58, 44, 92), material = Enum.Material.SmoothPlastic, shine = 0.08 },
	abyssal = { color = rgb(34, 92, 206), material = Enum.Material.SmoothPlastic, shine = 0.3 },
}

-- Кость щупальца: axis — вокруг чего она машет вверх-вниз, arm — какое по счёту щупальце, joint —
-- какая кость от основания.
type Limb = { bone: Bone, axis: Vector3, arm: number, joint: number }
-- Всё, что шевелится: кости тела, хвоста и щупалец и детали, которые переливаются.
export type Rig = {
	body: Bone?,
	tail: Bone?,
	limbs: { Limb },
	rainbow: { BasePart },
	galaxy: { BasePart },
}

local function template(id: string): Model?
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local folder = if shared then shared:FindFirstChild("FishModels") else nil
	local found = if folder then folder:FindFirstChild(id) else nil
	return if found and found:IsA("Model") then found else nil
end

-- Есть ли что показать: модель или хотя бы набросок. Без этого вид в игру не выдаём.
function FishModel.has(id: string): boolean
	return template(id) ~= nil or FishSketch.has(id)
end

-- Лёгкая копия для косяков в море (art/README.md, «Рыбы из кубиков»): вшестеро меньше
-- треугольников, без мутаций. Нет копии — сама рыба.
function FishModel.light(id: string): string
	return if template(id .. "_shoal") then id .. "_shoal" else id
end

-- Из двух тел рыбы из кубиков оставляет нужное. true — это рыба из кубиков.
local function chooseBody(model: Model, mutated: boolean): boolean
	local clay: BasePart? = nil
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Name:match("Clay$") then
			clay = part
		end
	end
	if not clay then
		return false
	end
	if not mutated then
		clay:Destroy()
		return true
	end
	local name = string.sub(clay.Name, 1, -5)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and (part.Name == name or part.Name == name .. "Glow") then
			part:Destroy()
		end
	end
	return true
end

local function mutate(model: Model, mutation: string, voxel: boolean)
	local look = if voxel then VOXEL[mutation] or LOOKS[mutation] else LOOKS[mutation]
	if not look then
		return
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 and not part.Name:match("Eyes$") then
			local pattern = part:FindFirstChildOfClass("SurfaceAppearance")
			-- Без текстуры чешуи материал детали виден целиком: золото блестит, лава трескается.
			if pattern then
				pattern:Destroy()
			end
			part.Color = look.color
			part.Material = look.material
			part.Reflectance = look.shine
			part:SetAttribute(
				"Shift",
				if mutation == "rainbow" or mutation == "galaxy" then mutation else nil
			)
		end
	end
end

local function pieces(model: Model): number
	local count = 0
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") or inst:IsA("Bone") then
			count += 1
		end
	end
	return count
end

-- Рыба с сервера может дойти до клиента по частям; двигать её раньше времени нельзя:
-- опоздавшая деталь так и останется в стороне.
function FishModel.arrived(model: Model): boolean
	local expected = model:GetAttribute("Pieces")
	return typeof(expected) ~= "number" or pieces(model) >= expected
end

-- Детали закреплены и ни с чем не сталкиваются; size — величина рыбы в студах.
function FishModel.create(id: string, size: number, mutation: string?): Model
	local source = template(id)
	local model: Model
	if source then
		model = source:Clone()
		local extents = model:GetExtentsSize()
		model:ScaleTo(
			model:GetScale() * size * LENGTH / math.max(extents.X, extents.Y, extents.Z, 0.1)
		)
	else
		-- Нет ни модели, ни наброска — пустышка, чтобы код вокруг не падал.
		model = FishSketch.create(id, size * LENGTH) or Instance.new("Model")
	end
	local voxel = chooseBody(model, mutation ~= nil and LOOKS[mutation] ~= nil)
	if mutation then
		mutate(model, mutation, voxel)
	end
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
	model.Name = "Fish"
	-- По ним клиент вешает сияние редкости и искры мутации (client/FishFx).
	model:SetAttribute("FishId", id)
	model:SetAttribute("Mutation", mutation)
	model:SetAttribute("Pieces", pieces(model))
	return model
end

-- Рыба над головой игрока и в награде Кракена: одна и та же, подмены не видно. Высоких ужимаем:
-- иначе камера за спиной видит одни ноги.
local HELD, HIGH = 9.5, 9
function FishModel.held(fish: Types.CaughtFish): Model
	local size = math.max(1.8, Fishing.girth(fish.id, fish.size, HELD))
	local model = FishModel.create(fish.id, size, fish.mutation)
	local tall = model:GetExtentsSize().Y
	if tall > HIGH then
		model:ScaleTo(model:GetScale() * HIGH / tall)
	end
	return model
end

-- Наклон к камере, радиан: плоскую рыбу сбоку почти не видно, поворачиваем спиной.
function FishModel.tilt(model: Model): number
	local size = model:GetExtentsSize()
	return if size.Y < 0.4 * math.max(size.X, size.Z) and size.X > size.Y * 1.8 then 0.62 else 0
end

function FishModel.rig(model: Model): Rig
	local body = model:FindFirstChild("Body", true)
	local tail = model:FindFirstChild("Tail", true)
	local rainbow: { BasePart }, galaxy: { BasePart } = {}, {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			local shift = part:GetAttribute("Shift")
			if shift == "rainbow" then
				table.insert(rainbow, part)
			elseif shift == "galaxy" then
				table.insert(galaxy, part)
			end
		end
	end
	-- Щупальца (art/fish/shapes.py, arm_rig): LimbK_1…4. Оси костей в покое — как у модели, поэтому
	-- «наружу» — это просто сдвиг следующей кости.
	local limbs: { Limb } = {}
	for _, bone in model:GetDescendants() do
		local arm, joint = string.match(bone.Name, "^Limb(%d+)_(%d+)$")
		if arm and joint and bone:IsA("Bone") then
			local first = model:FindFirstChild(`Limb{arm}_2`, true)
			local out = if first and first:IsA("Bone") then first.Position else Vector3.zAxis
			out *= Vector3.new(1, 0, 1)
			out = if out.Magnitude > 0.001 then out.Unit else Vector3.zAxis
			table.insert(limbs, {
				bone = bone,
				axis = Vector3.new(out.Z, 0, -out.X),
				arm = tonumber(arm) or 1,
				joint = tonumber(joint) or 1,
			})
		end
	end
	return {
		limbs = limbs,
		body = if body and body:IsA("Bone") then body else nil,
		tail = if tail and tail:IsA("Bone") then tail else nil,
		rainbow = rainbow,
		galaxy = galaxy,
	}
end

-- Один кадр движения: хвост отстаёт от тела на четверть взмаха. Вызывать на клиенте.
function FishModel.animate(rig: Rig, t: number)
	if rig.body then
		rig.body.Transform = CFrame.Angles(0, 0, math.sin(t * SWING) * 0.12)
	end
	if rig.tail then
		rig.tail.Transform = CFrame.Angles(0, 0, math.sin(t * SWING - math.pi / 2) * 0.45)
	end
	-- Щупальца: волна бежит от основания к кончику, соседние идут вразнобой. Кончики гуляют сильнее.
	for _, limb in rig.limbs do
		local k, j = limb.arm, limb.joint
		local wave = t * 2.6 + k * 2.4 - j * 0.85
		local lift = math.sin(wave) * (0.1 + 0.07 * j) - 0.05
		local sway = math.sin(t * 1.7 + k * 1.3 - j * 0.7) * (0.1 + 0.06 * j)
		limb.bone.Transform = CFrame.fromAxisAngle(limb.axis, lift) * CFrame.Angles(0, sway, 0)
	end
	for _, part in rig.rainbow do
		part.Color = Color3.fromHSV(t * 0.15 % 1, 0.65, 1)
	end
	for _, part in rig.galaxy do
		-- Туманность: медленно плывёт от синего к пурпурному.
		part.Color = Color3.fromHSV(0.72 + 0.09 * math.sin(t * 0.8), 0.78, 0.72)
	end
end

return FishModel
