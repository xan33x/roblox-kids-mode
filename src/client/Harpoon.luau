--!strict
-- Гарпунное ружьё для боя с Кракеном (Controllers/KrakenFight): собрано из деталей и есть только у
-- клиента, у каждого бойца в руках (стойка — client/GunPose). Ружьё и гарпун — две модели: гарпун
-- лежит в стволе, вылетает на верёвке, втыкается и возвращается. Ствол и остриё смотрят в −Z; ноль
-- ружья — рукоять, ноль гарпуна — середина древка.

local Ui = require(script.Parent.Ui)

local Harpoon = {}

local M = Enum.Material
local ALONG = CFrame.Angles(0, math.pi / 2, 0) -- цилиндр лежит вдоль X, кладём его вдоль Z
Harpoon.Tip = 2.95 -- от нуля гарпуна до острия
Harpoon.Core = CFrame.new(0, 0, -1.95) -- светящаяся сердцевина
Harpoon.Load = CFrame.new(0, 0.38, -1.75) -- где гарпун лежит в ружье
Harpoon.Muzzle = Vector3.new(0, 0.38, -2.9)
-- Хваты: рукоять, цевьё, затвор и на сколько он отводится.
Harpoon.Grip = Vector3.new(0, -0.3, 0.1)
Harpoon.Fore = Vector3.new(0, -0.22, -1.15)
Harpoon.Handle = Vector3.new(-0.32, 0.4, -0.75)
Harpoon.Pull = 0.7

export type Harpoon = {
	model: Model, -- ружьё и гарпун вместе
	-- Ружьё в руках; bolt — насколько отведён затвор, 0…1.
	hold: (at: CFrame, bolt: number) -> (),
	-- Из-за спины ружьё достают уменьшенным: там оно короче, чем в руках.
	scale: (k: number) -> (),
	-- Гарпун.
	place: (at: CFrame) -> (),
	-- Насколько заряжен попаданиями: сердцевина светится и сыплет искрами, на ружье горят деления.
	charge: (share: number, color: Color3) -> (),
	-- Верёвка от ружья до хвоста гарпуна; nil — убрать. slack — провисание, студов.
	rope: (from: Vector3?, slack: number) -> (),
	flying: (on: boolean) -> (),
	-- Луч прицела до точки to; nil — погасить.
	laser: (to: Vector3?, color: Color3) -> (),
	destroy: () -> (),
}

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local ROPE, STEEL = rgb(255, 176, 60), rgb(206, 220, 236)
local GRAPHITE, COAL, PLATE = rgb(52, 60, 78), rgb(26, 30, 40), rgb(236, 240, 246)
local ORANGE, CYAN = rgb(255, 122, 34), rgb(90, 230, 255)

type Kit = {
	model: Model,
	add: (string, string, Vector3, CFrame, Color3, Enum.Material) -> BasePart,
	-- Цилиндр вдоль ствола: середина, длина, толщина.
	rod: (string, Vector3, number, number, Color3, Enum.Material) -> BasePart,
	ball: (string, Vector3, number, Color3, Enum.Material) -> BasePart,
	block: (string, Vector3, Vector3, Color3, Enum.Material?) -> BasePart,
}

