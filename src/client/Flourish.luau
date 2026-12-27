--!strict
-- Трюки с удочкой, пока игра ждёт тапа (Controllers/Cast): подбросил в небо с вращением — поймал и
-- упёрся в выпад — раскрутил над головой, как пропеллер — снова упёрся. И по кругу, пока не тапнут.
-- Прообраз — выход стрелка в «Snipe For Animals» (владелец, 27.12.2026).
-- Тело двигает client/CastPose, удочку вне руки — client/RodBend (loose). Тапнул посреди трюка —
-- удочка сразу возвращается в кулак, ждать конца не нужно.

local CastPose = require(script.Parent.CastPose)
local RodBend = require(script.Parent.RodBend)
local RodModel = require(game:GetService("ReplicatedStorage").Shared.RodModel)
local Ui = require(script.Parent.Ui)

local Flourish = {}

export type Trick = {
	step: (dt: number) -> (),
	-- Хватит: удочка в руку, рыбак просто ждёт.
	stop: () -> (),
	-- За чем следить камере (середина удочки в мире) и насколько сильно, 0…1.
	focus: Vector3,
	watch: number,
	short: boolean, -- леска подмотана, чтобы поплавок не мотало
}

export type Sounds = { toss: () -> (), catch: () -> () }

local MIDDLE = Vector3.new(0, 0, -2.5) -- середина удочки: вокруг неё она и крутится
local BACK = 0.16 -- за сколько секунд удочка возвращается в руку после тапа
local TURNS = 2 -- сколько раз переворачивается в небе
-- На сколько студов взлетает и насколько камера летит следом. Первый раз — напоказ, дальше спокойнее:
-- ждать можно долго, и от камеры, которая всё время задирается, устаёшь.
local FIRST, LATER = { high = 6.2, watch = 1 }, { high = 3.4, watch = 0.6 }
local WHIRLS = 3 -- оборотов над головой

-- Что за чем: стойка, сколько длится, где удочка.
type Beat = { act: string, lasts: number, rod: string? }
local LOOP: { Beat } = {
	-- Один раз: потянулся к держателю за спиной, выхватил удочку и упёрся с ней в выпад.
	{ act = "reach", lasts = 0.3, rod = "back" },
	{ act = "fling", lasts = 0.36, rod = "draw" },
	{ act = "lunge", lasts = 0.95, rod = "catch" },
	{ act = "ready", lasts = 1.2 },
	{ act = "dip", lasts = 0.3 },
	{ act = "fling", lasts = 0.1 },
	{ act = "await", lasts = 0.95, rod = "toss" },
	{ act = "lunge", lasts = 1.1, rod = "catch" },
	{ act = "hold", lasts = 1.6 },
	{ act = "fling", lasts = 0.3 },
	{ act = "fling", lasts = 1.25, rod = "whirl" },
	{ act = "lunge", lasts = 1, rod = "catch" },
	{ act = "hold", lasts = 1.9 },
}

local ONCE = 4 -- сколько первых не повторяются

local function smooth(x: number): number
	x = math.clamp(x, 0, 1)
	return x * x * (3 - 2 * x)
end

