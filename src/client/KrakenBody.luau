--!strict
-- Тело Кракена на клиенте: шесть рук на костях, голова и глаза с веками. Модуль только ставит их
-- в позу; когда и в какую — решает Controllers/Kraken.
--
-- Рука — сетка со скелетом kraken_tentacle (art/harbor/kraken.py): 12 костей Arm1…Arm12. Позу
-- задаёт цепочка углов от основания: theta — изгиб к присоскам (минус) или от них, psi — куда
-- повёрнут этот изгиб, phi — качание вбок. Из неё получаются место и поворот каждой кости.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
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
local DROOP = 0.62 -- на сколько провисает звено, которое ещё не прилипло
local EYE = Vector3.new(4.1, 6.1, -3.4) -- где в голове правый глаз
KrakenBody.EyeRest = Vector3.new(0, 0.86, -0.5).Unit -- куда он смотрит в покое, в осях головы

KrakenBody.Arms = ARMS
KrakenBody.Links = LINKS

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

export type Arm = {
	index: number,
	bones: { Bone },
	rest: { CFrame }, -- поворот кости в покое относительно её места на прямой руке
	root: CFrame, -- неподвижная часть скелета перед Arm1
	at: { CFrame }, -- посчитанные места костей в мире
	skin: { SurfaceAppearance },
	glow: BasePart?,
	drip: BasePart,
	drops: ParticleEmitter,
	shade: number, -- последний поставленный оттенок
}

export type Body = {
	model: Model,
	arms: { Arm },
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
	eye: (side: number, head: CFrame, look: Vector3?, gape: number, bulge: number) -> Vector3,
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
local function skeleton(model: Model, frame: CFrame): ({ Bone }, { CFrame }, CFrame)
	local bones: { Bone }, rest: { CFrame } = {}, {}
	for i = 1, LINKS do
		local bone = model:FindFirstChild("Arm" .. i, true)
		if not bone or not bone:IsA("Bone") then
			return {}, rest, frame
		end
		bones[i] = bone
		rest[i] = (frame * CFrame.new(0, heads[i], 0)):ToObjectSpace(bone.WorldCFrame)
	end
	return bones, rest, bones[1].WorldCFrame * bones[1].CFrame:Inverse()
end

local function skins(model: Instance): { SurfaceAppearance }
	local list = {}
	for _, inst in model:GetDescendants() do
		if inst:IsA("SurfaceAppearance") then
			table.insert(list, inst)
		end
	end
	return list
end

function KrakenBody.build(): Body
	local whole = Instance.new("Model")
	whole.Name = "KrakenView"
	local start = CFrame.new(Config.Harbor.Kraken.X, TOP - 60, Config.Harbor.Kraken.Z)

	local arms: { Arm } = {}
	for index = 1, ARMS do
		local model = Skins.place("kraken_tentacle", start, whole)
		local bones: { Bone }, rest: { CFrame }, root = {}, {}, start
		local shine: BasePart? = nil
		if model then
			bones, rest, root = skeleton(model, start)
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
		arms[index] = {
			index = index,
			bones = bones,
			rest = rest,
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
		}
	end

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
				if grip then
					-- Что не прилипло, свисает от места удара вниз в обе стороны.
					theta += (if s > grip.front then -1 else 1) * (1 - grip.hold[link]) * DROOP
				end
				local psi = pose.turn * smooth(14, 44, s)
				local phi = pose.swirl * smooth(16, 36, s)
					+ pose.sway
						* math.sin(s * 0.15 - now * 1.2 * lively + index * 2.3)
						* smooth(6, 30, s)
				local st, ct = math.sin(theta), math.cos(theta)
				local out = X * math.cos(psi) - Z * math.sin(psi)
				local across = Z * math.cos(psi) + X * math.sin(psi)
				local ahead = (Y * ct + out * st) * math.cos(phi) + across * math.sin(phi)
				-- Сторона присосок: у прямой руки наружу, у лежащей под стеклом — вверх.
				local belly = out * ct - Y * st
				arm.at[link] = CFrame.fromMatrix(p, ahead:Cross(-belly), ahead, -belly)
				local fat = thick(heads[link])
				high = math.min(high, GLASS_BOTTOM - fat - p.Y)
				if link >= 8 then
					low = math.max(low, TOP + 0.15 + fat - p.Y)
				end
				p += ahead * lens[link]
			end
			return high, low
		end,
		place = function(arm: Arm, shift: Vector3)
			-- Transform — сдвиг кости от покоя; считаем от корня к кончику.
			local before = arm.root
			for link, bone in arm.bones do
				local want = (arm.at[link] + shift) * arm.rest[link]
				bone.Transform = (before * bone.CFrame):ToObjectSpace(want)
				before = want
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
			bulge: number
		): Vector3
			local eye = eyes[side]
			local rest = head:VectorToWorldSpace(KrakenBody.EyeRest)
			local at = head * Vector3.new(EYE.X * side, EYE.Y, EYE.Z) + rest * bulge
			local aim = if look then rest + look * 1.15 else rest
			local up = head.LookVector
			if math.abs(up:Dot(aim.Unit)) > 0.98 then
				up = head.UpVector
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
	return body
end

return KrakenBody