local function kit(name: string, parent: Instance): Kit
	local model = Ui.new("Model", { Name = name, Parent = parent })
	local function add(
		class: string,
		part: string,
		size: Vector3,
		at: CFrame,
		color: Color3,
		material: Enum.Material
	): BasePart
		return Ui.new(class, {
			Name = part,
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
	local function round(shape: Enum.PartType, part: BasePart): BasePart
		(part :: Part).Shape = shape
		return part
	end
	return {
		model = model,
		add = add,
		rod = function(part, at, long, d, color, material)
			local size = Vector3.new(long, d, d)
			return round(
				Enum.PartType.Cylinder,
				add("Part", part, size, CFrame.new(at) * ALONG, color, material)
			)
		end,
		ball = function(part, at, d, color, material)
			return round(
				Enum.PartType.Ball,
				add("Part", part, Vector3.one * d, CFrame.new(at), color, material)
			)
		end,
		block = function(part, size, at, color, material)
			return add("Part", part, size, CFrame.new(at), color, material or M.SmoothPlastic)
		end,
	}
end

-- Ружьё: короткий корпус, ствол с кольцом, баллон-приклад, прицел, катушка с верёвкой.
local function buildGun(parent: Instance): (Model, { BasePart }, BasePart, BasePart)
	local g = kit("Gun", parent)
	local V = Vector3.new
	local body = g.block("Body", V(0.46, 0.5, 1.9), V(0, 0.14, -0.4), GRAPHITE)
	g.block("Plate", V(0.54, 0.26, 1.2), V(0, 0.2, -0.35), PLATE)
	g.block("Stripe", V(0.56, 0.09, 1.3), V(0, 0.02, -0.4), ORANGE)
	g.block("Rail", V(0.3, 0.2, 1.7), V(0, 0.08, -1.95), COAL)
	g.rod("Barrel", V(0, 0.38, -1.85), 1.9, 0.36, GRAPHITE, M.Metal)
	g.rod("Ring", V(0, 0.38, -1.35), 0.14, 0.5, ORANGE, M.SmoothPlastic)
	g.rod("Muzzle", V(0, 0.38, -2.75), 0.34, 0.58, COAL, M.Metal)
	local glow = g.rod("Glow", V(0, 0.38, -2.56), 0.1, 0.62, CYAN, M.Neon)
	-- Крылья у дула: силуэт читается издалека.
	for _, side in { -1, 1 } do
		local wing = CFrame.new(side * 0.42, 0.36, -2.15)
			* CFrame.Angles(0, 0, side * -math.pi / 2)
			* CFrame.Angles(0, math.pi, 0)
		g.add("WedgePart", "Wing", V(0.12, 0.44, 0.9), wing, ORANGE, M.SmoothPlastic)
	end
	-- Рукоять, скоба, цевьё.
	local function tilted(name: string, size: Vector3, at: Vector3, tilt: number, color: Color3)
		g.add(
			"Part",
			name,
			size,
			CFrame.new(at) * CFrame.Angles(tilt, 0, 0),
			color,
			M.SmoothPlastic
		)
	end
	tilted("Grip", V(0.28, 0.72, 0.36), V(0, -0.36, 0.14), 0.28, COAL)
	tilted("Guard", V(0.1, 0.08, 0.46), V(0, -0.36, -0.3), 0, COAL)
	tilted("Fore", V(0.34, 0.34, 0.8), V(0, -0.12, -1.2), 0, ORANGE)
	tilted("Fore", V(0.26, 0.42, 0.28), V(0, -0.42, -1.2), 0.15, COAL)
	-- Баллон со сжатым воздухом и упор в плечо.
	g.rod("Tank", V(0, 0.16, 0.95), 0.95, 0.5, ORANGE, M.SmoothPlastic)
	g.rod("Band", V(0, 0.16, 0.75), 0.12, 0.54, COAL, M.SmoothPlastic)
	g.ball("Cap", V(0, 0.16, 1.4), 0.5, PLATE, M.SmoothPlastic)
	g.block("Butt", V(0.34, 0.82, 0.22), V(0, -0.02, 1.52), COAL)
	-- Прицел: труба с двумя линзами.
	g.block("Mount", V(0.16, 0.24, 0.4), V(0, 0.52, -0.2), COAL)
	g.rod("Scope", V(0, 0.78, -0.2), 0.95, 0.32, GRAPHITE, M.SmoothPlastic)
	g.rod("Scope", V(0, 0.78, -0.62), 0.2, 0.42, COAL, M.SmoothPlastic)
	local lens = g.rod("Lens", V(0, 0.78, -0.73), 0.04, 0.34, CYAN, M.Neon)
	g.rod("Lens", V(0, 0.78, 0.29), 0.04, 0.26, CYAN, M.Neon)
	-- Катушка с верёвкой на правом боку.
	local side = CFrame.new(0.42, 0.02, -0.55)
	local reel = g.add("Part", "Reel", V(0.26, 0.7, 0.7), side, ROPE, M.Fabric) :: Part
	reel.Shape = Enum.PartType.Cylinder
	local hub = g.add("Part", "Hub", V(0.32, 0.34, 0.34), side, COAL, M.Metal) :: Part
	hub.Shape = Enum.PartType.Cylinder
	-- Затвор на левом боку: его и передёргивает левая рука.
	local handle = g.block("Handle", V(0.36, 0.16, 0.2), Harpoon.Handle, STEEL, M.Metal)
	-- Деления заряда.
	local cells = {}
	for i = 1, 4 do
		cells[i] = g.block(
			"Cell",
			V(0.6, 0.12, 0.17),
			V(0, 0.22, 0.12 - 0.25 * (i - 1)),
			rgb(28, 44, 58),
			M.Neon
		)
	end
	table.insert(cells, glow)
	g.model.PrimaryPart = body
	body.PivotOffset = body.CFrame:Inverse()
	return g.model, cells, handle, lens
end

-- Сам гарпун: древко, наконечник, оперение, сердцевина.
local function buildSpear(parent: Instance): (Kit, BasePart)
	local s = kit("Spear", parent)
	-- Половина плоского наконечника: треугольник от оси вбок. turn — в какой плоскости лежит.
	local function blade(turn: number, wide: number, long: number, z: number, back: boolean)
		for _, side in { -1, 1 } do
			local flat = CFrame.Angles(0, 0, turn)
				* CFrame.new(side * wide / 2, 0, z)
				* (if back then CFrame.Angles(0, math.pi, 0) else CFrame.identity)
				* CFrame.Angles(0, 0, if (side > 0) ~= back then -math.pi / 2 else math.pi / 2)
			local part =
				s.add("WedgePart", "Blade", Vector3.new(0.16, wide, long), flat, STEEL, M.Metal)
			part.Reflectance = 0.12
		end
	end
	s.rod("Shaft", Vector3.new(0, 0, -0.25), 3.1, 0.2, STEEL, M.Metal)
	s.rod("Collar", Vector3.new(0, 0, -1.6), 0.26, 0.4, ORANGE, M.SmoothPlastic)
	blade(0, 0.52, 1.05, -2.42, false)
	blade(math.pi / 2, 0.32, 0.9, -2.36, false)
	blade(0, 0.5, 0.42, -1.72, true) -- зазубрины назад: держат в шкуре
	-- Оперение на хвосте.
	for i = 0, 1 do
		local turn = CFrame.Angles(0, 0, i * math.pi / 2)
		local size = Vector3.new(0.72, 0.05, 0.5)
		s.add("Part", "Fin", size, turn * CFrame.new(0, 0, 1.1), ORANGE, M.SmoothPlastic)
	end
	local core = s.ball("Core", Harpoon.Core.Position, 0.52, CYAN, M.Neon)
	s.model.PrimaryPart = core
	-- Ноль гарпуна — середина древка, а не сердцевина.
	core.PivotOffset = core.CFrame:Inverse()
	return s, core
end

-- Ружьё с гарпуном в стволе для спины (client/BackGear): просто модель, ноль — рукоять.
function Harpoon.display(): Model
	local model = Ui.new("Model", { Name = "Harpoon" })
	local gun, cells, _, lens = buildGun(model)
	local s, core = buildSpear(model)
	s.model:PivotTo(Harpoon.Load)
	-- Не заряжено: огоньки едва тлеют.
	for _, part in cells do
		part.Material, part.Color = M.SmoothPlastic, rgb(40, 84, 100)
	end
	core.Material, core.Color = M.SmoothPlastic, rgb(70, 150, 170)
	lens.Material = M.SmoothPlastic
	model.PrimaryPart = gun.PrimaryPart
	return model
end

function Harpoon.build(): Harpoon
	local model = Ui.new("Model", { Name = "Harpoon" })
	local gun, cells, handle, lens = buildGun(model)
	local s, core = buildSpear(model)
	local spear = s.model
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
	local left = Ui.new("Attachment", { Position = Vector3.new(-0.3, 0, 0), Parent = core })
	local right = Ui.new("Attachment", { Position = Vector3.new(0.3, 0, 0), Parent = core })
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
	-- Верёвка: от ружья до хвоста гарпуна.
	local hand = Ui.new("Attachment", { Name = "HarpoonHand", Parent = workspace.Terrain })
	local tail = Ui.new("Attachment", { WorldPosition = Vector3.zero, Parent = core })
	tail.Position = Vector3.new(0, 0, 1.3 - Harpoon.Core.Z)
	local rope = Ui.new("Beam", {
		Attachment0 = hand,
		Attachment1 = tail,
		Color = ColorSequence.new(ROPE),
		LightInfluence = 1,
		Width0 = 0.15,
		Width1 = 0.15,
		Segments = 14,
		FaceCamera = true,
		Enabled = false,
		Parent = core,
	})
	local size = 1
	-- Луч прицела и точка на цели.
	local mark = Ui.new("Attachment", { Name = "HarpoonMark", Parent = workspace.Terrain })
	local sight = Ui.new("Beam", {
		Attachment0 = Ui.new("Attachment", { Parent = lens }),
		Attachment1 = mark,
		Width0 = 0.05,
		Width1 = 0.12,
		Segments = 1,
		FaceCamera = true,
		LightEmission = 1,
		LightInfluence = 0,
		Transparency = NumberSequence.new(0.75, 0.35),
		Enabled = false,
		Parent = lens,
	})
	local dot = s.ball("Dot", Vector3.zero, 0.5, CYAN, M.Neon)
	dot.Name = "HarpoonDot"
	dot.CastShadow = false
	dot.Transparency = 1
	dot.Parent = model
	model.Parent = workspace

	return {
		model = model,
		hold = function(at, bolt)
			gun:PivotTo(at)
			local back = Harpoon.Handle + Vector3.new(0, 0, Harpoon.Pull * bolt)
			handle.CFrame = at * CFrame.new(back * size)
		end,
		scale = function(k)
			if k ~= size then
				size = k
				gun:ScaleTo(k)
				spear:ScaleTo(k)
			end
		end,
		place = function(at)
			spear:PivotTo(at)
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
			for i, cell in cells do
				local lit = i > 4 or share * 4 > i - 0.6
				cell.Color = if lit then core.Color else rgb(28, 44, 58)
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
		laser = function(to, color)
			sight.Enabled = to ~= nil
			dot.Transparency = if to then 0.15 else 1
			if to then
				mark.WorldPosition = to
				dot.Position = to
				dot.Color = color
				sight.Color = ColorSequence.new(color)
			end
		end,
		destroy = function()
			hand:Destroy()
			mark:Destroy()
			model:Destroy()
		end,
	}
end

return Harpoon
