--!strict
-- Подмена набросков моделями (docs/plan-realizm.md, раздел 2).
-- Модель лежит в src/shared/Models/<категория>/<имя>.rbxm. Есть модель — ставится она, а детали
-- наброска остаются невидимыми и отвечают за столкновения. Нет модели — виден набросок.
-- Размер и центр берутся из Shared/ModelInfo: сбитый при импорте масштаб или центр не мешает.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ModelInfo = require(ReplicatedStorage.Shared.ModelInfo)

local Skins = {}

local function template(name: string): Instance?
	local info = ModelInfo[name]
	local shared = ReplicatedStorage:FindFirstChild("Shared")
	local models = if shared then shared:FindFirstChild("Models") else nil
	local category = if models and info then models:FindFirstChild(info.category) else nil
	return if category then category:FindFirstChild(name) else nil
end

function Skins.has(name: string): boolean
	return template(name) ~= nil
end

-- Ставит модель так, чтобы её нулевая точка (см. скрипты art/harbor) попала в frame.
-- Если модель пришла повёрнутой, на ней в Studio ставят атрибут Yaw — поправку в градусах.
function Skins.place(name: string, frame: CFrame, parent: Instance, scale: number?): Model?
	local source = template(name)
	if not source then
		return nil
	end
	local model: Model
	local copy = source:Clone()
	if copy:IsA("Model") then
		model = copy
	else
		model = Instance.new("Model")
		copy.Parent = model
	end
	model.Name = "Skin_" .. name
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			inst.Anchored = true
			inst.CanCollide = false
			inst.CanQuery = false
			inst.CanTouch = false
		end
	end
	local info = ModelInfo[name]
	local k = scale or 1
	local _, size = model:GetBoundingBox()
	if size.Magnitude > 0.01 then
		model:ScaleTo(model:GetScale() * info.size.Magnitude * k / size.Magnitude)
	end
	local yaw = source:GetAttribute("Yaw")
	local turn = CFrame.Angles(0, math.rad(if typeof(yaw) == "number" then yaw else 0), 0)
	local box = model:GetBoundingBox()
	model:PivotTo(frame * CFrame.new(info.center * k) * turn * box:ToObjectSpace(model:GetPivot()))
	model.Parent = parent
	return model
end

-- Модель, которую двигают нулевой точкой и меняют в размере. Детали без текстуры (в Blender — glow)
-- светятся: glow — они по имени.
export type Prop = {
	model: Model,
	glow: { [string]: MeshPart },
	put: (at: CFrame, scale: number?) -> (),
}
function Skins.prop(name: string, parent: Instance, scale: number?): Prop?
	local model = Skins.place(name, CFrame.identity, parent, scale)
	if not model then
		return nil
	end
	local glow: { [string]: MeshPart } = {}
	for _, part in model:GetDescendants() do
		if part:IsA("MeshPart") then
			part.CastShadow = false
			if not part:FindFirstChildOfClass("SurfaceAppearance") then
				part.Material = Enum.Material.Neon
				glow[part.Name] = part
			end
		end
	end
	local rest, base, now = model:GetPivot(), model:GetScale(), 1
	return {
		model = model,
		glow = glow,
		put = function(at: CFrame, k: number?)
			local size = math.max(k or 1, 0.02)
			if math.abs(size - now) > 0.001 then
				now = size
				model:ScaleTo(base * size)
			end
			model:PivotTo(at * (rest.Rotation + rest.Position * now))
		end,
	}
end

-- Делает модель твёрдой по её собственной форме. Нужна модель с точными столкновениями
-- (CollisionFidelity в .rbxm), иначе твёрдой станет вся её коробка.
function Skins.solid(model: Model)
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			inst.CanCollide = true
		end
	end
end

-- Прячет деталь наброска: столкновения остаются, вид даёт модель.
function Skins.hide(part: BasePart)
	part.Transparency = 1
	part.CastShadow = false
end

return Skins
