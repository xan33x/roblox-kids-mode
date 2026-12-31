--!strict
-- Мимика жителя погружения: живые глаза и рот на костях (art/harbor/critter.py, live_eye; рот — octopus.py).
-- Глаза перескакивают с точки на точку, как настоящие, зрачок дышит и расширяется, блики остаются на
-- месте, веки моргают и щурятся, брови и рот меняют настроение. Что сейчас чувствует — решает DiveActors.

local SeaRig = require(script.Parent.SeaRig)

local SeaFace = {}

local rad, sin, pi = math.rad, math.sin, math.pi
local turn = SeaRig.turn
local rng = Random.new()
local Y = Vector3.yAxis
local SIDES: { [string]: number } = { R = 1, L = -1 }

-- Всё — доли: 0 спокойно, 1 до предела.
export type Mood = {
	pupil: number, -- 0 точка, 0.5 обычный, 1 во весь глаз
	lid: number, -- верхнее веко: −0.2 распахнуто, 1 закрыто
	low: number, -- нижнее веко: щурится от улыбки
	brow: number, -- брови: 1 высоко, −1 насуплены
	sad: number, -- наклон бровей и век: 1 жалобно, −1 решительно
	cock: number, -- одна бровь выше другой
	smile: number, -- углы рта: 1 улыбка, −1 грусть
	open: number, -- рот: 0 закрыт, 1 открыт
	round: number, -- рот буквой «О»
	wink: number, -- подмигивает правым глазом
}

local CALM: Mood = {
	pupil = 0.55,
	lid = 0.06,
	low = 0,
	brow = 0,
	sad = 0,
	cock = 0,
	smile = 0.4,
	open = 0.1,
	round = 0,
	wink = 0,
}

-- Настроение по слоям: { вес 0…1, что меняется }. Последний слой главнее.
export type Layer = { any }
function SeaFace.mood(layers: { Layer }): Mood
	local out = table.clone(CALM) :: any
	for _, layer in layers do
		local weight = layer[1] :: number
		for key, value in layer[2] :: { [string]: number } do
			out[key] += (value - out[key]) * weight
		end
	end
	return out
end

export type Face = {
	step: (dt: number, t: number, head: CFrame, goal: Vector3, mood: Mood) -> (),
	reset: () -> (),
}

-- look — исходный взгляд правого глаза, eye — радиус глаза в модели.
function SeaFace.new(rig: SeaRig.Rig, look: Vector3, eye: number): Face
	local size = rig.scale
	local now: { [string]: number } = {}
	local aim: Vector3? = nil -- куда глаза смотрят сейчас, в осях головы
	local dart, nextDart = Vector3.zero, 0
	local shutAt, twice = -1, false
	local nextBlink = 0.8

	local function reset()
		table.clear(now)
		aim, dart, nextDart = nil, Vector3.zero, 0
		shutAt, twice, nextBlink = -1, false, 0.8
	end

	-- Веко падает быстро, поднимается вдвое медленнее; иногда моргает дважды.
	local function blink(t: number): number
		if t < shutAt - 1 then
			shutAt = -1 -- начался новый заброс
			nextBlink = t + 0.6
		end
		if shutAt < 0 and t >= nextBlink then
			shutAt = t
			twice = rng:NextNumber() < 0.25
		end
		if shutAt < 0 then
			return 0
		end
		local x = t - shutAt
		if x > 0.19 then
			shutAt = -1
			nextBlink = t + (if twice then 0.07 else rng:NextNumber(1.1, 2.6))
			return 0
		end
		return if x < 0.07 then sin(x / 0.07 * pi / 2) else math.cos((x - 0.07) / 0.12 * pi / 2)
	end

	local function step(dt: number, t: number, head: CFrame, goal: Vector3, mood: Mood)
		local soft = 1 - math.exp(-13 * dt)
		for key, value in mood :: any do
			now[key] = (now[key] or value) + (value - (now[key] or value)) * soft
		end
		local m = (now :: any) :: Mood

		-- Взгляд прыгает: резко на новую точку, потом замирает с мелкой дрожью.
		if t >= nextDart or t < nextDart - 2 then
			nextDart = t + rng:NextNumber(0.22, 0.75)
			dart = rng:NextUnitVector() * rng:NextNumber(0.02, 0.085)
		end
		local to = head:PointToObjectSpace(goal).Unit + dart
		local was = aim or to
		if was:Angle(to) > rad(26) and shutAt < 0 and t > nextBlink - 0.9 then
			shutAt = t -- с быстрым переводом взгляда люди и звери моргают
			twice = false
		end
		local eyes = was:Lerp(to, 1 - math.exp(-24 * dt))
		aim = eyes

		local shut = blink(t)
		for side, k in SIDES do
			local rest = Vector3.new(look.X * k, look.Y, look.Z).Unit
			local across = Y:Cross(rest).Unit
			local gaze = SeaRig.gaze(rest, eyes, rad(31))
			turn(rig, "Eye" .. side, gaze)
			turn(rig, "Shine" .. side, CFrame.new():Lerp(gaze, 0.28))
			-- Зрачок — купол внутри глаза: чуть вперёд — и он шире.
			local wide = math.clamp(m.pupil + 0.05 * sin(t * 2.7) + 0.03 * sin(t * 6.1), 0, 1)
			turn(rig, "Pup" .. side, CFrame.new(rest * eye * size * (-0.036 + 0.068 * wide)))
			-- Веки идут за взглядом: смотрит вверх — верхнее приподнято.
			local pitch = math.asin(math.clamp((gaze * rest).Y, -1, 1))
			local wink = if k > 0 then m.wink else 0
			local lid = math.max(m.lid - 0.32 * pitch, shut, wink * 0.96)
			local low = math.max(m.low + 0.12 * pitch, wink * 0.9, shut * 0.25)
			local tilt = CFrame.fromAxisAngle(rest, rad(17) * m.sad * k)
			turn(rig, "Lid" .. side, tilt * CFrame.fromAxisAngle(across, rad(86) * lid))
			turn(rig, "Low" .. side, CFrame.fromAxisAngle(across, rad(-44) * low))
			-- Брови: внутренний и внешний край сами по себе.
			local lift = 0.20 * m.brow + 0.13 * m.cock * k - 0.10 * wink - 0.05 * shut
			turn(rig, "BrowA" .. side, CFrame.new(0, (lift + 0.15 * m.sad) * size, 0))
			turn(rig, "BrowB" .. side, CFrame.new(0, (lift - 0.09 * m.sad) * size, 0))
			-- Щёки поднимаются с улыбкой.
			local joy = math.max(m.smile, 0) + 0.7 * wink
			turn(
				rig,
				"Cheek" .. side,
				CFrame.new(0.03 * k * size, 0.11 * joy * size, -0.06 * joy * size)
			)
			local corner = m.smile + 0.5 * wink
			turn(
				rig,
				"Mouth" .. side,
				CFrame.new(
					k * (0.09 * math.max(corner, 0) - 0.18 * m.round) * size,
					((if corner > 0 then 0.10 else 0.24) * corner - 0.11 * m.round) * size,
					0.05 * math.max(corner, 0) * size
				)
			)
		end
		turn(rig, "MouthU", CFrame.new(0, 0.07 * m.round * size, 0))
		local shutMouth = 1 - m.open
		turn(rig, "MouthD", CFrame.new(0, 0.37 * shutMouth * size, -0.10 * shutMouth * size))
	end

	return { step = step, reset = reset }
end

return SeaFace
