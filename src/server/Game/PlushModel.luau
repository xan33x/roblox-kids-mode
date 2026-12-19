--!strict
-- Надевает 3D-модель на плюша. Модели лежат в src/server/Plushes, имя файла = id плюша.
-- Шар остаётся невидимой основой: к нему крепятся подсказки, подписи и переноска.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)

local templates = script.Parent.Parent:WaitForChild("Plushes")

local GHOST_TRANSPARENCY = 0.65

local PlushModel = {}

-- Случайный номер цвета глазури; у плюшей без вариантов всегда 1.
function PlushModel.rollVariant(plushId: string): number
	local glazes = Config.PlushById[plushId].glazes
	return if glazes then math.random(#glazes) else 1
end

-- false — модели для этого плюша ещё нет, он остаётся шаром.
function PlushModel.attach(part: Part, plushId: string, variant: number, ghost: boolean): boolean
	local template = templates:FindFirstChild(plushId)
	if not template or not template:IsA("Model") then
		return false
	end
	local model = template:Clone()
	-- Живая синхронизация Rojo теряет PrimaryPart, поэтому корень ищем по имени.
	local root = model:FindFirstChild("RootPart")
	if not root or not root:IsA("BasePart") then
		warn("У модели плюша " .. plushId .. " нет RootPart")
		model:Destroy()
		return false
	end
	model.PrimaryPart = root
	local glazes = Config.PlushById[plushId].glazes
	for _, child in model:GetChildren() do
		if child:IsA("MeshPart") then
			child.Transparency = if ghost then GHOST_TRANSPARENCY else 0
			if glazes and child.Name == "Glaze" then
				child.Color = glazes[variant] or glazes[1]
			end
		end
	end
	root.Transparency = 1
	part.Transparency = 1

	-- Корень модели — у ног, поэтому ставим его на нижнюю точку шара.
	local feet = CFrame.new(0, -part.Size.Y / 2, 0)
	model:PivotTo(part.CFrame * feet)
	local weld = Instance.new("Weld")
	weld.Part0 = part
	weld.Part1 = root
	weld.C0 = feet
	weld.Parent = root
	model.Parent = part
	return true
end

return PlushModel
