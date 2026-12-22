--!strict
-- Рыба для показа: в аквариуме, над головой игрока и на карточке улова.
-- Есть src/shared/FishModels/<id>.rbxm — берётся она, иначе шар цвета редкости.
-- Модель смотрит в −Z; тело — все сетки, кроме глаз (<Имя>Eyes): мутация красит только тело.
-- Рисунок чешуи скриптом не перекрасить, поэтому в шаблоне лежит MutationSkin —
-- SurfaceAppearance с одним рельефом, а цвет и материал мутации задаёт сама деталь.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local FishModel = {}

-- Рыба вытянута, а шар — нет: при той же «величине» модель делаем длиннее.
local LENGTH = 1.6
local SWING = 4.5 -- взмахи хвоста, радиан в секунду

type Look = { color: Color3, material: Enum.Material }

local LOOKS: { [string]: Look } = {
	gold = { color = Color3.fromRGB(245, 160, 20), material = Enum.Material.Foil },
	diamond = { color = Color3.fromRGB(105, 190, 225), material = Enum.Material.Glass },
	rainbow = { color = Color3.fromRGB(255, 90, 200), material = Enum.Material.SmoothPlastic },
	abyssal = { color = Color3.fromRGB(60, 25, 140), material = Enum.Material.Foil },
}

-- Всё, что шевелится: кости тела и хвоста и детали, которые переливаются.
export type Rig = { body: Bone?, tail: Bone?, rainbow: { BasePart } }

local function template(id: string): Model?
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local folder = if shared then shared:FindFirstChild("FishModels") else nil
	local found = if folder then folder:FindFirstChild(id) else nil
	return if found and found:IsA("Model") then found else nil
end

local function ball(id: string, size: number): Model
	local model = Instance.new("Model")
	local part = Instance.new("Part")
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.new(size, size, size)
	part.Color = Config.RarityById[Config.FishById[id].rarity].color
	part.Material = Enum.Material.SmoothPlastic
	part.Parent = model
	model.PrimaryPart = part
	return model
end

local function mutate(model: Model, mutation: string)
	local look = LOOKS[mutation]
	if not look then
		return
	end
	local skin = model:FindFirstChild("MutationSkin")
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Transparency < 1 and not part.Name:match("Eyes$") then
			local pattern = part:FindFirstChildOfClass("SurfaceAppearance")
			if pattern then
				pattern:Destroy()
				if skin then
					skin:Clone().Parent = part
				end
			end
			part.Color = look.color
			part.Material = look.material
			part:SetAttribute("Rainbow", if mutation == "rainbow" then true else nil)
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
		model = ball(id, size)
	end
	if mutation then
		mutate(model, mutation)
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
	model:SetAttribute("Pieces", pieces(model))
	return model
end

function FishModel.rig(model: Model): Rig
	local body = model:FindFirstChild("Body", true)
	local tail = model:FindFirstChild("Tail", true)
	local rainbow: { BasePart } = {}
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part:GetAttribute("Rainbow") then
			table.insert(rainbow, part)
		end
	end
	return {
		body = if body and body:IsA("Bone") then body else nil,
		tail = if tail and tail:IsA("Bone") then tail else nil,
		rainbow = rainbow,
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
	for _, part in rig.rainbow do
		part.Color = Color3.fromHSV(t * 0.15 % 1, 0.65, 1)
	end
end

return FishModel
