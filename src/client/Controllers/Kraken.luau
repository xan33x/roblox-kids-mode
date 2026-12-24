--!strict
-- Кракен под стеклом (прототип). Сервер даёт только время прорыва (Systems/Kraken), здесь:
--   спокойно — щупальца ползают в глубине, липнут присосками к стеклу и уходят, редкий удар снизу;
--   последняя минута — удары чаще, загораются глаза, таймер краснеет;
--   последние 10 секунд — трещины; ноль — щупальца с брызгами вырываются наружу,
--   бьют по ободу и машут.
-- Удары считаются от времени сервера, поэтому у всех игроков они одновременно.
-- Всё рисуется, только когда камера рядом: на телефоне это бесплатно с другого конца пляжа.
--
-- Щупальце — сетка со скелетом kraken_tentacle (art/harbor/kraken.py): 12 костей Arm1…Arm12.
-- Позу задаёт цепочка углов: theta — наклон от вертикали наружу, phi — вбок. Из неё получаются
-- точка и поворот каждой кости. Пока модели нет, на ту же цепочку надеты шары.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Ui = require(script.Parent.Parent.Ui)

local Kraken = {}

local K = Config.Harbor.Kraken
local TOP = Config.Harbor.LandHeight + 0.35
local CENTER = Vector3.new(K.X, TOP, K.Z)
local GLASS_BOTTOM = -0.85 -- низ стекла, от TOP
local RANGE = 170
local ARMS, LINKS = 6, 12
local LENGTH = 44 -- длина руки до завитка, как в kraken.py
local SKIN, BELLY = Color3.fromRGB(36, 72, 170), Color3.fromRGB(236, 130, 180)
local CALM, FURY = Color3.fromRGB(80, 240, 255), Color3.fromRGB(255, 96, 150)
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local CYCLE = 3.4 -- один круг руки снаружи: замах, удар, взмах

