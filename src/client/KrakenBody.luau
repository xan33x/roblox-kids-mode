--!strict
-- Тело Кракена на клиенте: шесть рук на костях, голова и глаза с веками. Модуль только ставит их
-- в позу; когда и в какую — решает Controllers/Kraken.
--
-- Рука — сетка со скелетом kraken_tentacle (art/harbor/kraken.py): 23 кости Arm1…Arm23 и три в
-- завитке Tip1…Tip3. Управляем двенадцатью звеньями, а кости ставим на плавную кривую через них:
-- поэтому рука гнётся дугой, без колен. Позу задаёт цепочка углов от основания: theta — изгиб к присоскам (минус) или от них, psi — куда
-- повёрнут этот изгиб, phi — качание вбок. Из неё получаются место и поворот каждой кости.
-- Снаружи поверх позы работают пружины (follow): звенья догоняют её от основания к кончику, поэтому
-- рука хлещет, тянется и дрожит, а не поворачивается целиком. flow — сколько в ней живого движения:
-- волны разной длины бегут от самого основания. Голову рука обтекает (around), а не протыкает.
-- Две головы: под стеклом прежняя kraken_head, снаружи — kraken_titan с мимикой (client/KrakenHead).
-- Шипы — три уменьшенные руки, которые в бою пробивают землю.

local ContentProvider = game:GetService("ContentProvider")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local KrakenHead = require(script.Parent.KrakenHead)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Ui = require(script.Parent.Ui)

local KrakenBody = {}

local TOP = Config.Harbor.LandHeight + 0.35
local GLASS_BOTTOM = TOP - 0.85
local ARMS, LINKS = 6, 12
local LENGTH = 44 -- длина руки до завитка, как в kraken.py
local CALM, FURY = Color3.fromRGB(80, 240, 255), Color3.fromRGB(255, 96, 150)
local SHADOW = Color3.fromRGB(1, 4, 6) -- цвет тени в глубине
local EMBER = Color3.fromRGB(26, 20, 10) -- глаза в тени чуть теплее
local AMBER = Color3.fromRGB(224, 112, 22)
local HIDE = Color3.fromRGB(52, 34, 128) -- пока картинка кожи не доехала
local DROOP = 0.62 -- на сколько провисает звено, которое ещё не прилипло
local EYE = Vector3.new(4.1, 6.1, -3.4) -- где в голове правый глаз
KrakenBody.EyeRest = Vector3.new(0, 0.86, -0.5).Unit -- куда он смотрит в покое, в осях головы

KrakenBody.Arms = ARMS
KrakenBody.Links = LINKS
local SPIKES, SPIKE_SIZE = 3, 0.6

-- Поза: наклон основания, главный изгиб на отрезке from…to, поправка у конца, рябь, качание вбок,
-- turn — на сколько рука закручена спиралью, если лежит плашмя.
export type Pose = {
	lean: number,
	bend: number,
	from: number,
	to: number,
	tail: number,
	tip: number,
	wiggle: number,
	swirl: number,
	sway: number,
	turn: number,
}

-- Прилипание по звеньям: hold — 1 прижато к стеклу, 0 свободно; front — где рука коснулась стекла.
export type Grip = { hold: { number }, front: number }

-- Кость на кривой: в каком звене, на какой его доле; rest — её поворот в покое относительно места
-- на прямой руке.
type Joint = { bone: Bone, link: number, part: number, at: CFrame, rest: CFrame }

export type Arm = {
	index: number,
	bones: { Joint },
	tips: { Joint }, -- кости завитка: at — сдвиг от предыдущей
	flow: number, -- живое движение: 0 — только поза, 1 — вольно извивается
	root: CFrame, -- неподвижная часть скелета перед Arm1
	at: { CFrame }, -- посчитанные места костей в мире
	skin: { SurfaceAppearance },
	glow: BasePart?,
	drip: BasePart,
	drops: ParticleEmitter,
	shade: number, -- последний поставленный оттенок
	scale: number,
	-- Пружины: где звено на самом деле и куда летит. loose — первый кадр, догонять нечего.
	spots: { Vector3 },
	speeds: { Vector3 },
	curve: { Vector3 }, -- кривая через звенья: точки и направления (place)
	ways: { Vector3 },
	loose: boolean,
	ground: Ground?, -- земля под рукой в этом кадре: завиток тоже её не протыкает
	trail: Trail,
}

