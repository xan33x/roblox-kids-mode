--!strict
-- Находки на полках ущелья в первых двух биомах: телефон, рюкзак с крабом, шлем, робот и другие. За одно
-- погружение ни одна вещь не встречается дважды: колода тасуется заново перед каждым нырком.
-- Вещи живые: телефон дрожит от звонка и пускает пузырьки из динамиков, краб выглядывает из дырки,
-- у робота моргают глаза, у фотоаппарата срабатывает вспышка. Модели — art/harbor/finds.py.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Skins = require(ReplicatedStorage.Shared.Skins)
local Sprites = require(script.Parent.Sprites)

local DiveFinds = {}

local sin, pi = math.sin, math.pi
local rng = Random.new()

export type Find = {
	name: string,
	-- at — рамка полки, near — насколько вещь близко к крючку по высоте, студов.
	step: (at: CFrame, t: number, near: number) -> (),
	free: () -> (), -- вернуть в запас
}

type Body = {
	model: Model,
	rest: CFrame,
	glow: { { part: BasePart, color: Color3 } },
	jets: { ParticleEmitter },
	crab: { model: Model, rest: CFrame }?,
	busy: boolean,
	was: number, -- прошлый звонок: пузырьки пускаем один раз на каждый
}

local SCALE = 1.5
local GLOW: { [string]: Color3 } = {
	find_phone = Color3.fromRGB(90, 255, 150),
	find_camera = Color3.fromRGB(255, 250, 220),
	find_robot = Color3.fromRGB(110, 240, 255),
	find_submarine = Color3.fromRGB(255, 224, 120),
}
-- Откуда идут пузырьки: точка на модели, куда, штук в секунду (0 — только залпом), размер.
type Jet = { at: Vector3, way: Vector3, rate: number, size: number }
local JETS: { [string]: { Jet } } = {
	find_phone = {
		{
			at = Vector3.new(-0.4, 5.5, -0.35),
			way = Vector3.new(-0.2, 1, 0.5),
			rate = 0,
			size = 0.42,
		},
		{ at = Vector3.new(0, 0.35, 0.45), way = Vector3.new(0, 0.5, 1), rate = 0, size = 0.42 },
	},
	find_helmet = {
		{ at = Vector3.new(0, 4.6, 0.6), way = Vector3.new(0, 1, 0.2), rate = 5, size = 0.4 },
	},
	find_teapot = {
		{ at = Vector3.new(2.7, 3, 0), way = Vector3.new(0.35, 1, 0), rate = 9, size = 0.34 },
	},
	find_submarine = {
		{ at = Vector3.new(-2.7, 1.3, 0.3), way = Vector3.new(-1, 0.5, 0), rate = 11, size = 0.36 },
	},
	find_bottle = {
		{ at = Vector3.new(0, 3, 0), way = Vector3.yAxis, rate = 4, size = 0.3 },
	},
}
-- Середина дырки в рюкзаке: там сидит краб.
local HOLE = CFrame.new(0.62, 1.55, 0.95)

local NAMES = {
	"find_phone",
	"find_backpack",
	"find_sneaker",
	"find_robot",
	"find_helmet",
	"find_teapot",
	"find_clock",
	"find_submarine",
	"find_board",
	"find_camera",
	"find_ukulele",
	"find_bottle",
	"find_anchor",
}

local store: { [string]: Body } = {}
local deck: { string } = {}
local drawn = 0

local function body(name: string): Body?
	local ready = store[name]
	if ready then
		return ready
	end
	local model = Skins.place(name, CFrame.identity, workspace, SCALE)
	if not model then
		return nil
	end
	model.Parent = nil
	local made: Body = {
		model = model,
		rest = model:GetPivot(),
		glow = {},
		jets = {},
		crab = nil,
		busy = false,
		was = -1,
	}
	local root: BasePart? = nil
	for _, inst in model:GetDescendants() do
		if inst:IsA("BasePart") then
			inst.CastShadow = false
			root = root or inst
			if inst.Name == "Glow" then
				for _, child in inst:GetChildren() do
					child:Destroy()
				end
				local color = GLOW[name] or Color3.new(1, 1, 1)
				inst.Material, inst.Color = Enum.Material.Neon, color
				table.insert(made.glow, { part = inst, color = color })
			end
		end
	end
	for _, jet in JETS[name] or {} do
		if root then
			local spot = Instance.new("Attachment")
			spot.Parent = root
			spot.WorldCFrame = CFrame.lookAt(jet.at * SCALE, jet.at * SCALE + jet.way)
			table.insert(
				made.jets,
				Sprites.emitter(spot, "bubble", {
					Enabled = jet.rate > 0,
					Rate = jet.rate,
					LockedToPart = true, -- полка летит мимо быстро: пузырьки летят вместе с ней
					EmissionDirection = Enum.NormalId.Front,
					Lifetime = NumberRange.new(0.5, 1),
					Speed = NumberRange.new(4, 9),
					SpreadAngle = Vector2.new(20, 20),
					Acceleration = Vector3.new(0, 9, 0),
					Color = ColorSequence.new(Color3.fromRGB(235, 250, 255)),
					Size = Sprites.swell(jet.size * SCALE),
				})
			)
		end
	end
	if name == "find_backpack" then
		local crab = Skins.place("find_crab", CFrame.identity, model, SCALE)
		if crab then
			for _, inst in crab:GetDescendants() do
				if inst:IsA("BasePart") then
					inst.CastShadow = false
				end
			end
			made.crab = { model = crab, rest = crab:GetPivot() }
		end
	end
	store[name] = made
	return made
