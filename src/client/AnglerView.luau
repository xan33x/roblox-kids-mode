--!strict
-- Окошко в углу, пока яйцо поднимается сквозь биомы (client/ClimbScene): видно, как рыбак на пирсе
-- упирается и тянет. Внутри копия двойника (Controllers/Cast): каждый кадр её детали встают туда же,
-- где детали двойника, поэтому поза и изгиб удочки в точности те же.

local TweenService = game:GetService("TweenService")

local Ui = require(script.Parent.Ui)

local AnglerView = {}

export type View = {
	show: () -> (),
	hide: () -> (),
	-- tip — кончик удочки, water — где леска уходит в воду, power — сила рывка 0…1.
	step: (dt: number, tip: Vector3, water: Vector3, power: number) -> (),
	destroy: () -> (),
}

local SIZE = Vector2.new(320, 236)

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local function part(props: { [string]: any }): BasePart
	props.Anchored = true
	props.CanCollide = false
	props.CanQuery = false
	props.CanTouch = false
	props.CastShadow = false
	return Ui.new("Part", props)
end

-- double — двойник, stand — где он стоит (лицом к +Z), sea — уровень воды, night — темно ли на берегу.
function AnglerView.new(
	gui: ScreenGui,
	double: Model,
	stand: Vector3,
	sea: number,
	night: boolean
): View
	local holder = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0, 1),
		Position = UDim2.new(0, 20, 0.91, -14),
		Size = UDim2.fromOffset(SIZE.X, SIZE.Y),
		BackgroundTransparency = 1,
		Visible = false,
		ZIndex = 5,
		Parent = gui,
	})
	Ui.scaled(holder)
	local card = Ui.new("CanvasGroup", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.WHITE,
		ZIndex = 5,
		Parent = holder,
	})
	Ui.corner(card, 18)
	local pop = Ui.new("UIScale", { Parent = card })
	Ui.new("UIGradient", {
		Rotation = 90,
		Color = if night
			then ColorSequence.new(rgb(24, 30, 78), rgb(58, 76, 140))
			else ColorSequence.new(rgb(40, 126, 214), rgb(150, 212, 250)),
		Parent = card,
	})
	local port = Ui.new("ViewportFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Ambient = if night then rgb(120, 130, 190) else rgb(196, 196, 202),
		LightColor = if night then rgb(170, 186, 255) else rgb(255, 244, 222),
		LightDirection = Vector3.new(0.7, -1, -0.5), -- со стороны камеры: лицо и руки светлые
		ZIndex = 5,
		Parent = card,
	})
	-- Рамка поверх: у CanvasGroup обводка обрезалась бы.
	local rim = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		ZIndex = 6,
		Parent = holder,
	})
	Ui.corner(rim, 18)
	local edge = Ui.new("UIStroke", {
		Color = rgb(12, 16, 22),
		Thickness = 5,
		Parent = rim,
	})
	local rimPop = Ui.new("UIScale", { Parent = rim })

	local stage = Ui.new("Model", { Name = "Angler", Parent = port })
	-- Край пирса и море под ним: пара деталей, остальное закрывает небо.
	for i = 0, 5 do
		part({
			Name = "Plank",
			Size = Vector3.new(22, 0.5, 1.5),
			Position = stand + Vector3.new(0, -0.25, 1 - i * 1.56),
			Color = rgb(168, 118, 76):Lerp(rgb(120, 80, 52), (i % 3) * 0.28),
			Material = Enum.Material.Wood,
			Parent = stage,
		})
	end
	part({
		Name = "Edge",
		Size = Vector3.new(22, 1.1, 0.5),
		Position = stand + Vector3.new(0, -0.5, 1.9),
		Color = rgb(222, 60, 58),
		Material = Enum.Material.SmoothPlastic,
		Parent = stage,
	})
	part({
		Name = "Sea",
		Size = Vector3.new(240, 0.2, 160),
		Position = Vector3.new(stand.X, sea, stand.Z + 60),
		Color = if night then rgb(26, 62, 116) else rgb(34, 150, 206),
		Material = Enum.Material.SmoothPlastic,
		Parent = stage,
	})
	local line = part({
		Name = "Line",
		Size = Vector3.new(0.07, 0.07, 1),
		Color = Ui.WHITE,
		Material = Enum.Material.Neon,
		Parent = stage,
	})
	local rings: { BasePart } = {}
	for i = 1, 3 do
		rings[i] = part({
			Name = "Foam",
			Shape = Enum.PartType.Cylinder,
			Size = Vector3.new(0.06, 1, 1),
			Color = Ui.WHITE,
			Material = Enum.Material.Neon,
			Parent = stage,
		})
	end

	-- Копия двойника; какая деталь чья, помним по номеру.
	local source: { [number]: BasePart } = {}
	for i, inst in double:GetDescendants() do
		if inst:IsA("BasePart") then
			source[i] = inst
			inst:SetAttribute("Twin", i)
		end
	end
	local copy = double:Clone()
	local pairs_: { { from: BasePart, to: BasePart } } = {}
	local twin = copy:GetDescendants()
	for _, inst in twin do
		if inst:IsA("BasePart") then
			inst.Anchored = true
			local from = source[tonumber(inst:GetAttribute("Twin")) or 0]
			if from and inst.Transparency < 1 then
				table.insert(pairs_, { from = from, to = inst })
			end
		end
	end
	for _, inst in twin do
		if
			inst:IsA("JointInstance")
			or inst:IsA("WeldConstraint")
			or inst:IsA("Constraint")
			or inst:IsA("ParticleEmitter")
			or inst:IsA("Light")
			or inst:IsA("Trail")
			or inst:IsA("Beam")
		then
			inst:Destroy()
		end
	end
	copy.Parent = stage

	local camera = Ui.new("Camera", { FieldOfView = 37, Parent = port })
	port.CurrentCamera = camera
	local focus = stand + Vector3.new(0, 3.3, 1.5)
	local eye = stand + Vector3.new(-13.4, 4.6, 5.4)
	local jolt, age = 0, 0
	local shown = false

	local function place()
		for _, one in pairs_ do
			one.to.CFrame = one.from.CFrame
		end
	end

	return {
		show = function()
			shown = true
			place()
			holder.Visible = true
			for _, scale in { pop, rimPop } do
				scale.Scale = 0.2
				TweenService
					:Create(scale, TweenInfo.new(0.35, Enum.EasingStyle.Back), { Scale = 1 })
					:Play()
			end
		end,
		hide = function()
			shown = false
			holder.Visible = false
		end,
		step = function(dt: number, tip: Vector3, water: Vector3, power: number)
			if not shown then
				return
			end
			age += dt
			jolt = math.max(jolt * math.exp(-7 * dt), power)
			place()
			local along = water - tip
			line.Size = Vector3.new(0.07, 0.07, along.Magnitude)
			line.CFrame = CFrame.lookAt(tip:Lerp(water, 0.5), water)
			for i, ring in rings do
				local u = (age * 0.8 + i / 3) % 1
				local wide = 0.6 + 3.4 * u * (1 + 0.5 * jolt)
				ring.Size = Vector3.new(0.06, wide, wide)
				ring.CFrame = CFrame.new(water.X, sea + 0.12 + i * 0.01, water.Z)
					* CFrame.Angles(0, 0, math.pi / 2)
				ring.Transparency = 0.25 + 0.75 * u
			end
			local shake = Vector3.new(math.noise(age * 24, 2), math.noise(age * 24, 9), 0)
				* jolt
				* 0.35
			camera.CFrame = CFrame.lookAt(eye - (eye - focus) * 0.08 * jolt + shake, focus)
			edge.Color = rgb(12, 16, 22):Lerp(Ui.ACCENT, math.clamp(jolt, 0, 1) * 0.8)
		end,
		destroy = function()
			holder:Destroy()
		end,
	}
end

return AnglerView