export type Ground = (x: number, z: number) -> number

export type Body = {
	model: Model,
	arms: { Arm },
	spikes: { Arm },
	titan: KrakenHead.Head?, -- голова с мимикой: только снаружи
	-- Тянется кончиком к точке; coil — на сколько последние звенья обвивают её, 0…1.
	reach: (arm: Arm, frame: CFrame, target: Vector3, coil: number) -> (),
	-- Пружины: звенья догоняют посчитанные места. taut — напряжена (точнее и быстрее), ground —
	-- высота земли в точке x, z (nil — сквозь землю можно, так лезут шипы): под землёй рука бывает
	-- только в люке. head — где голова: сквозь неё руки не проходят.
	follow: (arm: Arm, dt: number, taut: number, ground: Ground?, head: CFrame?) -> (),
	streak: (arm: Arm, on: boolean) -> (), -- светящийся след за кончиком
	bend: (
		arm: Arm,
		frame: CFrame,
		pose: Pose,
		now: number,
		lively: number,
		grip: Grip?
	) -> (number, number),
	place: (arm: Arm, shift: Vector3) -> (),
	wet: (arm: Arm, link: number?) -> (),
	head: (at: CFrame) -> (),
	eye: (
		side: number,
		head: CFrame,
		look: Vector3?,
		gape: number,
		bulge: number,
		titan: boolean?
	) -> Vector3,
	shade: (what: Arm | "head", clear: number) -> (),
	silhouette: (on: boolean) -> (),
	glow: (arm: Arm, now: number, fury: number, bright: number) -> (),
	light: (at: Vector3, bright: number) -> (),
	flash: (amount: number, color: Color3) -> (),
}

