--!strict
-- Модели предметов, которые вылетают из места тренировки (набросок из деталей).
-- Каждый предмет — список деталей: вид, размер, сдвиг, цвет, поворот (градусы), материал, прозрачность.
-- Вид: B — блок, S — шар, C — цилиндр вдоль X, V — цилиндр стоя, W — клин, E — эллипсоид.
-- Есть модель item_<имя> (art/harbor/items.py) — берётся она. Неизвестное имя — цветной кубик.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Skins = require(ReplicatedStorage.Shared.Skins)

local ItemModels = {}

-- Предметы пруда и разлома, которые выглядят как уже готовые.
local SAME: { [string]: string } = {
	["Tire"] = "Car Tire",
	["Boat Anchor"] = "Rusty Anchor",
	["Treasure Box"] = "Treasure Chest",
	["King's Crown"] = "King Crown",
}

type Spec = { any }

local function c(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end
local function v(x: number, y: number, z: number): Vector3
	return Vector3.new(x, y, z)
end

local BROWN, DARK, WHITE, BLACK = c(115, 78, 48), c(60, 45, 35), c(240, 240, 235), c(25, 25, 30)
local GOLD, RUST, GREY = c(240, 185, 40), c(165, 85, 45), c(150, 155, 160)
local M = Enum.Material

local MODELS: { [string]: { Spec } } = {
	["Old Boot"] = {
		{ "B", v(1.7, 0.22, 0.75), v(0.1, -0.45, 0), DARK },
		{ "B", v(1.3, 0.45, 0.7), v(0.05, -0.15, 0), BROWN, nil, M.Leather },
		{ "B", v(0.65, 1.1, 0.68), v(-0.45, 0.45, 0), BROWN, nil, M.Leather },
		{ "S", v(0.7, 0.7, 0.7), v(0.62, -0.13, 0), BROWN },
		{ "B", v(0.1, 0.5, 0.5), v(-0.1, 0.5, 0), c(200, 190, 160) },
	},
	["Banana Peel"] = {
		{ "S", v(0.55, 0.55, 0.55), v(0, 0.1, 0), c(235, 200, 60) },
		{ "B", v(0.15, 0.25, 0.15), v(0, 0.45, 0), c(100, 75, 40) },
		{ "B", v(0.35, 0.1, 1.1), v(0, -0.1, 0.55), c(245, 215, 60), v(25, 0, 0) },
		{ "B", v(0.35, 0.1, 1.1), v(0.48, -0.1, -0.28), c(240, 210, 55), v(25, 120, 0) },
		{ "B", v(0.35, 0.1, 1.1), v(-0.48, -0.1, -0.28), c(245, 215, 60), v(25, 240, 0) },
	},
	["Tin Can"] = {
		{ "V", v(1.1, 0.8, 0.8), v(0, 0, 0), GREY, nil, M.Metal },
		{ "V", v(0.6, 0.83, 0.83), v(0, 0, 0), c(210, 60, 55) },
		{ "V", v(0.05, 0.7, 0.7), v(0, 0.55, 0), c(110, 110, 115), nil, M.Metal },
	},
	["Fish Bone"] = {
		{ "B", v(1.7, 0.1, 0.1), v(0, 0, 0), WHITE },
		{ "E", v(0.6, 0.5, 0.3), v(0.95, 0, 0), WHITE },
		{ "W", v(0.08, 0.6, 0.4), v(-0.95, 0, 0), WHITE, v(0, 90, 90) },
		{ "B", v(0.07, 0.7, 0.07), v(-0.5, 0, 0), WHITE },
		{ "B", v(0.07, 0.8, 0.07), v(-0.15, 0, 0), WHITE },
		{ "B", v(0.07, 0.8, 0.07), v(0.2, 0, 0), WHITE },
		{ "B", v(0.07, 0.6, 0.07), v(0.5, 0, 0), WHITE },
		{ "S", v(0.12, 0.12, 0.12), v(1.1, 0.08, -0.14), BLACK },
	},
	["Rubber Duck"] = {
		{ "E", v(1.2, 0.9, 0.95), v(0, -0.15, 0), c(255, 215, 40) },
		{ "S", v(0.7, 0.7, 0.7), v(0.35, 0.45, 0), c(255, 215, 40) },
		{ "B", v(0.35, 0.12, 0.3), v(0.75, 0.4, 0), c(255, 130, 30) },
		{ "S", v(0.12, 0.12, 0.12), v(0.6, 0.58, -0.22), BLACK },
		{ "S", v(0.12, 0.12, 0.12), v(0.6, 0.58, 0.22), BLACK },
	},
	["Worn Sneaker"] = {
		{ "B", v(1.7, 0.25, 0.75), v(0.05, -0.4, 0), c(225, 225, 220) },
		{ "B", v(1.2, 0.55, 0.7), v(-0.1, -0.02, 0), c(90, 120, 170), nil, M.Fabric },
		{ "S", v(0.6, 0.6, 0.6), v(0.55, -0.15, 0), c(90, 120, 170) },
		{ "B", v(0.6, 0.08, 0.4), v(0.15, 0.28, 0), WHITE, v(0, 0, -15) },
		{ "B", v(0.5, 0.45, 0.72), v(-0.55, 0.3, 0), c(80, 105, 150), nil, M.Fabric },
	},
	["Soda Bottle"] = {
		{ "V", v(1.1, 0.55, 0.55), v(0, -0.2, 0), c(90, 190, 110), nil, M.Glass, 0.3 },
		{ "V", v(0.45, 0.25, 0.25), v(0, 0.55, 0), c(90, 190, 110), nil, M.Glass, 0.3 },
		{ "V", v(0.12, 0.3, 0.3), v(0, 0.82, 0), c(210, 60, 55) },
		{ "V", v(0.4, 0.57, 0.57), v(0, -0.2, 0), WHITE },
	},
	["Flip-Flop"] = {
		{ "E", v(1.5, 0.15, 0.65), v(0, -0.2, 0), c(255, 120, 170) },
		{ "B", v(0.07, 0.25, 0.55), v(0.05, -0.02, -0.18), c(80, 200, 220), v(0, 40, 0) },
		{ "B", v(0.07, 0.25, 0.55), v(0.05, -0.02, 0.18), c(80, 200, 220), v(0, -40, 0) },
	},
	["Broken Sunglasses"] = {
		{ "C", v(0.08, 0.6, 0.6), v(0, 0, -0.4), BLACK, v(0, 90, 0), M.Glass },
		{ "C", v(0.08, 0.6, 0.6), v(0.05, -0.08, 0.4), BLACK, v(0, 90, 20), M.Glass },
		{ "B", v(0.08, 0.08, 0.25), v(0, 0.12, 0), c(200, 60, 60) },
		{ "B", v(1, 0.07, 0.07), v(-0.5, 0.1, -0.72), c(200, 60, 60) },
		{ "B", v(0.8, 0.07, 0.07), v(-0.3, 0.3, 0.72), c(200, 60, 60), v(0, 0, 35) },
	},
	["Seaweed Clump"] = {
		{ "S", v(0.8, 0.8, 0.8), v(0, -0.3, 0), c(40, 110, 60) },
		{ "B", v(0.2, 1.3, 0.12), v(0.15, 0.3, 0), c(60, 160, 80), v(0, 0, -20) },
		{ "B", v(0.2, 1.1, 0.12), v(-0.2, 0.25, 0.1), c(70, 175, 90), v(15, 0, 25) },
		{ "B", v(0.2, 1.2, 0.12), v(0, 0.3, -0.2), c(50, 140, 70), v(-25, 0, 5) },
	},
	["Torn Suitcase"] = {
		{ "B", v(1.9, 1.35, 0.65), v(0, 0, 0), c(150, 95, 55), nil, M.Leather },
		{ "B", v(1.95, 0.15, 0.7), v(0, 0.35, 0), c(90, 60, 35) },
		{ "B", v(1.95, 0.15, 0.7), v(0, -0.35, 0), c(90, 60, 35) },
		{ "B", v(0.6, 0.12, 0.15), v(0, 0.8, 0), DARK },
		{ "B", v(0.5, 0.45, 0.05), v(0.45, -0.1, -0.34), c(220, 200, 160) },
		{ "S", v(0.4, 0.4, 0.4), v(0.5, -0.1, -0.35), c(245, 240, 225) },
	},
	["Car Tire"] = {
		{ "C", v(0.75, 2.1, 2.1), v(0, 0, 0), BLACK, v(0, 90, 0) },
		{ "C", v(0.78, 1.1, 1.1), v(0, 0, 0), GREY, v(0, 90, 0), M.Metal },
		{ "C", v(0.8, 0.35, 0.35), v(0, 0, 0), c(100, 100, 105), v(0, 90, 0), M.Metal },
	},
	["Rusty Teapot"] = {
		{ "S", v(1.25, 1.25, 1.25), v(0, -0.1, 0), RUST, nil, M.Metal },
		{ "V", v(0.2, 0.6, 0.6), v(0, 0.55, 0), RUST, nil, M.Metal },
		{ "S", v(0.2, 0.2, 0.2), v(0, 0.72, 0), DARK },
		{ "B", v(0.75, 0.2, 0.2), v(0.75, 0.15, 0), RUST, v(0, 0, 35), M.Metal },
		{ "B", v(0.15, 0.7, 0.15), v(-0.75, 0, 0), DARK },
	},
	["Traffic Cone"] = {
		{ "B", v(1.3, 0.15, 1.3), v(0, -0.65, 0), c(255, 110, 20) },
		{ "V", v(0.45, 0.95, 0.95), v(0, -0.35, 0), c(255, 110, 20) },
		{ "V", v(0.4, 0.72, 0.72), v(0, 0.05, 0), WHITE },
		{ "V", v(0.4, 0.5, 0.5), v(0, 0.45, 0), c(255, 110, 20) },
		{ "V", v(0.25, 0.3, 0.3), v(0, 0.75, 0), c(255, 110, 20) },
	},
	["Old Phone"] = {
		{ "B", v(0.75, 1.35, 0.16), v(0, 0, 0), c(55, 55, 60) },
		{ "B", v(0.62, 1.05, 0.03), v(0, 0.05, -0.09), c(120, 190, 230), nil, M.Glass },
		{ "B", v(0.03, 0.9, 0.04), v(0.05, 0.05, -0.11), WHITE, v(0, 0, 25) },
		{ "S", v(0.12, 0.12, 0.12), v(0, -0.56, -0.08), GREY },
	},
	["Message in a Bottle"] = {
		{ "C", v(1.4, 0.65, 0.65), v(0, 0, 0), c(150, 220, 190), nil, M.Glass, 0.45 },
		{ "C", v(0.45, 0.28, 0.28), v(0.9, 0, 0), c(150, 220, 190), nil, M.Glass, 0.45 },
		{ "C", v(0.25, 0.25, 0.25), v(1.2, 0, 0), c(170, 120, 70) },
		{ "C", v(1, 0.3, 0.3), v(-0.05, 0, 0), c(240, 225, 180) },
		{ "C", v(0.1, 0.33, 0.33), v(-0.05, 0, 0), c(200, 60, 55) },
	},
	["Old Compass"] = {
		{ "V", v(0.25, 1.3, 1.3), v(0, 0, 0), GOLD, nil, M.Metal },
		{ "V", v(0.27, 1.05, 1.05), v(0, 0, 0), WHITE },
		{ "B", v(0.1, 0.05, 0.85), v(0, 0.15, 0), c(220, 50, 50), v(0, 35, 0) },
		{ "C", v(0.15, 0.3, 0.3), v(0, 0, -0.7), GOLD, v(0, 90, 0), M.Metal },
	},
	["Captain Hat"] = {
		{ "V", v(0.15, 1.9, 1.9), v(0, -0.25, 0), c(30, 40, 70) },
		{ "E", v(1.3, 0.8, 1.1), v(0, 0.1, 0), c(30, 40, 70) },
		{ "V", v(0.12, 1.32, 1.32), v(0, -0.12, 0), GOLD },
		{ "S", v(0.3, 0.3, 0.3), v(0, 0.15, -0.55), GOLD },
	},
	["Toy Sailboat"] = {
		{ "B", v(1.5, 0.45, 0.65), v(-0.1, -0.5, 0), c(200, 70, 60) },
		{ "W", v(0.65, 0.45, 0.5), v(0.9, -0.5, 0), c(200, 70, 60), v(0, -90, 0) },
		{ "B", v(0.1, 1.6, 0.1), v(0, 0.3, 0), BROWN },
		{ "W", v(0.06, 1.2, 0.9), v(-0.45, 0.3, 0), WHITE, v(0, 90, 0) },
		{ "B", v(0.35, 0.22, 0.04), v(0.18, 1.05, 0), c(60, 160, 230) },
	},
	["Rusty Anchor"] = {
		{ "B", v(0.25, 1.7, 0.25), v(0, 0.1, 0), c(80, 75, 75), nil, M.Metal },
		{ "B", v(1.1, 0.22, 0.22), v(0, 0.7, 0), c(80, 75, 75), nil, M.Metal },
		{ "C", v(0.15, 0.45, 0.45), v(0, 1.05, 0), RUST, v(0, 90, 0), M.Metal },
		{ "B", v(0.9, 0.22, 0.22), v(-0.38, -0.65, 0), c(80, 75, 75), v(0, 0, -35), M.Metal },
		{ "B", v(0.9, 0.22, 0.22), v(0.38, -0.65, 0), c(80, 75, 75), v(0, 0, 35), M.Metal },
		{ "S", v(0.35, 0.35, 0.35), v(-0.75, -0.35, 0), RUST },
		{ "S", v(0.35, 0.35, 0.35), v(0.75, -0.35, 0), RUST },
	},
	["Pearl Clam"] = {
		{ "E", v(1.6, 0.45, 1.3), v(0, -0.25, 0), c(240, 160, 190) },
		{ "E", v(1.6, 0.45, 1.3), v(0, 0.25, 0.25), c(245, 175, 200), v(-35, 0, 0) },
		{ "S", v(0.5, 0.5, 0.5), v(0, 0, -0.1), c(250, 248, 255), nil, M.Neon },
	},
	["Ship Wheel"] = {
		{ "C", v(0.25, 0.55, 0.55), v(0, 0, 0), c(160, 110, 60), v(0, 90, 0), M.Wood },
		{ "B", v(2.2, 0.14, 0.14), v(0, 0, 0), BROWN },
		{ "B", v(2.2, 0.14, 0.14), v(0, 0, 0), BROWN, v(0, 0, 45) },
		{ "B", v(2.2, 0.14, 0.14), v(0, 0, 0), BROWN, v(0, 0, 90) },
		{ "B", v(2.2, 0.14, 0.14), v(0, 0, 0), BROWN, v(0, 0, 135) },
		{ "C", v(0.18, 1.7, 1.7), v(0, 0, 0.0), c(150, 100, 55), v(0, 90, 0), M.Wood, 0 },
		{ "C", v(0.2, 1.4, 1.4), v(0, 0, 0), c(255, 255, 255), v(0, 90, 0), nil, 1 },
	},
	["Diving Helmet"] = {
		{ "S", v(1.45, 1.45, 1.45), v(0, 0.1, 0), c(200, 120, 70), nil, M.Metal },
		{ "C", v(0.2, 0.75, 0.75), v(0, 0.1, -0.68), c(150, 210, 240), v(0, 90, 0), M.Glass, 0.2 },
		{ "C", v(0.12, 0.9, 0.9), v(0, 0.1, -0.62), GOLD, v(0, 90, 0), M.Metal },
		{ "V", v(0.35, 1.4, 1.4), v(0, -0.6, 0), c(180, 105, 60), nil, M.Metal },
		{ "S", v(0.18, 0.18, 0.18), v(0.6, -0.6, -0.5), GOLD },
		{ "S", v(0.18, 0.18, 0.18), v(-0.6, -0.6, -0.5), GOLD },
	},
	["Treasure Chest"] = {
		{ "B", v(1.5, 0.85, 0.95), v(0, -0.3, 0), c(130, 80, 45), nil, M.WoodPlanks },
		{ "C", v(1.5, 0.95, 0.95), v(0, 0.12, 0), c(140, 88, 50), nil, M.WoodPlanks },
		{ "B", v(0.15, 1.5, 1.0), v(-0.5, -0.05, 0), GOLD, nil, M.Metal },
		{ "B", v(0.15, 1.5, 1.0), v(0.5, -0.05, 0), GOLD, nil, M.Metal },
		{ "B", v(0.3, 0.35, 0.08), v(0, -0.05, -0.5), GOLD, nil, M.Metal },
		{ "S", v(0.3, 0.3, 0.3), v(0.2, 0.62, 0), GOLD, nil, M.Neon },
	},
	["Money Bag"] = {
		{ "S", v(1.4, 1.4, 1.4), v(0, -0.15, 0), c(225, 195, 130), nil, M.Fabric },
		{ "V", v(0.3, 0.55, 0.55), v(0, 0.6, 0), c(200, 165, 100), nil, M.Fabric },
		{ "V", v(0.12, 0.62, 0.62), v(0, 0.6, 0), c(200, 60, 55) },
		{ "S", v(0.6, 0.6, 0.6), v(0, 0.95, 0), c(225, 195, 130), nil, M.Fabric },
	},
	["Barrel"] = {
		{ "V", v(1.7, 1.25, 1.25), v(0, 0, 0), c(150, 100, 58), nil, M.Wood },
		{ "V", v(0.14, 1.34, 1.34), v(0, 0.5, 0), GREY, nil, M.Metal },
		{ "V", v(0.14, 1.34, 1.34), v(0, -0.5, 0), GREY, nil, M.Metal },
	},
	["Old Bike"] = {
		{ "C", v(0.12, 1.1, 1.1), v(-0.8, -0.35, 0), BLACK, v(0, 90, 0) },
		{ "C", v(0.12, 1.1, 1.1), v(0.8, -0.35, 0), BLACK, v(0, 90, 0) },
		{ "B", v(1.5, 0.12, 0.12), v(0, 0.15, 0), c(60, 116, 150), nil, M.Metal },
		{ "B", v(0.12, 0.9, 0.12), v(-0.35, 0.1, 0), c(60, 116, 150), nil, M.Metal },
		{ "B", v(0.45, 0.12, 0.25), v(-0.4, 0.6, 0), BROWN },
		{ "B", v(0.1, 0.1, 0.9), v(0.55, 0.65, 0), GREY, nil, M.Metal },
	},
	["Sunken Statue"] = {
		{ "B", v(1, 0.3, 1), v(0, -0.9, 0), GREY, nil, M.Slate },
		{ "V", v(1, 0.75, 0.75), v(0, -0.25, 0), GREY, nil, M.Slate },
		{ "S", v(0.7, 0.7, 0.7), v(0, 0.6, 0), GREY, nil, M.Slate },
		{ "V", v(0.2, 0.7, 0.7), v(0, 0.95, 0), GOLD, nil, M.Metal },
	},
	["Ship Cannon"] = {
		{ "C", v(2, 0.6, 0.6), v(0.1, 0.15, 0), c(60, 62, 70), v(0, 0, 9), M.Metal },
		{ "B", v(1.4, 0.45, 0.8), v(-0.2, -0.35, 0), BROWN, nil, M.Wood },
		{ "C", v(1.1, 0.5, 0.5), v(-0.6, -0.65, 0), DARK, v(0, 90, 0), M.Wood },
		{ "C", v(1.1, 0.5, 0.5), v(0.3, -0.65, 0), DARK, v(0, 90, 0), M.Wood },
	},
}

local KIND: { [string]: Enum.PartType } = { S = Enum.PartType.Ball, C = Enum.PartType.Cylinder }

-- Собирает модель предмета вокруг (0,0,0); PrimaryPart — невидимый центр.
function ItemModels.build(name: string): Model
	local model = Instance.new("Model")
	model.Name = name
	local center = Instance.new("Part")
	center.Name = "Center"
	center.Size = Vector3.one * 0.2
	center.Transparency = 1
	center.Anchored = true
	center.CanCollide = false
	center.CanQuery = false
	center.Parent = model
	model.PrimaryPart = center
	local kindName = SAME[name] or name
	local id = "item_" .. string.gsub(string.lower(kindName), "[^%a]+", "_")
	if Skins.place(id, CFrame.identity, model) then
		return model
	end
	local specs = MODELS[kindName] or { { "B", v(1, 1, 1), v(0, 0, 0), c(200, 150, 220) } }
	for _, spec in specs do
		local kind, size, pos, color = spec[1], spec[2], spec[3], spec[4]
		local rot: Vector3 = spec[5] or Vector3.zero
		local p: BasePart = if kind == "W" then Instance.new("WedgePart") else Instance.new("Part")
		if kind == "S" or kind == "C" then
			(p :: Part).Shape = KIND[kind]
		elseif kind == "V" then
			(p :: Part).Shape = Enum.PartType.Cylinder
			rot += Vector3.new(0, 0, 90)
			size = Vector3.new(size.X, size.Y, size.Z)
		end
		p.Size = size
		p.CFrame = CFrame.new(pos)
			* CFrame.Angles(math.rad(rot.X), math.rad(rot.Y), math.rad(rot.Z))
		p.Color = color
		p.Material = spec[6] or Enum.Material.SmoothPlastic
		p.Transparency = spec[7] or 0
		p.Anchored = true
		p.CanCollide = false
		p.CanQuery = false
		p.CanTouch = false
		p.CastShadow = false
		if kind == "E" then
			local mesh = Instance.new("SpecialMesh")
			mesh.MeshType = Enum.MeshType.Sphere
			mesh.Parent = p
		end
		p.Parent = model
	end
	if name == "Money Bag" then
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 220, 90)
		light.Range = 8
		light.Brightness = 3
		light.Parent = center
		local gui = Instance.new("SurfaceGui")
		gui.Face = Enum.NormalId.Front
		gui.AlwaysOnTop = false
		local front = Instance.new("Part")
		front.Name = "Sign"
		front.Size = v(0.8, 0.8, 0.05)
		front.CFrame = CFrame.new(0, -0.1, -0.78)
		front.Transparency = 1
		front.Anchored = true
		front.CanCollide = false
		front.Parent = model
		gui.Parent = front
		local label = Instance.new("TextLabel")
		label.Size = UDim2.fromScale(1, 1)
		label.BackgroundTransparency = 1
		label.Text = "$"
		label.FontFace =
			Font.new("rbxasset://fonts/families/Montserrat.json", Enum.FontWeight.Heavy)
		label.TextScaled = true
		label.TextColor3 = Color3.fromRGB(40, 150, 60)
		label.Parent = gui
	end
	return model
end

return ItemModels
