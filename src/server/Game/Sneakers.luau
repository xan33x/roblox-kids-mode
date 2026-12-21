--!strict
-- Кроссовки на ногах персонажа: видимый уровень прокачки скорости.
-- Цвет растёт с уровнем, у подошвы неоновая полоска, с 6-го уровня за ногами
-- тянется светящийся след. Детали без столкновений и без массы, приварены к ступням,
-- поэтому персонаж ходит как раньше. Сервер создаёт их, все игроки видят.

local Sneakers = {}

local TAG = "Sneaker"

-- Цвет по уровню: 1–2 белый, 3–4 голубой, 5–6 зелёный, 7–8 фиолетовый, 9–10 золотой.
local COLORS = {
	Color3.fromRGB(245, 245, 250),
	Color3.fromRGB(110, 190, 255),
	Color3.fromRGB(90, 230, 130),
	Color3.fromRGB(180, 110, 255),
	Color3.fromRGB(255, 205, 60),
}
local TRAIL_FROM_LEVEL = 6

local function colorFor(level: number): Color3
	return COLORS[math.clamp(math.ceil(level / 2), 1, #COLORS)]
end

-- Ступни R15 или ноги R6 (тогда кроссовок — нижняя часть ноги).
local function feet(character: Model): { BasePart }
	local list: { BasePart } = {}
	for _, name in { "LeftFoot", "RightFoot" } do
		local part = character:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			table.insert(list, part)
		end
	end
	if #list == 0 then
		for _, name in { "Left Leg", "Right Leg" } do
			local part = character:FindFirstChild(name)
			if part and part:IsA("BasePart") then
				table.insert(list, part)
			end
		end
	end
	return list
end

local function weld(part: BasePart, to: BasePart, offset: CFrame)
	part.CFrame = to.CFrame * offset
	local w = Instance.new("WeldConstraint")
	w.Part0 = to
	w.Part1 = part
	w.Parent = part
end

local function piece(name: string, size: Vector3, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Size = size
	part.Color = color
	part.Material = material
	part.CanCollide = false
	part.CanTouch = false
	part.CanQuery = false
	part.Massless = true
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part:SetAttribute(TAG, true)
	return part
end

-- Снимает старые кроссовки и надевает кроссовки уровня level (0 — без кроссовок).
function Sneakers.apply(character: Model, level: number)
	for _, child in character:GetDescendants() do
		if child:GetAttribute(TAG) then
			child:Destroy()
		end
	end
	if level <= 0 then
		return
	end
	local color = colorFor(level)
	for _, foot in feet(character) do
		local isLeg = foot.Name:find("Leg") ~= nil
		-- У R6 кроссовок — нижняя четверть ноги, у R15 — вся ступня с запасом.
		local height = if isLeg then foot.Size.Y * 0.25 else foot.Size.Y * 1.15
		local size = Vector3.new(foot.Size.X * 1.12, height, foot.Size.Z * 1.2)
		local down = if isLeg then -(foot.Size.Y / 2 - height / 2) else 0
		local shoe = piece("Sneaker", size, color, Enum.Material.SmoothPlastic)
		weld(shoe, foot, CFrame.new(0, down, -foot.Size.Z * 0.08))
		shoe.Parent = foot

		local sole = piece(
			"SneakerSole",
			Vector3.new(size.X * 1.02, math.max(0.08, size.Y * 0.18), size.Z * 1.02),
			color:Lerp(Color3.new(1, 1, 1), 0.4),
			Enum.Material.Neon
		)
		weld(sole, shoe, CFrame.new(0, -size.Y / 2, 0))
		sole.Parent = shoe

		if level >= TRAIL_FROM_LEVEL then
			local a0 = Instance.new("Attachment")
			a0.Position = Vector3.new(0, 0, size.Z / 2)
			a0:SetAttribute(TAG, true)
			a0.Parent = sole
			local a1 = Instance.new("Attachment")
			a1.Position = Vector3.new(0, size.Y, size.Z / 2)
			a1:SetAttribute(TAG, true)
			a1.Parent = sole
			local trail = Instance.new("Trail")
			trail.Attachment0 = a0
			trail.Attachment1 = a1
			trail.Color = ColorSequence.new(color)
			trail.LightEmission = 1
			trail.Lifetime = 0.3
			trail.MinLength = 0.1
			trail.Transparency = NumberSequence.new(0.2, 1)
			trail.FaceCamera = true
			trail:SetAttribute(TAG, true)
			trail.Parent = sole
		end
	end
end

return Sneakers