local function count(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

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

-- Поза: наклон основания, главный изгиб на отрезке from…to, поправка у конца, рябь и закрутка вбок.
type Pose = {
	radial: number, -- где основание: расстояние от середины люка
	lean: number,
	bend: number,
	from: number,
	to: number,
	tail: number,
	tip: number,
	wiggle: number,
	swirl: number,
	sway: number,
}

local function blend(a: Pose, b: Pose, t: number): Pose
	return {
		radial = mix(a.radial, b.radial, t),
		lean = mix(a.lean, b.lean, t),
		bend = mix(a.bend, b.bend, t),
		from = mix(a.from, b.from, t),
		to = mix(a.to, b.to, t),
		tail = mix(a.tail, b.tail, t),
		tip = mix(a.tip, b.tip, t),
		wiggle = mix(a.wiggle, b.wiggle, t),
		swirl = mix(a.swirl, b.swirl, t),
		sway = mix(a.sway, b.sway, t),
	}
end

-- Минус в bend — изгиб внутрь: рука ложится под стекло, присоски смотрят вверх.
local IDLE: Pose = {
	radial = 11,
	lean = 0.04,
	bend = -1.15,
	from = 14,
	to = 40,
	tail = 0,
	tip = -0.5,
	wiggle = 0.14,
	swirl = 0.8,
	sway = 0.22,
}
local STUCK: Pose = {
	radial = 11.4,
	lean = 0,
	bend = -1.57,
	from = 15,
	to = 32,
	tail = 0,
	tip = -0.95,
	wiggle = 0,
	swirl = 0.75,
	sway = 0.12,
}
local WAVE: Pose = {
	radial = 8.4,
	lean = 0.1,
	bend = 1.15,
	from = 14,
	to = 46,
	tail = 0,
	tip = 0,
	wiggle = 0.36,
	swirl = 0,
	sway = 0.5,
}
local RAISE: Pose = {
	radial = 8.2,
	lean = 0.02,
	bend = -0.4,
	from = 16,
	to = 40,
	tail = 0,
	tip = 0,
	wiggle = 0.06,
	swirl = 0,
	sway = 0.12,
}
-- Изгиб растянут на половину руки: на коротком колене кожа ломается.
local SLAM: Pose = {
	radial = 8.8,
	lean = 0,
	bend = 2.2,
	from = 9,
	to = 31,
	tail = -0.62,
	tip = -0.75,
	wiggle = 0,
	swirl = 0,
	sway = 0.1,
}

type Arm = {
	index: number,
	bones: { Bone }, -- пусто — работают шары
	rest: { CFrame }, -- поворот кости в покое относительно её места на прямой руке
	root: CFrame, -- неподвижная часть скелета перед Arm1
	at: { CFrame }, -- посчитанные места костей в мире
	glow: BasePart?,
	drip: BasePart,
	drops: ParticleEmitter,
	slam: number, -- номер последнего удара по ободу
}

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

-- Скелет модели: кости по именам. nil — модель ещё не загружена или пришла без костей.
local function skeleton(model: Model, frame: CFrame): ({ Bone }?, { CFrame }, CFrame)
	local bones: { Bone }, rest: { CFrame } = {}, {}
	for i = 1, LINKS do
		local bone = model:FindFirstChild("Arm" .. i, true)
		if not bone or not bone:IsA("Bone") then
			return nil, rest, frame
		end
		bones[i] = bone
		rest[i] = (frame * CFrame.new(0, heads[i], 0)):ToObjectSpace(bone.WorldCFrame)
	end
	return bones, rest, bones[1].WorldCFrame * bones[1].CFrame:Inverse()
end

function Kraken.start()
	local gate = workspace:WaitForChild("Harbor"):WaitForChild("KrakenGate") :: Model
	local glass = gate:WaitForChild("Glass") :: BasePart
	local glow = gate:WaitForChild("DeepGlow") :: BasePart
	local clock =
		gate:WaitForChild("Clock"):WaitForChild("ClockGui"):WaitForChild("Time") :: TextLabel

	local folder = Instance.new("Folder")
	folder.Name = "KrakenView"
	local function piece(props: { [string]: any }): BasePart
		props.Anchored = true
		props.CanCollide = false
		props.CanQuery = false
		props.CanTouch = false
		props.CastShadow = false
		props.Parent = folder
		return Ui.new("Part", props)
	end
	local function spray(parent: Instance, size: number, life: number, speed: number): any
		return Ui.new("ParticleEmitter", {
			Texture = SMOKE,
			Color = ColorSequence.new(Color3.fromRGB(236, 252, 255), Color3.fromRGB(130, 214, 240)),
			LightEmission = 0.35,
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, size * 0.4),
				NumberSequenceKeypoint.new(0.3, size),
				NumberSequenceKeypoint.new(1, size * 0.2),
			}),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.1),
				NumberSequenceKeypoint.new(0.6, 0.35),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Lifetime = NumberRange.new(life * 0.6, life),
			Speed = NumberRange.new(speed * 0.5, speed),
			Acceleration = Vector3.new(0, -60, 0),
			Rotation = NumberRange.new(0, 360),
			EmissionDirection = Enum.NormalId.Top,
			Enabled = false,
			Parent = parent,
		})
	end

	-- Руки: сетка со скелетом, а без модели — цепочка шаров, которые к концу тоньше.
	local balls: { BasePart } = {}
	local arms: { Arm } = {}
	local frame = CFrame.new(CENTER - Vector3.new(0, 24, 0))
	for index = 1, ARMS do
		local model = Skins.place("kraken_tentacle", frame, folder)
		local bones: { Bone }?, rest: { CFrame }, root: CFrame = nil, {}, frame
		local shine: BasePart? = nil
		if model then
			bones, rest, root = skeleton(model, frame)
			if bones then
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
			else
				model:Destroy()
			end
		end
		if not bones then
			for link = 1, LINKS do
				local fat = thick(heads[link]) * 1.9
				local ball = piece({
					Name = "Tentacle",
					Size = Vector3.new(fat, fat, math.max(fat * 1.5, lens[link] * 2.1)),
					Color = SKIN:Lerp(BELLY, if link % 2 == 0 then 0.35 else 0),
					Material = Enum.Material.SmoothPlastic,
					Reflectance = 0.04,
				})
				Ui.new("SpecialMesh", { MeshType = Enum.MeshType.Sphere, Parent = ball })
				table.insert(balls, ball)
			end
		end
		local drip = piece({ Name = "Drip", Size = Vector3.new(1.6, 1, 1.6), Transparency = 1 })
		local drops = spray(drip, 0.55, 1.2, 2)
		drops.Rate = 9
		arms[index] = {
			index = index,
			bones = bones or {},
			rest = rest,
			root = root,
			at = table.create(LINKS, CFrame.identity),
			glow = shine,
			drip = drip,
			drops = drops,
			slam = -1,
		}
	end

	-- Голова лежит на дне и смотрит вверх, к пирсу; глаза с веками вставлены в неё.
	local function limb(name: string): ((CFrame) -> ())?
		local model = Skins.place(name, CFrame.identity, folder)
		if not model then
			return nil
		end
		local pivot = model:GetPivot()
		return function(at: CFrame)
			model:PivotTo(at * pivot)
		end
	end
	local moveHead = limb("kraken_head")
	type Eye = { side: number, ball: BasePart?, move: ((CFrame) -> ())?, lids: { (CFrame) -> () } }
	local eyes: { Eye } = {}
	for _, side in { -1, 1 } do
		local move = limb("kraken_eye")
		local lids: { (CFrame) -> () } = {}
		if move then
			for _ = 1, 2 do
				local lid = limb("kraken_lid")
				if lid then
					table.insert(lids, lid)
				end
			end
		end
		table.insert(eyes, {
			side = side,
			move = move,
			lids = lids,
			ball = if move
				then nil
				else piece({
					Name = "Eye",
					Shape = Enum.PartType.Ball,
					Size = Vector3.one * 3.6,
					Color = Color3.fromRGB(255, 196, 40),
					Material = Enum.Material.Neon,
				}),
		})
	end

	-- Трещины: тонкие белые лучи из точки удара.
	local cracks: { BasePart } = {}
	local rng = Random.new(8)
	for i = 1, 16 do
		cracks[i] = piece({
			Name = "Crack",
			Size = Vector3.new(0.14, 0.06, rng:NextNumber(3, 9)),
			Color = Color3.fromRGB(240, 252, 255),
			Material = Enum.Material.Neon,
			Transparency = 1,
		})
	end
	-- Брызги прорыва — из всего люка, брызги удара — там, где упала рука.
	local burst = piece({
		Name = "Burst",
		Size = Vector3.new(K.Radius * 1.5, 1, K.Radius * 1.5),
		Position = CENTER,
		Transparency = 1,
	})
	local fountain = spray(burst, 4.2, 1.5, 58)
	fountain.SpreadAngle = Vector2.new(16, 16)
	local impact = piece({ Name = "Impact", Size = Vector3.new(5, 0.6, 5), Transparency = 1 })
	local splash = spray(impact, 2.6, 0.9, 26)
	splash.SpreadAngle = Vector2.new(60, 60)

	-- Удар — мягкий короткий звук (полсекунды при такой скорости): удары идут чаще, чем раз
	-- в 1,4 с, и длинный звук обрывал бы сам себя со щелчком. Эквалайзер убирает верх: глухо, без треска.
	local function muffled(id: string, volume: number, speed: number, reach: number): Sound
		local s = Ui.new("Sound", {
			SoundId = "rbxasset://sounds/" .. id,
			Volume = volume,
			PlaybackSpeed = speed,
			RollOffMode = Enum.RollOffMode.Linear,
			RollOffMinDistance = 12,
			RollOffMaxDistance = reach,
			Parent = glass,
		})
		Ui.new("EqualizerSoundEffect", { HighGain = -30, MidGain = -6, LowGain = 0, Parent = s })
		return s
	end
	local thud = muffled("action_jump_land.mp3", 0.5, 0.55, 60)
	local burstSound = muffled("impact_water.mp3", 0.2, 0.7, 120)
	-- В катсцене заброса Кракен молчит: её звуки важнее.
	local player = Players.LocalPlayer
	local function knock(speed: number, volume: number)
		if player:GetAttribute("Casting") then
			return
		end
		thud.PlaybackSpeed = speed
		thud.Volume = volume
		thud:Play()
	end

	local shownText = ""
	local lastHit = -1
	local wasOpen = false
	local slamAt = -100 -- когда последняя рука ударила по ободу: для тряски
	local nextTint = 0
	local ballFrames: { CFrame } = table.create(#balls, CFrame.identity)
	local points: { Vector3 } = table.create(LINKS, Vector3.zero)

	-- Рука снаружи: круг за кругом то удар по ободу, то взмахи. Второе число — насколько лежит.
	local function outside(arm: Arm, since: number): (Pose, number, number)
		local clockwise = since - 0.7 - ((arm.index * 5) % ARMS) * CYCLE / ARMS
		local turn = math.floor(clockwise / CYCLE)
		local t = clockwise - turn * CYCLE
		if turn < 0 or (turn + arm.index) % 2 == 1 then
			return WAVE, 0, -1
		end
		if t < 0.7 then
			return blend(WAVE, RAISE, smooth(0, 0.6, t)), 0, -1
		end
		if t < 1.7 then
			local down = math.clamp((t - 0.7) / 0.2, 0, 1) ^ 2
			return blend(RAISE, SLAM, down), down, if t >= 0.9 then turn else -1
		end
		local up = smooth(1.7, 2.7, t)
		return blend(SLAM, WAVE, up), 1 - up, turn
	end

	RunService.RenderStepped:Connect(function()
		local openAt, closeAt = gate:GetAttribute("OpenAt"), gate:GetAttribute("CloseAt")
		local camera = workspace.CurrentCamera
		if typeof(openAt) ~= "number" or typeof(closeAt) ~= "number" or not camera then
			return
		end
		local now = workspace:GetServerTimeNow()
		local left = openAt - now
		local open = left <= 0 and now < closeAt
		local text = if open then "🐙 KRAKEN!!!" else "🐙 KRAKEN\n" .. count(left)
		if text ~= shownText then
			shownText = text
			clock.Text = text
			clock.TextColor3 = if left < 60
				then Color3.fromRGB(255, 80, 70)
				else Color3.fromRGB(150, 240, 255)
		end

		local eyeAt = camera.CFrame.Position
		local near = (eyeAt - CENTER).Magnitude < RANGE
		local parent = if near then workspace else nil
		if folder.Parent ~= parent then
			folder.Parent = parent
		end
		if not near then
			wasOpen = open
			return
		end

		-- Удары в стекло: чем ближе прорыв, тем чаще, момент у всех один.
		local every = if left < 10 then 1.4 elseif left < 60 then 4 else 17
		local beat = now / every
		local hitIndex = math.floor(beat)
		local since = (beat - hitIndex) * every
		local hitArm = hitIndex % ARMS + 1
		local peel = math.min(every * 0.5, 6) -- столько рука держится на стекле
		-- Замах вниз, рывок к стеклу к 0,5 с, потом присоски отлипают.
		local press = if since < 0.35
			then -0.5 * smooth(0, 0.35, since)
			else mix(-0.5, 1, math.clamp((since - 0.35) / 0.15, 0, 1) ^ 2)
		press *= 1 - smooth(peel, peel + math.min(1.4, every * 0.3), since)

		if open ~= wasOpen then
			wasOpen = open
			if open then
				if not player:GetAttribute("Casting") then
					burstSound:Play()
				end
				if now - openAt < 1.5 then
					fountain:Emit(70)
				end
			end
		end

		local anger = math.clamp((60 - left) / 60, 0, 1)
		local hitAt = CENTER
		for index, arm in arms do
			local a = index / ARMS * math.pi * 2 + math.sin(now * 0.13 + index) * 0.2
			local radial = Vector3.new(math.cos(a), 0, math.sin(a))
			local side = Vector3.new(-radial.Z, 0, radial.X)

			-- Под стеклом: сама по себе рука то ползёт в глубине, то мягко прилипает.
			local lazy = smooth(0.25, 0.8, math.sin(now * 0.33 + index * 2.1))
			local stick = if index == hitArm and not open then math.max(press, lazy) else lazy
			if index == hitArm and press < 0 then
				stick = press + lazy
			end
			local held = math.clamp(stick, 0, 1)
			local pose = blend(IDLE, STUCK, held)
			-- Прилипшая рука ползёт: изгиб едет вдоль неё, конец скользит по стеклу.
			pose.from += math.sin(now * 0.45 + index * 1.3) * 2.4
			pose.to += math.sin(now * 0.45 + index * 1.3) * 2.4

			local out, lying, landed = 0, 0, -1
			if open then
				local rise = math.clamp((now - openAt - index * 0.07) / 0.8, 0, 1)
				-- Вырывается с перелётом: чуть выше, чем нужно, и оседает.
				local over = 1 + 2.4 * (rise - 1) ^ 3 + 1.4 * (rise - 1) ^ 2
				out = over * smooth(0, 1.1, closeAt - now)
				local show: Pose
				show, lying, landed = outside(arm, now - openAt)
				pose = blend(pose, show, math.clamp(out, 0, 1))
				lying *= math.clamp(out, 0, 1)
			end

			-- Цепочка: углы → точки. Высота основания подбирается ниже, поэтому пока ноль.
			local p = radial * pose.radial
			local high, low = math.huge, -math.huge
			local calm = 1 + 0.35 * out
			for link = 1, LINKS do
				local s = heads[link] + lens[link] * 0.5
				local theta = pose.lean
					+ pose.bend * smooth(pose.from, pose.to, s)
					+ pose.tail * smooth(29, 38, s)
					+ pose.tip * smooth(36, 43, s)
					+ pose.wiggle
						* math.sin(s * 0.17 - now * 1.9 * calm + index * 1.7)
						* smooth(4, 26, s)
				local phi = pose.swirl * smooth(16, 36, s)
					+ pose.sway
						* math.sin(s * 0.15 - now * 1.2 * calm + index * 2.3)
						* smooth(6, 30, s)
				local sin, cos = math.sin(theta), math.cos(theta)
				local up = Vector3.new(0, cos, 0) + radial * sin
				local ahead = up * math.cos(phi) + side * math.sin(phi)
				-- Сторона присосок: у прямой руки наружу, у лежащей на ободе — вниз.
				local belly = radial * cos - Vector3.new(0, sin, 0)
				arm.at[link] = CFrame.fromMatrix(p, ahead:Cross(-belly), ahead, -belly)
				points[link] = p
				local fat = thick(heads[link])
				high = math.min(high, GLASS_BOTTOM - fat - p.Y)
				if link >= 8 then
					low = math.max(low, 0.15 + fat - p.Y)
				end
				p += ahead * lens[link]
			end
			-- Под стеклом рука касается его верхней точкой, снаружи лежит нижней на ободе.
			local base = high
				- (1 - stick) * (4.6 + 1.6 * math.sin(now * 0.4 + index * 1.9))
				- 4 * (1 - anger) * (1 - held)
			if out ~= 0 then
				local stand = mix(-14.5 + math.sin(now * 1.7 + index) * 0.8, low, lying)
				base = mix(base, stand, out)
			end
			local move = CENTER + Vector3.new(0, base, 0)

			if #arm.bones > 0 then
				-- Transform — сдвиг кости от покоя; считаем от корня к кончику.
				local before = arm.root
				for link, bone in arm.bones do
					local want = (arm.at[link] + move) * arm.rest[link]
					bone.Transform = (before * bone.CFrame):ToObjectSpace(want)
					before = want
				end
			else
				local first = #balls // ARMS * (index - 1)
				for link = 1, LINKS do
					local at = arm.at[link]
					ballFrames[first + link] =
						CFrame.lookAlong(at.Position + move, at.UpVector, at.LookVector)
				end
			end

			local wet = out > 0.3
			if arm.drops.Enabled ~= wet then
				arm.drops.Enabled = wet
			end
			if wet then
				-- Капли бегут по руке: место капели ездит от середины к концу.
				local spot = 5 + math.floor(now * 3 + index * 2) % 7
				arm.drip.CFrame = CFrame.new(points[spot] + move)
			end
			if landed >= 0 and landed ~= arm.slam then
				arm.slam = landed
				slamAt = now
				impact.CFrame = CFrame.new((points[9] + move) * Vector3.new(1, 0, 1))
					+ Vector3.new(0, TOP + 0.4, 0)
				splash:Emit(26)
				knock(0.52 + index * 0.02, 0.7)
			elseif landed < 0 then
				arm.slam = -1
			end
			if index == hitArm then
				hitAt = points[9] + move
			end
		end
		if #balls > 0 then
			workspace:BulkMoveTo(balls, ballFrames, Enum.BulkMoveMode.FireCFrameChanged)
		end

		if hitIndex ~= lastHit and since >= 0.5 and not open then
			lastHit = hitIndex
			knock(rng:NextNumber(0.5, 0.6), if left < 60 then 0.6 else 0.45)
			local flat = (hitAt - CENTER) * Vector3.new(1, 0, 1)
			if flat.Magnitude > K.Radius - 5 then
				flat = flat.Unit * (K.Radius - 5)
			end
			for _, crack in cracks do
				crack.CFrame = CFrame.new(CENTER + flat + Vector3.new(0, 0.05, 0))
					* CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
					* CFrame.new(0, 0, -crack.Size.Z / 2)
			end
		end
		local fresh = if left < 10 then 0 else math.clamp((since - 0.5) / 2.4, 0, 1)
		for i, crack in cracks do
			-- В последние секунды трещин больше и они не гаснут.
			local shown = open or (since >= 0.5 and (left < 60 or i <= 7))
			crack.Transparency = if shown then fresh else 1
		end

		-- Голова и глаза: в спокойные минуты веки прикрыты, перед прорывом распахнуты и горят.
		local blink = smooth(0.965, 0.985, math.sin(now * 0.9))
		local head = CFrame.new(CENTER + Vector3.new(math.sin(now * 0.4) * 0.8, -23 + anger * 5, 0))
			* CFrame.Angles(math.sin(now * 0.5) * 0.05, math.pi + math.sin(now * 0.31) * 0.18, 0)
		if moveHead then
			moveHead(head)
		end
		for _, eye in eyes do
			local at = head * Vector3.new(eye.side * 4.1, 6.1, -3.4)
			if eye.ball then
				eye.ball.Color = Color3.fromRGB(70, 54, 20)
					:Lerp(Color3.fromRGB(255, 170, 30), anger)
				eye.ball.Size = Vector3.new(3.6, 3.6 * (1 - 0.9 * blink), 3.6)
				eye.ball.Position = at
			elseif eye.move then
				-- Следит за игроком, но не выворачивается: половина взгляда всегда вперёд.
				local rest = head:VectorToWorldSpace(Vector3.new(0, 0.86, -0.5))
				local look = CFrame.lookAlong(at, rest + (eyeAt - at).Unit * 0.9, head.LookVector)
				eye.move(look)
				local gape = mix(mix(0.32, 0.95, anger), 0.02, blink)
				for i, lid in eye.lids do
					lid(look * CFrame.Angles(0, 0, (i - 1) * math.pi) * CFrame.Angles(gape, 0, 0))
				end
			end
		end
		glow.Color = Color3.fromRGB(14, 74, 92):Lerp(Color3.fromRGB(120, 26, 30), anger)
		glass.Transparency = if open then 0.92 else 0.55
		if now > nextTint or nextTint > now + 1 then
			-- Пятна на коже дышат, а в ярости розовеют.
			nextTint = now + 0.1
			local tone =
				CALM:Lerp(FURY, if open then 0.5 + 0.4 * math.sin(now * 5) else anger * 0.5)
			local pulse = 0.72 + 0.28 * math.sin(now * 2)
			for _, arm in arms do
				if arm.glow then
					arm.glow.Color = Color3.new(tone.R * pulse, tone.G * pulse, tone.B * pulse)
				end
			end
		end

		-- Тряска: рядом с люком каждый удар чувствуется.
		local distance = (eyeAt - CENTER).Magnitude
		local kick = if open
			then 0.08 + 0.4 * math.exp(-math.max(0, now - slamAt) * 6)
			elseif since >= 0.5 then 0.35 * math.exp(-(since - 0.5) * 7)
			else 0
		if kick > 0.004 and distance < 60 and camera.CameraType == Enum.CameraType.Custom then
			local power = kick * (1 - distance / 60)
			camera.CFrame *= CFrame.new(
				math.noise(now * 21, 1) * power,
				math.noise(now * 23, 7) * power,
				0
			)
		end
	end)
end

return Kraken
