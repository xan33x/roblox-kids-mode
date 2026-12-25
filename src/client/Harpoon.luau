--!strict
-- Гарпун для боя с Кракеном (Controllers/KrakenFight): собран из деталей и есть только у клиента, у
-- каждого бойца в руке. Летит на верёвке, втыкается и возвращается. Остриё смотрит в −Z, ноль —
-- место хвата.

local Ui = require(script.Parent.Ui)

local Harpoon = {}

local M = Enum.Material
local ALONG = CFrame.Angles(0, math.pi / 2, 0) -- цилиндр лежит вдоль X, кладём его вдоль Z
Harpoon.Tip = 4.7 -- от хвата до острия

export type Harpoon = {
	model: Model,
	place: (at: CFrame) -> (),
	-- Насколько заряжен попаданиями: сердцевина светится и сыплет искрами.
	charge: (share: number, color: Color3) -> (),
	-- Верёвка от руки до хвоста; nil — убрать. slack — провисание, студов.
	rope: (from: Vector3?, slack: number) -> (),
	flying: (on: boolean) -> (),
	destroy: () -> (),
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local WOOD, ROPE = rgb(142, 88, 48), rgb(226, 200, 146)
local STEEL, GOLD, NAVY = rgb(206, 220, 236), rgb(232, 176, 58), rgb(38, 58, 116)

function Harpoon.build(): Harpoon
	local model = Instance.new("Model")
	model.Name = "Harpoon"
	local function add(
		class: string,
		name: string,
		size: Vector3,
		at: CFrame,
		color: Color3,
		material: Enum.Material
	): BasePart
		return Ui.new(class, {
			Name = name,
			Size = size,
			CFrame = at,
			Color = color,
			Material = material,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			TopSurface = Enum.SurfaceType.Smooth,
			BottomSurface = Enum.SurfaceType.Smooth,
			Parent = model,
		})
	end
	local function rod(name: string, z: number, long: number, d: number, color: Color3, m: any)
		local part = add(
			"Part",
			name,
			Vector3.new(long, d, d),
			CFrame.new(0, 0, z) * ALONG,
			color,
			m
		) :: Part
		part.Shape = Enum.PartType.Cylinder
	end
	local function ball(name: string, z: number, d: number, color: Color3, m: any): BasePart
		local part = add("Part", name, Vector3.one * d, CFrame.new(0, 0, z), color, m) :: Part
		part.Shape = Enum.PartType.Ball
		return part
	end
	-- Половина плоского наконечника: треугольник от оси вбок. turn — в какой плоскости лежит.
	local function blade(turn: number, wide: number, long: number, z: number, back: boolean)
		for _, side in { -1, 1 } do
			local flat = CFrame.Angles(0, 0, turn)
				* CFrame.new(side * wide / 2, 0, z)
				* (if back then CFrame.Angles(0, math.pi, 0) else CFrame.identity)
				* CFrame.Angles(0, 0, if (side > 0) ~= back then -math.pi / 2 else math.pi / 2)
			add("WedgePart", "Blade", Vector3.new(0.2, wide, long), flat, STEEL, M.Metal).Reflectance =
				0.12
		end
	end

	rod("Shaft", -0.35, 5, 0.36, WOOD, M.Wood)
	rod("Wrap", 0, 1.1, 0.46, ROPE, M.Fabric)
	for _, z in { 0.62, -0.62, 1.9 } do
		rod("Band", z, 0.16, 0.54, GOLD, M.Metal)
	end
	ball("Pommel", 2.25, 0.56, GOLD, M.Metal)
	rod("Neck", -2.75, 0.5, 0.62, NAVY, M.Metal)
	rod("Band", -2.45, 0.16, 0.74, GOLD, M.Metal)
	rod("Band", -3.25, 0.16, 0.66, GOLD, M.Metal)
	blade(0, 0.72, 1.5, -3.95, false)
	blade(math.pi / 2, 0.42, 1.25, -3.85, false)
	blade(0, 0.62, 0.55, -2.95, true) -- зазубрины назад: держат в шкуре
	local core = ball("Core", -2.85, 0.74, rgb(90, 230, 255), M.Neon)
	local light = Ui.new("PointLight", {
		Color = core.Color,
		Range = 9,
		Brightness = 0.6,
		Shadows = false,
		Parent = core,
	})
	local sparks = Ui.new("ParticleEmitter", {
		Texture = "rbxasset://textures/particles/sparkles_main.dds",
		LightEmission = 1,
		LightInfluence = 0,
		Rate = 0,
		Lifetime = NumberRange.new(0.25, 0.6),
		Speed = NumberRange.new(1, 4),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-200, 200),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 0.5),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Parent = core,
	})
	local left = Ui.new("Attachment", { Position = Vector3.new(-0.34, 0, 0), Parent = core })
	local right = Ui.new("Attachment", { Position = Vector3.new(0.34, 0, 0), Parent = core })
	local trail = Ui.new("Trail", {
		Attachment0 = left,
		Attachment1 = right,
		FaceCamera = true,
		Enabled = false,
		Lifetime = 0.22,
		LightEmission = 0.8,
		LightInfluence = 0,
		Transparency = NumberSequence.new(0.15, 1),
		WidthScale = NumberSequence.new(1, 0.1),
		Parent = core,
	})
	-- В полёте он вращается, и два тонких следа по бокам закручиваются спиралью.
	local spirals: { Trail } = {}
	for _, side in { -1, 1 } do
		table.insert(
			spirals,
			Ui.new("Trail", {
				Attachment0 = Ui.new(
					"Attachment",
					{ Position = Vector3.new(0.8 * side, 0, 0.8), Parent = core }
				),
				Attachment1 = Ui.new(
					"Attachment",
					{ Position = Vector3.new(1.15 * side, 0, 0.8), Parent = core }
				),
				FaceCamera = true,
				Enabled = false,
				Lifetime = 0.34,
				LightEmission = 1,
				LightInfluence = 0,
				Transparency = NumberSequence.new(0.1, 1),
				WidthScale = NumberSequence.new(1, 0),
				Parent = core,
			})
		)
	end
	-- Верёвка: от руки до хвоста гарпуна.
	local hand = Ui.new("Attachment", { Name = "HarpoonHand", Parent = workspace.Terrain })
	local tail = Ui.new("Attachment", { WorldPosition = Vector3.zero, Parent = core })
	tail.Position = Vector3.new(0, 0, 2.25 + 2.85)
	local rope = Ui.new("Beam", {
		Attachment0 = hand,
		Attachment1 = tail,
		Color = ColorSequence.new(ROPE),
		LightInfluence = 1,
		Width0 = 0.17,
		Width1 = 0.17,
		Segments = 14,
		FaceCamera = true,
		Enabled = false,
		Parent = core,
	})
	model.PrimaryPart = core
	-- Ноль модели — место хвата, а не сердцевина.
	core.PivotOffset = core.CFrame:Inverse()
	model.Parent = workspace

	return {
		model = model,
		place = function(at)
			model:PivotTo(at)
		end,
		charge = function(share, color)
			core.Color = color:Lerp(Color3.new(1, 1, 1), 0.25 + 0.3 * share)
			light.Color = color
			light.Brightness = 0.4 + 0.9 * share
			light.Range = 6 + 4 * share
			sparks.Rate = 34 * share
			sparks.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.4), color)
			trail.Color = ColorSequence.new(color:Lerp(Color3.new(1, 1, 1), 0.5), color)
			for _, spiral in spirals do
				spiral.Color = trail.Color
			end
		end,
		rope = function(from, slack)
			rope.Enabled = from ~= nil
			if from then
				hand.WorldPosition = from
				-- Концы смотрят вниз: чем больше провис, тем сильнее тянет середину к земле.
				hand.WorldAxis = -Vector3.yAxis
				tail.WorldAxis = Vector3.yAxis
				rope.CurveSize0, rope.CurveSize1 = slack, slack
			end
		end,
		flying = function(on)
			trail.Enabled = on
			for _, spiral in spirals do
				spiral.Enabled = on
			end
		end,
		destroy = function()
			hand:Destroy()
			model:Destroy()
		end,
	}
end

return Harpoon
