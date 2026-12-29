--!strict
-- Голова Кракена в бою (модель kraken_titan, art/harbor/kraken_titan.py). Вся на костях и вся на
-- пружинах: Controllers/Kraken говорит только, какое у неё сейчас лицо (Face), а она сама доходит до
-- него с перелётом, дышит, а мантия, плавники, борода и язык опаздывают за движением. Поэтому даже
-- резкая команда выглядит как мышца, а не как деталь.
-- Ноль модели — середина люка на уровне воды, лицо в −Z.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Skins = require(ReplicatedStorage.Shared.Skins)

local KrakenHead = {}

local CALM, FURY = Color3.fromRGB(80, 240, 255), Color3.fromRGB(255, 70, 120)
local COAL, FIRE, WHITE_HOT =
	Color3.fromRGB(40, 6, 10), Color3.fromRGB(255, 110, 30), Color3.fromRGB(255, 236, 170)

KrakenHead.Eye = Vector3.new(4.3, 6.9, -5.5) -- правый глаз; левый зеркально
KrakenHead.Look = Vector3.new(0.26, 0.04, -1).Unit
KrakenHead.Mouth = Vector3.new(0, 1.3, -8)

-- Лицо: чего голова сейчас хочет. Всё от 0 до 1, кроме отмеченного.
export type Face = {
	jaw: number, -- пасть открыта
	brow: number, -- −1 удивлён, 1 в ярости
	breath: number, -- раздута мантия: набрал воздуха
	throat: number, -- глотка раскалена
	fins: number, -- плавники расправлены
	tongue: number, -- язык высунут
	stretch: number, -- вытянут вверх, −1 — сплющен
	shiver: number, -- дрожит
}

function KrakenHead.rest(): Face
	return {
		jaw = 0.12,
		brow = 0.35,
		breath = 0,
		throat = 0.15,
		fins = 0.3,
		tongue = 0,
		stretch = 0,
		shiver = 0,
	}
end

export type Head = {
	-- at — где стоит голова (ноль модели).
	step: (at: CFrame, face: Face, now: number, dt: number) -> (),
	-- Удар: мантия сплющивается и идёт волной.
	jolt: (power: number) -> (),
	glow: (now: number, fury: number) -> (),
	park: () -> (),
	-- Куда ушла кожа вместе с костями: spot — место на неподвижной модели, ответ — в мире.
	skin: (spot: CFrame) -> CFrame,
	brow: () -> number, -- насколько брови опущены сейчас: веки идут за ними
}

-- Пружина: скорость догоняет цель с перелётом. soft — жёсткость, calm — 1 без перелёта.
type Spring = { x: number, v: number }
local function pull(s: Spring, goal: number, stiff: number, calm: number, h: number)
	s.v += ((goal - s.x) * stiff - s.v * 2 * calm * math.sqrt(stiff)) * h
	s.x += s.v * h
end
type Ghost = { x: Vector3, v: Vector3 }
local function chase(s: Ghost, goal: Vector3, stiff: number, calm: number, h: number)
	s.v += ((goal - s.x) * stiff - s.v * (2 * calm * math.sqrt(stiff))) * h
	s.x += s.v * h
end

local ORDER = {
	"Skull",
	"Mantle1",
	"Mantle2",
	"Mantle3",
	"BulgeL",
	"BulgeR",
	"BrowL",
	"BrowR",
	"JawTop",
	"JawLow",
	"CheekL",
	"CheekR",
	"Tongue1",
	"Tongue2",
	"Tongue3",
	"FinL1",
	"FinL2",
	"FinR1",
	"FinR2",
}
for _, side in { "L", "R" } do
	for k = 1, 3 do
		for _, letter in { "a", "b", "c", "d" } do
			table.insert(ORDER, `Beard{side}{k}{letter}`)
		end
	end
end

type Link = {
	name: string,
	bone: Bone,
	parent: Link?,
	at: Vector3, -- место кости в покое, оси модели
	rest: CFrame, -- она же с поворотом
	base: CFrame, -- неподвижная часть скелета перед ней, если родителя нет
	frame: CFrame, -- куда встала в этом кадре, оси модели
	world: CFrame,
}