end

-- Перед нырком: колода заново. Телефон и рюкзак выпадают, когда вода уже прозрачная, а крючок ещё
-- не разогнался мимо первых полок.
function DiveFinds.shuffle(first: number)
	table.clear(deck)
	for _, name in NAMES do
		table.insert(deck, name)
	end
	rng:Shuffle(deck)
	for i, name in { "find_phone", "find_backpack" } do
		local from = table.find(deck, name) or 1
		table.remove(deck, from)
		table.insert(deck, math.min(first + (i - 1) * 2, #deck + 1), name)
	end
	drawn = 0
end

-- Собирает модели заранее, по одной за кадр.
function DiveFinds.prepare()
	for _, name in NAMES do
		body(name)
		task.wait()
	end
end

function DiveFinds.draw(parent: Instance): Find?
	if #deck == 0 then
		DiveFinds.shuffle(3)
	end
	local name, made = "", nil :: Body?
	for _ = 1, #deck do
		drawn = drawn % #deck + 1
		name = deck[drawn]
		local found = body(name)
		if found and not found.busy then
			made = found
			break
		end
	end
	local thing = made
	if not thing then
		return nil
	end
	thing.busy = true
	thing.model.Parent = parent
	local seed = rng:NextNumber(0, 5)
	local slope = CFrame.Angles(0, rng:NextNumber(-0.25, 0.25), 0)
	return {
		name = name,
		step = function(at, t, near)
			local now = t + seed
			local frame = at * slope
			if name == "find_phone" then
				-- Два звонка подряд, потом пауза: дрожит всем корпусом и ползёт по камню.
				local beat = now % 1.7
				local ring = if beat < 0.5 then 1 elseif beat > 0.68 and beat < 1.18 then 1 else 0
				local call = math.floor(now / 1.7) * 2 + (if beat > 0.6 then 1 else 0)
				frame = frame
					* CFrame.new(
						ring * 0.10 * sin(now * 95),
						ring * 0.07 * math.abs(sin(now * 71)),
						0
					)
					* CFrame.Angles(
						ring * 0.02 * sin(now * 83),
						ring * 0.05 * sin(now * 61),
						ring * 0.045 * sin(now * 101)
					)
				if ring > 0 and call ~= thing.was and near < 60 then
					thing.was = call
					for _, jet in thing.jets do
						jet:Emit(11)
					end
				end
				for _, light in thing.glow do
					light.part.Color = light.color:Lerp(Color3.new(1, 1, 1), 0.35 * ring)
				end
			elseif name == "find_robot" then
				local blink = if now % 2.3 < 0.14 then 0.12 else 1
				for _, light in thing.glow do
					light.part.Color = Color3.new(0.02, 0.06, 0.1):Lerp(light.color, blink)
				end
			elseif name == "find_camera" then
				-- Вспышка раз в две секунды с лишним, гаснет плавно.
				local k = math.exp(-(now % 2.4) * 7)
				for _, light in thing.glow do
					light.part.Color = Color3.fromRGB(150, 160, 170):Lerp(light.color, k)
				end
			elseif name == "find_submarine" then
				frame = frame
					* CFrame.new(0, 0.1 * sin(now * 1.7), 0)
					* CFrame.Angles(0, 0, 0.03 * sin(now * 1.4))
			elseif name == "find_bottle" or name == "find_board" or name == "find_ukulele" then
				frame = frame * CFrame.Angles(0.02 * sin(now * 1.2), 0, 0.03 * sin(now * 1.5))
			end
			local base = frame * thing.rest
			thing.model:PivotTo(base)
			local crab = thing.crab
			if crab then
				-- Выглянул, осмотрелся, испугался и спрятался.
				local beat = now % 2.6
				local out = math.clamp(beat / 0.35, 0, 1)
					* (1 - math.clamp((beat - 1.9) / 0.14, 0, 1))
				out = out * out * (3 - 2 * out)
				local look = sin(math.clamp((beat - 0.5) / 1.2, 0, 1) * pi * 2)
				local hole = CFrame.new(HOLE.Position * SCALE)
				crab.model:PivotTo(
					frame
						* hole
						* CFrame.new(
							look * 0.12 * SCALE,
							(0.05 * sin(now * 9) * out - 0.1 * (1 - out)) * SCALE,
							(-1.05 + 1.15 * out) * SCALE
						)
						* CFrame.Angles(0, look * 0.45, 0.1 * look)
						* crab.rest
				)
			end
		end,
		free = function()
			thing.busy = false
			thing.model.Parent = nil
		end,
	}
end

return DiveFinds