local function smooth(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

local function mix(a: number, b: number, t: number): number
	return a + (b - a) * t
end

-- Толщина руки на расстоянии s от основания (та же формула, что в модели).
local function thick(s: number): number
	return 0.07 + 2.05 * (1 - math.clamp(s / (LENGTH + 5), 0, 1)) ^ 1.05
end

function KrakenBody.blend(a: Pose, b: Pose, t: number): Pose
	return {
		lean = mix(a.lean, b.lean, t),
		bend = mix(a.bend, b.bend, t),
		from = mix(a.from, b.from, t),
		to = mix(a.to, b.to, t),
		tail = mix(a.tail, b.tail, t),
		tip = mix(a.tip, b.tip, t),
		wiggle = mix(a.wiggle, b.wiggle, t),
		swirl = mix(a.swirl, b.swirl, t),
		sway = mix(a.sway, b.sway, t),
		turn = mix(a.turn, b.turn, t),
	}
end

-- Делит руку на звенья: места начал костей вдоль неё.
local lens: { number }, heads: { number } = {}, {}
do
	local total = 0
	for i = 1, LINKS do
		lens[i] = 5 - 2.65 * (i - 1) / (LINKS - 1)
		total += lens[i]
	end
	local s = 0
	for i = 1, LINKS do
		lens[i] *= LENGTH / total
		heads[i] = s
		s += lens[i]
	end
end
KrakenBody.Heads = heads
KrakenBody.Lens = lens
KrakenBody.Length = LENGTH
KrakenBody.thick = thick

-- Скелет модели: кости по именам. Пустой список — модель пришла без костей.
local function skeleton(model: Model, frame: CFrame, scale: number): ({ Joint }, { Joint }, CFrame)
	local bones: { Joint }, tips: { Joint } = {}, {}
	local last = CFrame.identity
	for _, name in { "Arm", "Tip" } do
		for i = 1, 40 do
			local bone = model:FindFirstChild(name .. i, true)
			if not bone or not bone:IsA("Bone") then
				break
			end
			-- Место кости вдоль прямой руки; оси — модели, как у посчитанных звеньев.
			local place: Vector3 = frame:PointToObjectSpace(bone.WorldPosition)
			local spot = CFrame.new(place)
			local joint: Joint = {
				bone = bone,
				link = 1,
				part = 0,
				at = last:ToObjectSpace(spot),
				rest = (frame * spot):ToObjectSpace(bone.WorldCFrame),
			}
			last = spot
			if name == "Tip" then
				table.insert(tips, joint)
				continue
			end
			local s = spot.Y / scale
			for link = 1, LINKS do
				if s >= heads[link] - 0.05 then
					joint.link = link
					joint.part = math.clamp((s - heads[link]) / lens[link], 0, 1)
				end
			end
			if joint.part < 0.02 then
				joint.part = 0
			end
			table.insert(bones, joint)
		end
	end
	if #bones == 0 then
		return bones, tips, frame
	end
	local first = bones[1].bone
	return bones, tips, first.WorldCFrame * first.CFrame:Inverse()
end

-- Голова в бою: на каждой высоте — овал (полуширина, полуглубина, сдвиг назад), в осях головы.
-- С плавниками: они торчат в стороны на высоте 8…17.
local SKULL = {
	{ y = -14, x = 5, z = 5, back = 1 },
	{ y = -8, x = 8.4, z = 9.4, back = -0.4 },
	{ y = 4, x = 8.4, z = 8.4, back = -0.4 },
	{ y = 9, x = 10.4, z = 9.4, back = 0 },
	{ y = 15, x = 10, z = 8.4, back = 2.4 },
	{ y = 20, x = 5, z = 6.4, back = 6 },
	{ y = 25, x = 1.4, z = 2.6, back = 9 },
}
-- Точка внутри головы — на её поверхность, вбок. fat — толщина руки.
local function around(head: CFrame, at: Vector3, fat: number): Vector3
	local p = head:PointToObjectSpace(at)
	for i = 2, #SKULL do
		local low, high = SKULL[i - 1], SKULL[i]
		if p.Y >= low.y and p.Y < high.y then
			local t = (p.Y - low.y) / (high.y - low.y)
			local wide, deep = mix(low.x, high.x, t) + fat, mix(low.z, high.z, t) + fat
			local back = mix(low.back, high.back, t)
			local x, z = p.X / wide, (p.Z - back) / deep
			local r = math.sqrt(x * x + z * z)
			if r < 1 then
				local k = 1 / math.max(r, 0.05)
				return head * Vector3.new(p.X * k, p.Y, back + (p.Z - back) * k)
			end
			return at
		end
	end
	return at
end

-- Куда вытолкнуть точку руки, чтобы она не была в земле: вверх или, если ближе, внутрь люка.
-- fat — толщина руки. nil — уже на месте.
local HOLE = Config.Harbor.Kraken
local function clearOf(ground: Ground, at: Vector3, fat: number): Vector3?
	local deep = ground(at.X, at.Z) + fat * 0.85 - at.Y
	if deep <= 0 then
		return nil
	end
	local x, z = at.X - HOLE.X, at.Z - HOLE.Z
	local far = math.sqrt(x * x + z * z)
	local out = far - (HOLE.Radius + 0.4 - fat * 0.8)
	if out <= 0 then
		return nil
	elseif out < deep then
		return Vector3.new(-x / far, 0, -z / far) * out
	end
	return Vector3.new(0, deep, 0)
end

local function skins(model: Instance): { SurfaceAppearance }
	local list = {}
	for _, inst in model:GetDescendants() do
		if inst:IsA("SurfaceAppearance") then
			table.insert(list, inst)
			local part = inst.Parent
			if part and part:IsA("BasePart") then
				part.Color = HIDE
			end
		end
	end
	return list
end

function KrakenBody.build(): Body
	local whole = Instance.new("Model")
	whole.Name = "KrakenView"
	local start = CFrame.new(Config.Harbor.Kraken.X, TOP - 60, Config.Harbor.Kraken.Z)

	local function newArm(index: number, scale: number): Arm
		local model = Skins.place("kraken_tentacle", start, whole, scale)
		local bones: { Joint }, tips: { Joint }, root = {}, {}, start
		local shine: BasePart? = nil
		if model then
			bones, tips, root = skeleton(model, start, scale)
			for _, inst in model:GetDescendants() do
				if inst:IsA("MeshPart") and inst.Name:find("Glow") then
					local pattern = inst:FindFirstChildOfClass("SurfaceAppearance")
					if pattern then
						pattern:Destroy()
					end
					inst.Material = Enum.Material.Neon
					inst.Color = CALM
					inst.CastShadow = false
					shine = inst
				end
			end
		end
		local drip = Ui.new("Part", {
			Name = "Drip",
			Size = Vector3.new(1.6, 1, 1.6),
			Transparency = 1,
			Anchored = true,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Parent = whole,
		})
		local ends = {}
		for i = 1, 2 do
			ends[i] = Ui.new("Attachment", { Parent = drip })
		end
		return {
			index = index,
			bones = bones,
			tips = tips,
			flow = 0,
			root = root,
			at = table.create(LINKS, CFrame.identity),
			skin = if model then skins(model) else {},
			glow = shine,
			drip = drip,
			drops = Ui.new("ParticleEmitter", {
				Texture = "rbxasset://textures/particles/smoke_main.dds",
				Color = ColorSequence.new(
					Color3.fromRGB(236, 252, 255),
					Color3.fromRGB(130, 214, 240)
				),
				LightEmission = 0.35,
				Size = NumberSequence.new(0.5, 0.12),
				Transparency = NumberSequence.new(0.15, 1),
				Lifetime = NumberRange.new(0.7, 1.2),
				Speed = NumberRange.new(1, 2),
				Acceleration = Vector3.new(0, -60, 0),
				Rate = 10,
				Enabled = false,
				Parent = drip,
			}),
			shade = -1,
			scale = scale,
			spots = table.create(LINKS, Vector3.zero),
			speeds = table.create(LINKS, Vector3.zero),
			curve = table.create(LINKS + 1, Vector3.zero),
			ways = table.create(LINKS + 1, Vector3.yAxis),
			loose = true,
			trail = Ui.new("Trail", {
				Attachment0 = ends[1],
				Attachment1 = ends[2],
				Color = ColorSequence.new(Color3.fromRGB(190, 250, 255), CALM),
				Transparency = NumberSequence.new(0.35, 1),
				WidthScale = NumberSequence.new(1, 0.2),
				LightEmission = 0.8,
				LightInfluence = 0,
				Lifetime = 0.22,
				MinLength = 0.2,
				FaceCamera = false,
				Enabled = false,
				Parent = drip,
			}),
		}
	end
	local arms: { Arm }, spikes: { Arm } = {}, {}
	for index = 1, ARMS do
		arms[index] = newArm(index, 1)
	end
	for index = 1, SPIKES do
		spikes[index] = newArm(ARMS + index, SPIKE_SIZE)
	end
	local titan = KrakenHead.build(whole)

	-- Голова смотрит вверх и вперёд; глаза с веками вставлены в неё.
	local function limb(name: string): (((CFrame) -> ())?, Model?)
		local model = Skins.place(name, CFrame.identity, whole)
		if not model then
			return nil, nil
		end
		local pivot = model:GetPivot()
		return function(at: CFrame)
			model:PivotTo(at * pivot)
		end, model
	end
	local moveHead, headModel = limb("kraken_head")
	local headSkin = if headModel then skins(headModel) else {}
	local headShade = -1
	type Eye = { move: ((CFrame) -> ())?, lids: { (CFrame) -> () } }
	local eyes: { [number]: Eye } = {}
	local eyeSkin: { SurfaceAppearance } = {}
	for _, side in { -1, 1 } do
		local move, ball = limb("kraken_eye")
		local eye: Eye = { move = move, lids = {} }
		if ball then
			table.move(skins(ball), 1, 9, #eyeSkin + 1, eyeSkin)
			-- Картинка ещё не доехала — глаз янтарный, а не серый.
			for _, part in ball:GetDescendants() do
				if part:IsA("MeshPart") then
					part.Color = AMBER
				end
			end
		end
		for _ = 1, 2 do
			local lid, lidModel = limb("kraken_lid")
			if lid and lidModel then
				table.insert(eye.lids, lid)
				for _, skin in skins(lidModel) do
					table.insert(headSkin, skin)
				end
			end
		end
		eyes[side] = eye
	end
	local lamp = Ui.new("Part", {
		Name = "EyeLight",
		Size = Vector3.one * 0.2,
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = whole,
	})
	local shine = Ui.new("PointLight", {
		Color = Color3.fromRGB(255, 178, 70),
		Range = 13,
		Brightness = 0,
		Shadows = false,
		Parent = lamp,
	})
	local blaze = Ui.new("Highlight", {
		FillTransparency = 1,
		OutlineTransparency = 1,
		DepthMode = Enum.HighlightDepthMode.Occluded,
		Enabled = false,
		Adornee = whole,
		Parent = whole,
	})

	-- Тень в глубине: кожа без рисунка и бликов, одним тёмным цветом. Меняется раз за событие.
	type Look = {
		part: MeshPart,
		skin: SurfaceAppearance,
		material: Enum.Material,
		color: Color3,
		dark: Color3,
	}
	local looks: { Look } = {}
	local function remember(list: { SurfaceAppearance }, tone: Color3)
		for _, skin in list do
			local part = skin.Parent
			if part and part:IsA("MeshPart") then
				table.insert(looks, {
					part = part,
					skin = skin,
					material = part.Material,
					color = part.Color,
					dark = tone,
				})
			end
		end
	end
	remember(headSkin, SHADOW)
	remember(eyeSkin, EMBER)
	for _, arm in arms do
		remember(arm.skin, SHADOW)
	end
	local dark = false

	local body: Body = {
		model = whole,
		arms = arms,
		spikes = spikes,
		titan = titan,
		reach = function(arm: Arm, frame: CFrame, target: Vector3, coil: number)
			-- Первые звенья тянутся (FABRIK), последние обвивают цель кольцом.
			local wrap = math.floor(coil * 5 + 0.5)
			local last = LINKS - wrap
			local points = arm.spots -- начинаем с того, как рука лежит сейчас: изгиб не прыгает
			local spots: { Vector3 } = table.clone(points)
			spots[last + 1] = target
			local base = frame.Position
			for _ = 1, 4 do
				spots[last + 1] = target
				for i = last, 1, -1 do
					local off = spots[i] - spots[i + 1]
					-- Тянет середину вверх: рука нависает дугой, а не ползёт по земле.
					off += Vector3.new(0, 0.9, 0)
					spots[i] = spots[i + 1] + off.Unit * lens[i] * arm.scale
				end
				spots[1] = base
				for i = 1, last do
					local off = spots[i + 1] - spots[i]
					spots[i + 1] = spots[i] + off.Unit * lens[i] * arm.scale
				end
			end
			local far = spots[last + 1]
			local before = far - spots[last]
			local a = math.atan2(-before.Z, -before.X)
			local ring = 2.1 * math.min(1, 0.4 + 0.6 * arm.scale) -- тонкая рука обвивает туже
			for i = last + 1, LINKS + 1 do
				local k = i - last - 1
				a += if k > 0 then 1.35 else 0
				spots[i] = far:Lerp(target, coil)
					+ Vector3.new(math.cos(a) * ring, 0.75 * k - 1.2, math.sin(a) * ring) * coil
			end
			for i = 1, LINKS do
				local ahead = (spots[i + 1] - spots[i]).Unit
				local belly = if i > last - 1 then (target - spots[i]) else -frame.XVector
				belly -= ahead * belly:Dot(ahead)
				belly = if belly.Magnitude > 0.05 then belly.Unit else frame.ZVector
				arm.at[i] = CFrame.fromMatrix(spots[i], ahead:Cross(-belly), ahead, -belly)
			end
		end,
		follow = function(arm: Arm, dt: number, taut: number, ground: Ground?, head: CFrame?)
			local spots, speeds = arm.spots, arm.speeds
			arm.ground = ground
			if arm.loose or (spots[1] - arm.at[1].Position).Magnitude > 40 then
				arm.loose = false
				for i = 1, LINKS do
					spots[i], speeds[i] = arm.at[i].Position, Vector3.zero
				end
			end
			-- Вольная рука мягче: конец лениво догоняет основание. Напряжённая бьёт точно.
			local ease = 1 - 0.45 * math.min(1, arm.flow) * (1 - taut)
			local rest = math.min(dt, 0.2)
			while rest > 0 do
				local h = math.min(rest, 1 / 90)
				rest -= h
				for i = 1, LINKS do
					local soft = (i - 1) / (LINKS - 1)
					local stiff = mix(620, 105, soft ^ 0.7) * (1 + 3.2 * taut) * ease
					local drag = 2 * mix(0.55, 0.32 + 0.3 * taut, soft) * math.sqrt(stiff)
					speeds[i] += ((arm.at[i].Position - spots[i]) * stiff - speeds[i] * drag) * h
					spots[i] += speeds[i] * h
					if head and i > 1 then
						local out = around(head, spots[i], thick(heads[i]) * arm.scale * 0.9)
						local off = out - spots[i]
						if off.Magnitude > 0.001 then
							-- Скользит по голове: выталкиваем плавно, летящее внутрь гасим.
							spots[i] += off * math.min(1, 14 * h)
							local n = off.Unit
							speeds[i] -= n * math.min(0, speeds[i]:Dot(n))
						end
					end
				end
				if ground then
					-- Звенья и середины между ними: на краю люка рука ложится через обод, а не сквозь него.
					for i = 1, LINKS do
						local off = clearOf(ground, spots[i], thick(heads[i]) * arm.scale)
						if off then
							spots[i] += off
							local n = off.Unit
							speeds[i] -= n * math.min(0, speeds[i]:Dot(n)) * 1.2
							speeds[i] *= 1 - 0.3 * math.max(0, n.Y)
						end
					end
					for i = 1, LINKS - 1 do
						local middle = (spots[i] + spots[i + 1]) / 2
						local fat = thick(heads[i] + lens[i] / 2) * arm.scale
						local off = clearOf(ground, middle, fat)
						if off then
							spots[i] += off
							spots[i + 1] += off
						end
					end
				end
			end
			for i = 1, LINKS do
				local goal = arm.at[i]
				local ahead = goal.YVector
				if i < LINKS then
					local off = spots[i + 1] - spots[i]
					ahead = if off.Magnitude > 0.05 then off.Unit else ahead
				else
					ahead = (ahead + arm.at[i - 1].YVector * 0.6).Unit
					if ground then
						-- Кончик не тычется в землю.
						local long = lens[i] * arm.scale
						local off = clearOf(ground, spots[i] + ahead * long, 0.5 * arm.scale)
						if off then
							ahead = (ahead * long + off).Unit
						end
					end
				end
				local back = goal.ZVector - ahead * goal.ZVector:Dot(ahead)
				back = if back.Magnitude > 0.05 then back.Unit else goal.XVector
				arm.at[i] = CFrame.fromMatrix(spots[i], ahead:Cross(back), ahead, back)
			end
		end,
		streak = function(arm: Arm, on: boolean)
			local trail = arm.trail
			if on then
				local a, b = trail.Attachment0, trail.Attachment1
				if a and b then
					a.WorldPosition = arm.at[9].Position
					b.WorldPosition = arm.at[LINKS].Position
				end
			end
			trail.Enabled = on
		end,
		-- Считает места звеньев. frame: X — наружу, туда смотрят присоски прямой руки; Y — вдоль
		-- руки. Возвращает, на сколько её можно поднять, чтобы не пробить стекло, и на сколько —
		-- чтобы конец лёг на обод.
		bend = function(
			arm: Arm,
			frame: CFrame,
			pose: Pose,
			now: number,
			lively: number,
			grip: Grip?
		): (number, number)
			arm.ground = nil
			local p = frame.Position
			local X, Y, Z = frame.XVector, frame.YVector, frame.ZVector
			local high, low = math.huge, -math.huge
			local index = arm.index
			for link = 1, LINKS do
				local s = heads[link] + lens[link] * 0.5
				local theta = pose.lean
					+ pose.bend * smooth(pose.from, pose.to, s)
					+ pose.tail * smooth(29, 38, s)
					+ pose.tip * smooth(36, 43, s)
					+ pose.wiggle
						* math.sin(s * 0.17 - now * 1.9 * lively + index * 1.7)
						* smooth(4, 26, s)
				-- Живые волны: длинная качает руку от основания, короткие бегут к кончику быстрее.
				local flow = arm.flow
				local beat = now * lively
				theta += flow * (0.13 * math.sin(beat * 0.62 + index * 2.1) * smooth(0, 10, s) + 0.24 * math.sin(
					s * 0.12 - beat * 1.05 + index * 0.9
				) * smooth(2, 18, s) + 0.26 * math.sin(s * 0.26 - beat * 1.7 + index * 3.3) * smooth(
					16,
					40,
					s
				))
				if grip then
					-- Что не прилипло, свисает от места удара вниз в обе стороны.
					theta += (if s > grip.front then -1 else 1) * (1 - grip.hold[link]) * DROOP
				end
				local psi = pose.turn * smooth(14, 44, s)
				local phi = pose.swirl * smooth(16, 36, s)
					+ pose.sway * math.sin(s * 0.15 - now * 1.2 * lively + index * 2.3) * smooth(
						6,
						30,
						s
					)
					+ flow
						* (0.12 * math.cos(beat * 0.51 + index * 1.3) * smooth(0, 10, s) + 0.26 * math.sin(
							s * 0.14 - beat * 0.83 + index * 4.1
						) * smooth(3, 20, s) + 0.2 * math.sin(
							s * 0.3 - beat * 1.45 + index * 1.9
						) * smooth(18, 42, s))
				local st, ct = math.sin(theta), math.cos(theta)
				local out = X * math.cos(psi) - Z * math.sin(psi)
				local across = Z * math.cos(psi) + X * math.sin(psi)
				local ahead = (Y * ct + out * st) * math.cos(phi) + across * math.sin(phi)
				-- Сторона присосок: у прямой руки наружу, у лежащей под стеклом — вверх.
				local belly = out * ct - Y * st
				arm.at[link] = CFrame.fromMatrix(p, ahead:Cross(-belly), ahead, -belly)
				local fat = thick(heads[link])
				high = math.min(high, GLASS_BOTTOM - fat * arm.scale - p.Y)
				if link >= 8 then
					low = math.max(low, TOP + 0.15 + fat * arm.scale - p.Y)
				end
				p += ahead * lens[link] * arm.scale
			end
			return high, low
		end,
		place = function(arm: Arm, shift: Vector3)
			-- Кривая через начала звеньев: касательная — среднее соседних направлений.
			local at = arm.at
			local spots, ways = arm.curve, arm.ways
			for i = 1, LINKS do
				spots[i] = at[i].Position + shift
			end
			spots[LINKS + 1] = spots[LINKS] + at[LINKS].YVector * lens[LINKS] * arm.scale
			ways[1] = at[1].YVector
			ways[LINKS + 1] = at[LINKS].YVector
			for i = 2, LINKS do
				local way = spots[i + 1] - spots[i - 1]
				ways[i] = if way.Magnitude > 0.05 then way.Unit else at[i].YVector
			end
			-- Transform — сдвиг кости от покоя; считаем от корня к кончику.
			local before, frame = arm.root, at[1] + shift
			local function put(joint: Joint)
				local want = frame * joint.rest
				joint.bone.Transform = (before * joint.bone.CFrame):ToObjectSpace(want)
				before = want
			end
			for _, joint in arm.bones do
				local i, t = joint.link, joint.part
				local spot, way, back = spots[i], ways[i], at[i].ZVector
				if t > 0 then
					local a, b = spots[i], spots[i + 1]
					local long = (b - a).Magnitude
					local m, n = ways[i] * long, ways[i + 1] * long
					local t2, t3 = t * t, t * t * t
					spot = a * (2 * t3 - 3 * t2 + 1)
						+ m * (t3 - 2 * t2 + t)
						+ b * (3 * t2 - 2 * t3)
						+ n * (t3 - t2)
					way = (a - b) * (6 * t2 - 6 * t)
						+ m * (3 * t2 - 4 * t + 1)
						+ n * (3 * t2 - 2 * t)
					way = if way.Magnitude > 0.01 then way.Unit else ways[i]
					back = back:Lerp(at[math.min(i + 1, LINKS)].ZVector, t)
				end
				back -= way * back:Dot(way)
				back = if back.Magnitude > 0.05 then back.Unit else at[i].XVector
				frame = CFrame.fromMatrix(spot, way:Cross(back), way, back)
				put(joint)
			end
			-- Завиток сжимается и разжимается сам; у вольной руки сильнее.
			local clock = os.clock()
			for k, joint in arm.tips do
				local open = 0.1
					+ (0.12 + 0.26 * math.min(1, arm.flow))
						* math.sin(clock * 1.7 + arm.index * 2.1 - k * 0.8)
				frame = frame * joint.at * CFrame.Angles(open, 0, 0)
				local ground = arm.ground
				local off = if ground then clearOf(ground, frame.Position, 0.4) else nil
				if off then
					frame += off
				end
				put(joint)
			end
		end,
		wet = function(arm: Arm, link: number?)
			arm.drops.Enabled = link ~= nil
			if link then
				arm.drip.CFrame = CFrame.new(arm.at[link].Position)
			end
		end,
		head = function(at: CFrame)
			if moveHead then
				moveHead(at)
			end
		end,
		-- look — куда смотреть в мире (nil — прямо), gape — насколько открыт глаз, bulge — на
		-- сколько он выпучен. Возвращает, где глаз.
		eye = function(
			side: number,
			head: CFrame,
			look: Vector3?,
			gape: number,
			bulge: number,
			huge: boolean?
		): Vector3
			local eye = eyes[side]
			local socket = if huge then KrakenHead.Eye else EYE
			local rest = head:VectorToWorldSpace(
				if huge then KrakenHead.Look * Vector3.new(side, 1, 1) else KrakenBody.EyeRest
			)
			local at = head * Vector3.new(socket.X * side, socket.Y, socket.Z) + rest * bulge
			local aim = if look then rest + look * 1.15 else rest
			local up = if huge then head.UpVector else head.LookVector
			if math.abs(up:Dot(aim.Unit)) > 0.98 then
				up = head.RightVector
			end
			local frame = CFrame.lookAlong(at, aim, up)
			if eye.move then
				eye.move(frame)
			end
			for i, lid in eye.lids do
				lid(frame * CFrame.Angles(0, 0, (i - 1) * math.pi) * CFrame.Angles(gape, 0, 0))
			end
			return at
		end,
		-- clear: 1 — обычные цвета, 0 — чёрная тень в мутной воде.
		shade = function(what: Arm | "head", clear: number)
			local tone = math.floor(math.clamp(clear, 0, 1) * 24 + 0.5) / 24
			if what == "head" then
				if tone ~= headShade then
					headShade = tone
					for _, skin in headSkin do
						skin.Color = SHADOW:Lerp(Color3.new(1, 1, 1), tone)
					end
				end
				return
			end
			local arm = what :: Arm
			if tone ~= arm.shade then
				arm.shade = tone
				for _, skin in arm.skin do
					skin.Color = SHADOW:Lerp(Color3.new(1, 1, 1), tone)
				end
			end
		end,
		silhouette = function(on: boolean)
			if on == dark then
				return
			end
			dark = on
			for _, look in looks do
				look.skin.Parent = if on then nil else look.part
				look.part.Material = if on then Enum.Material.Neon else look.material
				look.part.Color = if on then look.dark else look.color
			end
		end,
		-- Пятна на коже дышат, а в ярости розовеют.
		glow = function(arm: Arm, now: number, fury: number, bright: number)
			if arm.glow then
				local pulse = (0.72 + 0.28 * math.sin(now * 2 + arm.index)) * bright
				local tone = CALM:Lerp(FURY, fury)
				arm.glow.Color = Color3.new(tone.R * pulse, tone.G * pulse, tone.B * pulse)
			end
		end,
		light = function(at: Vector3, bright: number)
			lamp.Position = at
			shine.Brightness = bright
		end,
		flash = function(amount: number, color: Color3)
			blaze.Enabled = amount > 0.02
			blaze.FillColor = color
			blaze.FillTransparency = 1 - amount * 0.75
		end,
	}
	-- Текстуры заранее: в крупном плане с первой секунды чётко, а не мутно, пока догружаются.
	task.spawn(function()
		ContentProvider:PreloadAsync({ whole })
	end)
	return body
end

return KrakenBody