function KrakenHead.build(parent: Instance): Head?
	local start = CFrame.new(0, -90, 0)
	local model = Skins.place("kraken_titan", start, parent)
	if not model then
		return nil
	end
	local glowing: { MeshPart }, throat: MeshPart? = {}, nil
	-- Импорт Roblox теряет привязку части сеток к корню, а без неё они не видят своих костей.
	local base = model:FindFirstChild("RootPart", true)
	for _, inst in model:GetDescendants() do
		if inst:IsA("Motor6D") and not inst.Part0 and base and base:IsA("BasePart") then
			inst.Part0 = base
		end
		if inst:IsA("MeshPart") and (inst.Name:find("Glow") or inst.Name:find("Throat")) then
			local skin = inst:FindFirstChildOfClass("SurfaceAppearance")
			if skin then
				skin:Destroy()
			end
			inst.Material = Enum.Material.Neon
			inst.CastShadow = false
			if inst.Name:find("Glow") then
				table.insert(glowing, inst)
			else
				throat = inst
			end
		end
	end
	local links: { Link }, byBone: { [Instance]: Link } = {}, {}
	local byName: { [string]: Link } = {}
	for _, name in ORDER do
		local bone = model:FindFirstChild(name, true)
		if not bone or not bone:IsA("Bone") then
			warn("Голова Кракена без кости " .. name)
			model:Destroy()
			return nil
		end
		local rest = start:ToObjectSpace(bone.WorldCFrame)
		local link: Link = {
			name = name,
			bone = bone,
			parent = if bone.Parent then byBone[bone.Parent] else nil,
			at = rest.Position,
			rest = rest,
			base = bone.WorldCFrame * bone.CFrame:Inverse(),
			frame = CFrame.identity,
			world = CFrame.identity,
		}
		byBone[bone] = link
		byName[name] = link
		table.insert(links, link)
	end

	local face: { [string]: Spring } = {}
	for key, value in KrakenHead.rest() :: any do
		face[key] = { x = value, v = 0 }
	end
	-- Точки, которые плывут за макушкой и подбородком: насколько отстали, настолько всё и гнётся.
	local TOP, CHIN = Vector3.new(0, 20, 8), Vector3.new(0, -5, -9)
	local crown: Ghost, chin: Ghost =
		{ x = start * TOP, v = Vector3.zero }, { x = start * CHIN, v = Vector3.zero }
	local squash: Spring, wave: Spring = { x = 0, v = 0 }, { x = 0, v = 0 }
	local parked = false
	-- Сама модель стоит там же, где голова, а не под водой: иначе после катсцены в космосе движок
	-- четверть секунды считал, что голова не в кадре, и глаза висели в воздухе без неё.
	local home = start
	local function settle(at: CFrame)
		if (at.Position - home.Position).Magnitude < 10 then
			return
		end
		local shift = at * home:Inverse()
		model:PivotTo(shift * model:GetPivot())
		for _, link in links do
			link.base = shift * link.base
		end
		home = at
	end

	local function place(at: CFrame)
		for _, link in links do
			local before = link.parent
			link.world = at * link.frame * CFrame.new(-link.at) * link.rest
			local from = if before then before.world else link.base
			link.bone.Transform = (from * link.bone.CFrame):ToObjectSpace(link.world)
		end
	end

	local head: Head
	head = {
		step = function(at: CFrame, want: Face, now: number, dt: number)
			-- Появился или перенёсся далеко: ничего не догоняет.
			if parked or (crown.x - at * TOP).Magnitude > 45 then
				crown.x, crown.v = at * TOP, Vector3.zero
				chin.x, chin.v = at * CHIN, Vector3.zero
				parked = false
			end
			settle(at)
			local rest = math.min(dt, 0.25)
			while rest > 0 do
				local h = math.min(rest, 1 / 90)
				rest -= h
				for key, goal in want :: any do
					pull(face[key], goal, if key == "jaw" then 240 else 130, 0.42, h)
				end
				chase(crown, at * TOP, 95, 0.3, h)
				chase(chin, at * CHIN, 60, 0.24, h)
				pull(squash, 0, 170, 0.2, h)
				pull(wave, 0, 120, 0.14, h)
			end
			local lagTop = at:VectorToObjectSpace(crown.x - at * TOP)
			local lagChin = at:VectorToObjectSpace(chin.x - at * CHIN)
			local jaw, brow = math.clamp(face.jaw.x, -0.1, 1.25), face.brow.x
			local shiver = face.shiver.x
			local buzz = function(seed: number): number
				return math.noise(now * 17, seed) * shiver
			end
			-- Дышит: медленно, а в ярости чаще. Вдох раздувает бока и поднимает макушку.
			local breath = 0.16 * math.sin(now * 1.9) + face.breath.x
			local long = face.stretch.x * 1.1 + breath * 0.35 + squash.x
			local wide = breath * 1.15 - squash.x * 1.1 - face.stretch.x * 0.5
			local bend = Vector3.new(
				math.clamp(lagTop.Z * 0.05, -0.32, 0.32),
				0,
				math.clamp(-lagTop.X * 0.05, -0.32, 0.32)
			)
			local chew = math.sin(now * 2.6) * 0.03
			for _, link in links do
				local name = link.name
				local move, turn = Vector3.zero, CFrame.identity
				if name == "Skull" then
					move = Vector3.new(buzz(1) * 0.5, squash.x * 0.5, buzz(4) * 0.4)
				elseif name == "Mantle1" or name == "Mantle2" or name == "Mantle3" then
					local k = tonumber(name:sub(7)) :: number
					move = Vector3.new(0, long * 0.8, 0)
					turn = CFrame.Angles(
						bend.X + math.sin(now * 1.3 - k * 0.9) * 0.035 + wave.x * 0.05 * k,
						0,
						bend.Z + math.sin(now * 1.0 - k * 1.1) * 0.045 + buzz(k * 3) * 0.1
					)
				elseif name == "BulgeL" or name == "BulgeR" then
					local side = if name == "BulgeR" then 1 else -1
					local ripple = math.sin(now * 5.2 + side) * 0.14 * (1 + math.abs(wave.x) * 4)
					move = Vector3.new(side * (wide * 1.5 + ripple), 0, -wide * 0.4)
				elseif name == "BrowL" or name == "BrowR" then
					local side = if name == "BrowR" then 1 else -1
					local twitch = math.max(0, math.noise(now * 1.7, side * 9) - 0.25) * 0.9
					move =
						Vector3.new(-side * 0.35 * brow, -0.95 * brow + 0.5 + twitch, -0.25 * brow)
					turn = CFrame.Angles(0, 0, side * 0.16 * brow)
				elseif name == "JawTop" then
					move = Vector3.new(buzz(7) * 0.3, 1.25 * jaw - 0.5, 0.2 * jaw)
					turn = CFrame.Angles(0.16 * jaw, 0, 0)
				elseif name == "JawLow" then
					move = Vector3.new(buzz(8) * 0.3, 0.75 - 3.3 * jaw + chew, 0.9 * jaw)
					turn = CFrame.Angles(-0.32 * jaw, 0, math.sin(now * 1.1) * 0.03)
				elseif name == "CheekL" or name == "CheekR" then
					local side = if name == "CheekR" then 1 else -1
					move = Vector3.new(side * (0.35 - 0.75 * jaw + 0.35 * wide), -0.7 * jaw, 0.2)
				elseif name:sub(1, 6) == "Tongue" then
					local k = tonumber(name:sub(7)) :: number
					local out = face.tongue.x
					move = Vector3.new(0, 0, if k == 1 then 1.8 - 2.4 * out else -1.1 * out)
					turn = CFrame.Angles(
						-0.24 * out + math.sin(now * 7 - k) * 0.22 * out,
						math.sin(now * 5.3 - k * 1.2) * (0.08 + 0.3 * out),
						0
					)
				elseif name:sub(1, 3) == "Fin" then
					local side = if name:sub(4, 4) == "R" then 1 else -1
					local far = if name:sub(5) == "2" then 1.3 else 1
					local flap = math.sin(now * (2.1 + 5 * shiver) - far) * (0.09 + 0.12 * shiver)
					turn = CFrame.Angles(0, -side * (0.42 - 0.75 * face.fins.x + flap) * far, 0)
						* CFrame.Angles(bend.X * 1.3, 0, bend.Z * 1.3 + side * flap * 0.5)
				else
					-- Борода: чем ближе к кончику, тем сильнее отстаёт.
					local side = if name:sub(6, 6) == "R" then 1 else -1
					local k = tonumber(name:sub(7, 7)) :: number
					local d = name:byte(8) - 96
					local swing = 0.05 + 0.035 * d
					local phase = k * 1.9 + side * 0.8
					local curl = math.sin(now * 1.6 + phase - d * 0.8) * (0.07 + 0.035 * d)
					turn = CFrame.Angles(
						math.clamp(-lagChin.Z * swing + lagChin.Y * swing * 0.6, -0.55, 0.55)
							+ curl
							+ 0.12 * jaw,
						0,
						math.clamp(lagChin.X * swing, -0.55, 0.55)
							+ math.sin(now * 1.2 + phase * 1.7 - d * 0.7) * 0.09
							+ side * face.fins.x * 0.1
					)
				end
				local before = link.parent
				local joint = if before
					then before.frame * CFrame.new(link.at - before.at)
					else CFrame.new(link.at)
				link.frame = joint * CFrame.new(move) * turn
			end
			place(at)
			if throat then
				local hot = math.clamp(face.throat.x + 0.06 * math.sin(now * 9), 0, 1.2)
				throat.Color = if hot < 0.7
					then COAL:Lerp(FIRE, hot / 0.7)
					else FIRE:Lerp(WHITE_HOT, math.min(1, (hot - 0.7) / 0.5))
			end
		end,
		jolt = function(power: number)
			squash.v = math.clamp(squash.v - 17 * power, -26, 26)
			wave.v = math.clamp(wave.v + 24 * power, -34, 34)
		end,
		glow = function(now: number, fury: number)
			local pulse = 0.72 + 0.28 * math.sin(now * (2 + 4 * fury))
			local tone = CALM:Lerp(FURY, fury)
			for _, part in glowing do
				part.Color = Color3.new(tone.R * pulse, tone.G * pulse, tone.B * pulse)
			end
		end,
		park = function()
			if not parked then
				parked = true
				for _, link in links do
					link.frame = CFrame.new(link.at)
				end
				settle(start)
				place(start)
			end
		end,
		skin = function(spot: CFrame): CFrame
			-- Лоб едет с мантией, скулы — с черепом.
			local link = if spot.Y > 9 then byName.Mantle1 else byName.Skull
			return link.world * link.rest:Inverse() * spot
		end,
		brow = function()
			return face.brow.x
		end,
	}
	head.park()
	return head
end

return KrakenHead
