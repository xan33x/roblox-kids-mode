--!strict
-- Полёт фруктов в трюке «нарезка»: где каждая половинка в момент t. Только расчёт, без моделей.
-- Координаты — от места хинкаля в начале трюка: он смотрит в -Z, земля — y = 0.

local Hinkal = require(script.Parent.Hinkal)

export type Half = { cframe: CFrame, scale: number }
export type Fruit = { kind: string, shown: boolean, cut: boolean, halves: { Half } }

local SLICE = Hinkal.SLICE
local GRAVITY = 42
local FLY = 0.55 -- сколько летит до места, где зависнет
local HAND = Vector3.new(-1.25, 1.7, -1.2)
local GONE = SLICE.duration - 0.55

-- center — середина половинки от середины целого фрукта (печатает art/props/fruits/build.py).
type Info = { kind: string, center: Vector3, up: number, rest: number, flat: boolean }
local INFO: { Info } = {
	{
		kind = "Apple",
		center = Vector3.new(-0.2367, 0.1122, 0),
		up = 0.25,
		rest = 0.24,
		flat = false,
	},
	{
		kind = "Banana",
		center = Vector3.new(-0.3811, -0.0528, 0),
		up = -0.2,
		rest = 0.21,
		flat = true,
	},
	{ kind = "Peach", center = Vector3.new(-0.21, 0.0348, 0), up = 0.3, rest = 0.21, flat = false },
	{ kind = "Melon", center = Vector3.new(-0.4, 0, 0), up = -0.1, rest = 0.4, flat = false },
}

local Fruits = { COUNT = #INFO, FLY = FLY }

local HALF_TURN = CFrame.Angles(0, math.pi, 0)
local smooth = function(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

-- Место в воздухе: как раз на пути клинка.
local function spot(i: number): (CFrame, Vector3)
	local facing = CFrame.Angles(0, math.rad(SLICE.turns[i]), 0)
	return facing, facing * Vector3.new(1.25, 2.95 + INFO[i].up, -2.45)
end

function Fruits.at(i: number, t: number): Fruit
	local info = INFO[i]
	local toss, cut = SLICE.tosses[i], SLICE.cuts[i]
	local facing, goal = spot(i)
	local u = math.clamp((t - toss) / FLY, 0, 1)
	local ease = 1 - (1 - u) ^ 2
	local drift = 0.1 * math.sin((t - toss) * 1.7) * u
	local middle = Vector3.new(
		HAND.X + (goal.X - HAND.X) * ease,
		HAND.Y + (goal.Y - HAND.Y) * ease + drift,
		HAND.Z + (goal.Z - HAND.Z) * ease
	)
	local scale = smooth(toss - 0.02, toss + 0.22, t) * (1 - smooth(GONE, GONE + 0.45, t))

	-- К удару фрукт поворачивается срезом вдоль клинка; арбуз рубят поперёк.
	local left = math.max(0, cut - t)
	local tumble = 0.45 * left + 5 * (1 - u) ^ 2
	local pose = facing
		* (if info.kind == "Melon" then CFrame.Angles(0, 0, math.pi / 2) else CFrame.identity)
		* CFrame.Angles(tumble * 0.6, tumble, 0)

	local halves: { Half } = {}
	for side = 1, 2 do
		local m = if side == 1 then -1 else 1
		local turn = if side == 1 then pose else pose * HALF_TURN
		local since = math.max(0, t - cut)
		-- В слоу-мо половинки еле расходятся, потом падают по-настоящему.
		local slow = math.min(since, math.max(0, SLICE.fall - cut))
		local gap = pose.XVector * m * (0.07 * smooth(0, 0.08, since) + 0.16 * slow)
		local place = middle + turn * info.center + gap
		local rotation = turn.Rotation * CFrame.Angles(0, 0, 0.35 * slow)
		if t > SLICE.fall then
			local fallen = t - SLICE.fall
			local rest = info.rest
			local land = math.sqrt(2 * math.max(0.1, place.Y - rest) / GRAVITY)
			local spread = facing.XVector * m
			local travel = math.min(fallen, land) + 0.45 * smooth(land, land + 0.7, fallen)
			local y
			if fallen < land then
				y = place.Y - 0.5 * GRAVITY * fallen * fallen
			else
				local hop = math.clamp((fallen - land) / 0.3, 0, 1)
				y = rest + 1.6 * hop * (1 - hop)
			end
			-- Ложится срезом вверх, банан — на бок.
			local yaw = CFrame.Angles(0, i * 1.9 + side * 2.4, 0)
			local final = yaw
				* (
					if info.flat
						then CFrame.Angles(math.pi / 2, 0, 0)
						else CFrame.Angles(0, 0, math.pi / 2)
				)
			rotation = rotation:Lerp(final, smooth(0, land + 0.18, fallen))
			place = Vector3.new(place.X, y, place.Z)
				+ Vector3.new(spread.X, 0, spread.Z) * 1.5 * travel
		end
		halves[side] = { cframe = CFrame.new(place) * rotation, scale = math.max(scale, 0.02) }
	end
	return {
		kind = info.kind,
		shown = t >= toss - 0.02 and t < GONE + 0.45,
		cut = t >= cut,
		halves = halves,
	}
end

return Fruits
