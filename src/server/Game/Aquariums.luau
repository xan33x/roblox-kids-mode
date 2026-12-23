--!strict
-- Аквариум игрока: основание, стёкла, рама, вход, вода, дно с украшениями, табличка дохода,
-- стойка для лайков и место тренировки. Рыб сажает Systems/AquariumDisplay.
-- Раскладка — Config.Harbor.Aquarium (раздел 3.5 GDD).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Types = require(ReplicatedStorage.Shared.Types)
local Kit = require(script.Parent.Kit)

local Aquariums = {}

local H = Config.Harbor
local SPARKLE = "rbxasset://textures/particles/sparkles_main.dds"
local part, ball = Kit.part, Kit.ball

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

-- Дно аквариума: модель, место (x, z), поворот и масштаб. Середина свободна для игрока и рыб.
local AQUARIUM_DECOR: { { any } } = {
	{ "rock", -20, 10.5, 0.4, 1.1 },
	{ "rock", 21, 9, 2.2, 0.9 },
	{ "rock", 22, -9.5, 4, 0.6 },
	{ "rock", 2, 12, 5.2, 0.7 },
	{ "coral_branch", -15, 11.5, 0, 1.2 },
	{ "coral_branch", 23, 2, 2, 0.9 },
	{ "coral_branch", 9, 12, 3.4, 1 },
	{ "coral_branch", -23, -2, 4.4, 0.8 },
	{ "coral_brain", 15, 11, 1, 1.1 },
	{ "coral_brain", -22.5, -9, 3, 0.8 },
	{ "coral_brain", -6, 12.4, 2, 0.8 },
	{ "coral_tube", -10, 12, 0.5, 1.1 },
	{ "coral_tube", -23, 4, 2.6, 1 },
	{ "coral_tube", 22.5, -4, 1.4, 0.8 },
	{ "kelp", -23.5, 12.5, 0, 1.5 },
	{ "kelp", 23.5, 12.5, 1.2, 1.6 },
	{ "kelp", -2, 13, 2.4, 1.3 },
	{ "kelp", 19, 13, 3.6, 1.2 },
	{ "kelp", -18.5, 13, 4.1, 1.4 },
}

-- Одевает набросок аквариума в модели из art/harbor/aquarium.py, если они загружены.
local function dressAquarium(model: Model, at: (number, number, number) -> CFrame)
	local A = H.Aquarium
	local S = A.Size
	local function hideAll(name: string)
		for _, child in model:GetChildren() do
			if child.Name == name and child:IsA("BasePart") then
				Skins.hide(child)
			end
		end
	end
	if Skins.place("aquarium_base", at(0, 0, 0), model) then
		hideAll("Base")
	end
	if Skins.has("aquarium_column") then
		hideAll("Corner")
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				Skins.place("aquarium_column", at(sx * S.X / 2, 1, sz * S.Z / 2), model)
			end
		end
	end
	if Skins.has("aquarium_rim") and Skins.has("aquarium_rim_long") then
		hideAll("Rim")
		local quarter = CFrame.Angles(0, math.pi / 2, 0)
		for _, y in { 2, 1.5 + S.Y } do
			for _, side in { -1, 1 } do
				Skins.place("aquarium_rim", at(side * S.X / 2, y, 0) * quarter, model)
				-- Внизу спереди балки нет: там вход.
				if side == 1 or y > 2 then
					Skins.place("aquarium_rim_long", at(0, y, side * S.Z / 2), model)
				end
			end
		end
	end
	Skins.place("aquarium_door", at(0, 1.5, -S.Z / 2), model)
	for _, item in AQUARIUM_DECOR do
		local frame = at(item[2], 1.85, item[3]) * CFrame.Angles(0, item[4], 0)
		local decor = Skins.place(item[1], frame, model, item[5])
		if decor and item[1] == "kelp" then
			CollectionService:AddTag(decor, "SeaSway")
		end
	end