-- double — двойник, rod — его гнущаяся удочка, tier — какая она, slot — где она за спиной.
function Flourish.new(
	body: CastPose.State,
	double: Model,
	rod: RodBend.Rod,
	tier: number,
	sounds: Sounds,
	slot: () -> CFrame
): Trick
	local root = double:FindFirstChild("HumanoidRootPart") :: BasePart
	-- Светлая дуга за кончиком, пока удочка летит.
	local tip = double:FindFirstChild("RodTip", true)
	local arc: Trail? = nil
	if tip and tip:IsA("Attachment") then
		local glow = RodModel.palette(tier).glow
		arc = Ui.new("Trail", {
			Attachment0 = tip,
			Attachment1 = Ui.new("Attachment", {
				Position = tip.Position + Vector3.new(0, 0, 0.7),
				Parent = tip.Parent,
			}),
			Lifetime = 0.28,
			LightEmission = 0.8,
			LightInfluence = 0,
			Color = ColorSequence.new(glow:Lerp(Ui.WHITE, 0.6), glow),
			Transparency = NumberSequence.new(0.25, 1),
			WidthScale = NumberSequence.new(1, 0.2),
			Enabled = false,
			Parent = tip.Parent,
		})
	end

	local index, age = 0, 0
	local throw = FIRST
	local start = CFrame.identity -- откуда удочка вылетела
	local stopped, stopAge = false, 0
	local last: CFrame? = nil -- где была, когда тапнули

	local self: Trick
	local function begin(i: number)
		index, age = i, 0
		local beat = LOOP[i]
		if beat.act == "hold" then
			throw = LATER
		end
		CastPose.set(body, if beat.act == "ready" then "hold" else beat.act)
		start = if beat.rod == "draw" then slot() else rod.held()
		self.short = beat.act ~= "hold" and beat.act ~= "lunge"
		if arc then
			arc.Enabled = beat.rod == "toss" or beat.rod == "whirl" or beat.rod == "draw"
		end
		if beat.rod == "toss" or beat.rod == "whirl" or beat.rod == "draw" then
			sounds.toss()
		elseif beat.rod == "catch" then
			sounds.catch()
			CastPose.thud(body, 0.75)
			rod.kick(11)
		end
	end

	-- Подбросил: середина летит дугой, вокруг неё удочка делает полные обороты лицом к камере.
	-- Прилетает туда, где кулак сейчас, поэтому поймать мимо нельзя.
	local function toss(u: number): CFrame
		local goal = rod.held()
		local turn = CFrame.fromAxisAngle(root.CFrame.LookVector, -u * math.pi * 2 * TURNS)
			* start.Rotation:Lerp(goal.Rotation, smooth(u))
		local middle = (start * MIDDLE):Lerp(goal * MIDDLE, smooth(u))
			+ Vector3.new(0, 4 * throw.high * u * (1 - u), 0)
		return CFrame.new(middle) * turn * CFrame.new(-MIDDLE)
	end

	-- Раскрутил над головой: удочка ложится плашмя, крутится и встаёт обратно. Пока ложится, её
	-- поднимает выше: иначе рукоять с катушкой проходит сквозь голову.
	local function whirl(u: number): CFrame
		local held = rod.held()
		local flat = smooth(math.min(u, 1 - u) / 0.2)
		local spin = CFrame.Angles(0, smooth((u - 0.14) / 0.72) * math.pi * 2 * WHIRLS, 0)
		local level = CFrame.lookAlong(Vector3.zero, root.CFrame.RightVector)
		local turn = spin * held.Rotation:Lerp(level, flat)
		-- Плашмя она крутится вокруг кулака почти серединой: так круг ровный.
		local at = held.Position + Vector3.new(0, 0.45 * flat + 0.8 * math.sin(flat * math.pi), 0)
		return CFrame.new(at) * turn * CFrame.new(-MIDDLE * 0.8 * flat)
	end

	self = {
		focus = rod.held() * MIDDLE,
		watch = 0,
		short = false,
		step = function(dt: number)
			if stopped then
				stopAge += dt
				local from = last
				if from and stopAge < BACK then
					rod.loose = from:Lerp(rod.held(), smooth(stopAge / BACK))
				else
					rod.loose, last = nil, nil
				end
				self.watch *= math.exp(-9 * dt)
				return
			end
			age += dt
			local beat = LOOP[index]
			if not beat or age >= beat.lasts then
				begin(if index >= #LOOP then ONCE + 1 else index + 1)
				beat = LOOP[index]
			end
			local u = math.clamp(age / beat.lasts, 0, 1)
			if beat.rod == "toss" then
				rod.loose = toss(u)
			elseif beat.rod == "whirl" then
				rod.loose = whirl(u)
			elseif beat.rod == "back" then
				rod.loose = slot()
			elseif beat.rod == "draw" then
				-- Дугой сбоку от плеча, чтобы не пройти сквозь тело.
				local out = root.CFrame.RightVector * 1.5 + Vector3.new(0, 0.5, 0)
				rod.loose = start:Lerp(rod.held(), smooth(u)) + out * math.sin(u * math.pi)
			else
				rod.loose = nil
			end
			local want = if beat.rod == "toss"
				then throw.watch
				elseif beat.act == "fling" then 0.4 * throw.watch
				else 0
			self.watch += (want - self.watch) * (1 - math.exp(-7 * dt))
			self.focus = (rod.loose or rod.held()) * MIDDLE
		end,
		stop = function()
			if stopped then
				return
			end
			stopped, stopAge = true, 0
			last = rod.loose
			self.short = false
			if arc then
				arc.Enabled = false
			end
			CastPose.set(body, "hold")
		end,
	}
	begin(1)
	rod.loose = slot()
	return self
end

return Flourish