end

function Aquariums.build(folder: Instance, index: number, center: Vector3): Types.AquariumInfo
	local A = H.Aquarium
	local S = A.Size
	local model: Model = Kit.create("Model", { Name = "Aquarium" .. index, Parent = folder })
	-- Вход смотрит на пирс: локальная ось -Z направлена к центру гавани.
	local cf = CFrame.lookAt(center, Vector3.new(0, center.Y, 0))
	local function at(x: number, y: number, z: number): CFrame
		return cf * CFrame.new(x, y, z)
	end
	local glassColor = rgb(185, 230, 255)
	local frameColor = rgb(45, 55, 80)
	local t = 0.6

	part({
		Name = "Base",
		Size = Vector3.new(S.X + 4, 1.5, S.Z + 4),
		CFrame = at(0, 0.75, 0),
		Color = rgb(225, 225, 230),
		Material = Enum.Material.Concrete,
		Parent = model,
	})
	part({
		Name = "Sand",
		Size = Vector3.new(S.X, 0.4, S.Z),
		CFrame = at(0, 1.7, 0),
		Color = rgb(240, 220, 170),
		Material = Enum.Material.Sand,
		Parent = model,
	})

	local function glass(name: string, size: Vector3, frame: CFrame)
		part({
			Name = name,
			Size = size,
			CFrame = frame,
			Color = glassColor,
			Material = Enum.Material.Glass,
			Transparency = 0.6,
			CastShadow = false,
			Parent = model,
		})
	end
	local wallY = 1.5 + S.Y / 2
	glass("GlassBack", Vector3.new(S.X, S.Y, t), at(0, wallY, S.Z / 2))
	glass("GlassLeft", Vector3.new(t, S.Y, S.Z), at(-S.X / 2, wallY, 0))
	glass("GlassRight", Vector3.new(t, S.Y, S.Z), at(S.X / 2, wallY, 0))
	local side = (S.X - A.DoorWidth) / 2
	glass(
		"GlassFrontL",
		Vector3.new(side, S.Y, t),
		at(-(A.DoorWidth / 2 + side / 2), wallY, -S.Z / 2)
	)
	glass("GlassFrontR", Vector3.new(side, S.Y, t), at(A.DoorWidth / 2 + side / 2, wallY, -S.Z / 2))
	local lintelH = S.Y - A.DoorHeight
	glass(
		"GlassLintel",
		Vector3.new(A.DoorWidth, lintelH, t),
		at(0, 1.5 + A.DoorHeight + lintelH / 2, -S.Z / 2)
	)

	-- Рама: стойки по углам и обод сверху.
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			part({
				Name = "Corner",
				Size = Vector3.new(1.4, S.Y + 1, 1.4),
				CFrame = at(sx * S.X / 2, wallY, sz * S.Z / 2),
				Color = frameColor,
				Material = Enum.Material.Metal,
				Parent = model,
			})
		end
	end
	for _, sz in { -1, 1 } do
		part({
			Name = "Rim",
			Size = Vector3.new(S.X + 1.4, 1, 1.4),
			CFrame = at(0, 1.5 + S.Y, sz * S.Z / 2),
			Color = frameColor,
			Material = Enum.Material.Metal,
			Parent = model,
		})
	end
	for _, sx in { -1, 1 } do
		part({
			Name = "Rim",
			Size = Vector3.new(1.4, 1, S.Z),
			CFrame = at(sx * S.X / 2, 1.5 + S.Y, 0),
			Color = frameColor,
			Material = Enum.Material.Metal,
			Parent = model,
		})
	end
	-- Светящаяся рамка входа.
	for _, sx in { -1, 1 } do
		part({
			Name = "DoorTrim",
			Size = Vector3.new(0.5, A.DoorHeight, 0.8),
			CFrame = at(sx * A.DoorWidth / 2, 1.5 + A.DoorHeight / 2, -S.Z / 2),
			Color = rgb(90, 220, 255),
			Material = Enum.Material.Neon,
			Parent = model,
		})
	end
	part({
		Name = "DoorTrim",
		Size = Vector3.new(A.DoorWidth + 0.5, 0.5, 0.8),
		CFrame = at(0, 1.5 + A.DoorHeight, -S.Z / 2),
		Color = rgb(90, 220, 255),
		Material = Enum.Material.Neon,
		Parent = model,
	})

	-- Силовое поле во входе: проходимое, вспышки при проходе рисует клиент (Controllers/DoorField).
	local field = part({
		Name = "DoorField",
		Size = Vector3.new(A.DoorWidth - 0.5, A.DoorHeight - 0.3, 0.2),
		CFrame = at(0, 1.5 + A.DoorHeight / 2, -S.Z / 2),
		Color = rgb(90, 220, 255),
		Material = Enum.Material.ForceField,
		Transparency = 0,
		CastShadow = false,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = model,
	})
	field:AddTag("AquariumDoorField")
	-- Рюкзак и аквариум рядом: включает у себя хозяин (Controllers/FishesUi).
	Kit.create("ProximityPrompt", {
		Name = "FishesPrompt",
		ActionText = "My Fish",
		ObjectText = "Aquarium",
		HoldDuration = 0,
		MaxActivationDistance = 13,
		RequiresLineOfSight = false,
		Enabled = false,
		Parent = field,
	})

	-- Вода внутри: снаружи аквариум выглядит наполненным, изнутри стенки воды не видны.
	part({
		Name = "Water",
		Size = Vector3.new(S.X - 1, S.Y - 3, S.Z - 1),
		CFrame = at(0, 1.9 + (S.Y - 3) / 2, 0),
		Color = rgb(40, 140, 220),
		Transparency = 0.8,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Parent = model,
	})

	dressAquarium(model, at)

	-- Дно: камни, кораллы и водоросли.
	local decor = { rgb(255, 120, 140), rgb(255, 170, 90), rgb(150, 110, 220), rgb(120, 125, 135) }
	for k = 1, if Skins.has("coral_branch") then 0 else 5 do
		local angle = k * 1.3
		ball(
			{
				Name = "Coral",
				Color = decor[k % #decor + 1],
				Material = Enum.Material.SmoothPlastic,
				CanCollide = false,
				Parent = model,
			},
			(at(math.cos(angle) * (S.X / 2 - 4), 2.4, math.sin(angle) * (S.Z / 2 - 4) + 2)).Position,
			2 + (k % 3)
		)
		part({
			Name = "Seaweed",
			Size = Vector3.new(0.4, 6 + k, 0.4),
			CFrame = at(
				math.sin(angle * 2) * (S.X / 2 - 3),
				1.9 + (6 + k) / 2,
				math.cos(angle * 2) * (S.Z / 2 - 3)
			),
			Color = rgb(60, 170, 90),
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			Parent = model,
		})
	end
	local bubbles = part({
		Name = "Bubbles",
		Size = Vector3.new(S.X - 4, 0.2, S.Z - 4),
		CFrame = at(0, 2, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})
	Kit.create("ParticleEmitter", {
		Texture = SPARKLE,
		Color = ColorSequence.new(rgb(220, 245, 255)),
		LightEmission = 0.5,
		Rate = 10,
		Lifetime = NumberRange.new(5, 8),
		Speed = NumberRange.new(3, 6),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(5, 5),
		Size = NumberSequence.new(0.35),
		Parent = bubbles,
	})
	Kit.create("PointLight", {
		Color = rgb(120, 200, 255),
		Range = 30,
		Brightness = 0.8,
		Shadows = false,
		Parent = bubbles,
	})

	-- Зона «внутри»: по ней сервер надевает костюм и показывает табло.
	local inside = part({
		Name = "Inside",
		Size = Vector3.new(S.X - 2, S.Y - 3, S.Z - 2),
		CFrame = at(0, 1.9 + (S.Y - 3) / 2, 0),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		Parent = model,
	})
	inside:SetAttribute("Aquarium", index)
	CollectionService:AddTag(inside, "AquariumInside") -- лучи и блики рисует Controllers/AquariumFx

	-- Прозрачная табличка на стекле над входом: доход в секунду. Чей аквариум, видно и так.
	local plate = part({
		Name = "IncomeSign",
		Size = Vector3.new(15, 3.7, 0.2),
		CFrame = at(0, 1.5 + S.Y - 2.9, -S.Z / 2 - 0.75),
		Color = rgb(18, 34, 78),
		Material = Enum.Material.SmoothPlastic,
		Transparency = 0.45,
		CanCollide = false,
		CastShadow = false,
		Parent = model,
	})
	local sign = Kit.surfaceText(plate, Enum.NormalId.Front, "+$0/s")
	Kit.inked(sign, 5)
	sign.AnchorPoint = Vector2.new(0.5, 0.5)
	sign.Position = UDim2.fromScale(0.56, 0.5)
	sign.Size = UDim2.fromScale(0.72, 0.74)
	sign.TextColor3 = rgb(126, 255, 128)
	local coin = Kit.create("ImageLabel", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.fromScale(0.03, 0.5),
		Size = UDim2.fromScale(0.21, 0.84),
		BackgroundTransparency = 1,
		Image = "rbxassetid://119303969434934", -- монета из атласа значков (client/Ui)
		ImageRectSize = Vector2.new(256, 256),
		ScaleType = Enum.ScaleType.Fit,
		Parent = sign.Parent,
	})
	sign:GetPropertyChangedSignal("Text"):Connect(function()
		coin.Visible = sign.Text ~= "FREE"
	end)
	Kit.create("UICorner", { CornerRadius = UDim.new(0.3, 0), Parent = sign.Parent })

	-- Стойка для лайков слева от входа: гость ставит сердце (Systems/Likes, Controllers/LikesFx).
	local likeAt = at(-A.LikeSide, 0, -S.Z / 2 - A.LikeAhead)
	part({
		Name = "LikeSpot",
		Size = Vector3.new(2.4, 4, 2.4),
		CFrame = likeAt * CFrame.new(0, 2, 0),
		Transparency = 1,
		CastShadow = false,
		Parent = model,
	})
	local stand = Skins.place("like_stand", likeAt, model)
	if stand then
		Kit.paint(stand, {
			Stone = { rgb(214, 206, 192), Enum.Material.Limestone },
			Post = { rgb(168, 112, 66), Enum.Material.Wood },
			Rope = { rgb(226, 200, 150), Enum.Material.Fabric },
			Frame = { rgb(128, 84, 50), Enum.Material.Wood },
			Plate = { rgb(255, 244, 214), Enum.Material.SmoothPlastic },
			Heart = { rgb(150, 156, 168), Enum.Material.SmoothPlastic },
		})
	end

	-- Место тренировки «Вытащи со дна»: сервер (Systems/Training) ставит на землю ведро
	-- и рисует вокруг белый круг. Зашёл в круг — тренировка началась.
	local training = part({
		Name = "TrainingSpot",
		Size = Vector3.new(1, 0.2, 1),
		CFrame = at(A.TrainSide, 0, -S.Z / 2 - A.TrainAhead),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = model,
	})
	training:SetAttribute("Aquarium", index)

	model.PrimaryPart = model:FindFirstChild("Base") :: BasePart
	return {
		index = index,
		model = model,
		inside = inside,
		sign = sign,
		training = training,
		spawn = CFrame.lookAt(
			at(0, 4, -S.Z / 2 - A.ReturnAhead).Position,
			center + Vector3.new(0, 4, 0)
		),
	}
end

return Aquariums
