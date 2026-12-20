--!strict
-- Полёт фруктов в трюке «нарезка»: где каждая половинка в момент t. Только расчёт, без моделей.
-- Координаты — от места хинкаля в начале трюка: он смотрит в -Z, земля — y = 0.

local Hinkal = require(script.Parent.Hinkal)

export type Half = { cframe: CFrame, scale: number }
export type Fruit = { kind: string, shown: boolean, cut: boolean, halves: { Half } }

local SLICE = Hinkal.SLICE
local GRAVITY = 42
local FLY = 0.7 -- сколько летит до места, где зависнет
local GONE = SLICE.duration - 0.55

-- center — середина половинки от середины целого фрукта (печатает art/props/fruits/build.py).
type Info = { center: Vector3, rest: number, flat: boolean }
local INFO: { [string]: Info } = {
	Apple = { center = Vector3.new(-0.2302, 0.1005, 0), rest = 0.24, flat = false },
	Banana = { center = Vector3.new(-0.388, -0.0484, 0), rest = 0.21, flat = true },
	Peach = { center = Vector3.new(-0.1726, 0.0452, 0), rest = 0.21, flat = false },
	Melon = { center = Vector3.new(-0.4, 0, 0), rest = 0.4, flat = false },
}

-- Куда придётся удар: точка, нормаль разреза, направление клинка.
-- Посчитано проигрыванием FruitSlice: Hinkal.blade(body, 1.65) в моменты SLICE.cuts;
-- нормаль — поперёк клинка и его хода.
type Mark = { kind: string, at: Vector3, normal: Vector3, blade: Vector3 }
local MARKS: { Mark } = {
	{
		kind = "Apple",
		at = Vector3.new(2.72, 3.51, -2.33),
		normal = Vector3.new(0.84, -0.39, 0.38),
		blade = Vector3.new(0.26, -0.33, -0.91),
	},
	{
		kind = "Banana",
		at = Vector3.new(0.66, 3.12, -3.16),
		normal = Vector3.new(0.90, 0.40, -0.18),
		blade = Vector3.new(-0.21, 0.04, -0.98),
	},
	{
		kind = "Peach",
		at = Vector3.new(-0.73, 4.68, -3.38),
		normal = Vector3.new(0.75, -0.33, -0.57),
		blade = Vector3.new(-0.45, 0.38, -0.81),
	},
	{
		kind = "Melon",
		at = Vector3.new(-2.51, 4.95, -1.93),
		normal = Vector3.new(0.47, 0.87, 0.17),
		blade = Vector3.new(-0.84, 0.50, -0.22),
	},
	{
		kind = "Banana",
		at = Vector3.new(-3.29, 3.63, -0.95),
		normal = Vector3.new(0.12, -0.99, 0),
		blade = Vector3.new(-0.99, -0.12, -0.10),
	},
	{
		kind = "Melon",
		at = Vector3.new(3.48, 3.57, -0.27),
		normal = Vector3.new(0.24, 0.95, -0.19),
		blade = Vector3.new(0.97, -0.25, -0.04),
	},
	{
		kind = "Apple",
		at = Vector3.new(-1.83, 3.47, -2.95),
		normal = Vector3.new(0.02, 0.92, -0.40),
		blade = Vector3.new(-0.54, -0.33, -0.77),
	},
	{
		kind = "Peach",
		at = Vector3.new(3.50, 4.80, 0.28),
		normal = Vector3.new(0.26, 0.95, -0.16),
		blade = Vector3.new(0.96, -0.25, 0.11),
	},
}

local Fruits = { COUNT = #MARKS, FLY = FLY }

local HALF_TURN = CFrame.Angles(0, math.pi, 0)
local smooth = function(a: number, b: number, x: number): number
	local t = math.clamp((x - a) / (b - a), 0, 1)
	return t * t * (3 - 2 * t)
end

-- Фрукт стоит хвостиком вверх, насколько позволяет разрез; ось X — поперёк разреза.
local POSES: { CFrame } = {}
for i, mark in MARKS do
	local n = mark.normal.Unit
	local up = if math.abs(n.Y) < 0.85 then Vector3.yAxis else -mark.blade
	up = (up - n * up:Dot(n)).Unit
	POSES[i] = CFrame.fromMatrix(Vector3.zero, n, up)
end

-- Плоскость разреза: X — поперёк, Z — вдоль клинка.
function Fruits.plane(i: number): CFrame
	local mark = MARKS[i]
	return CFrame.fromMatrix(mark.at, mark.normal, mark.blade:Cross(mark.normal), mark.blade)
end

function Fruits.at(i: number, t: number): Fruit
	local mark = MARKS[i]
	local info = INFO[mark.kind]
	local toss, cut, goal = SLICE.tosses[i], SLICE.cuts[i], mark.at
	local u = math.clamp((t - toss) / FLY, 0, 1)
	local ease = 1 - (1 - u) ^ 2
	local hand = Vector3.new(if goal.X > 0 then 1.1 else -1.1, 2, -1.2)
	-- Взлетает выше своего места и опускается на него.
	local drift = 0.1 * math.sin((t - cut) * 1.7) * u + 3 * u * (1 - u)
	local middle = hand:Lerp(goal, ease) + Vector3.new(0, drift, 0)
	local scale = smooth(toss - 0.02, toss + 0.22, t) * (1 - smooth(GONE, GONE + 0.45, t))

	-- К удару фрукт поворачивается срезом вдоль клинка.
	local left = math.max(0, cut - t)
	local tumble = 0.45 * left + 10 * (1 - u) ^ 2
	local pose = POSES[i] * CFrame.Angles(tumble * 0.6, tumble, 0)
	local apart = Vector3.new(mark.normal.X, 0, mark.normal.Z)
	local along = Vector3.new(mark.blade.X, 0, mark.blade.Z)
	apart = (apart + along * (1 - apart.Magnitude)).Unit

	local halves: { Half } = {}
	for side = 1, 2 do
		local m = if side == 1 then -1 else 1
		local turn = if side == 1 then pose else pose * HALF_TURN
		local since = math.max(0, t - cut)
		-- В слоу-мо половинки еле расходятся, потом падают по-настоящему.
		local slow = math.min(since, math.max(0, SLICE.fall - cut))
		local gap = pose.XVector * m * (0.16 * smooth(0, 0.07, since) + 0.4 * (1 - math.exp(-slow)))
		local place = middle + turn * info.center + gap
		local rotation = turn.Rotation * CFrame.Angles(0, 0, 0.5 * slow)
		if t > SLICE.fall then
			local fallen = t - SLICE.fall
			local rest = info.rest
			local land = math.sqrt(2 * math.max(0.1, place.Y - rest) / GRAVITY)
			local travel = math.min(fallen, land) + 0.45 * smooth(land, land + 0.7, fallen)
			local y
			if fallen < land then
				y = place.Y - 0.5 * GRAVITY * fallen * fallen
			else
				local hop = math.clamp((fallen - land) / 0.34, 0, 1)
				y = rest + 2.4 * hop * (1 - hop)
			end
			-- Ложится срезом вверх, банан — на бок.
			local final = CFrame.Angles(0, i * 1.9 + side * 2.4, 0)
				* (
					if info.flat
						then CFrame.Angles(math.pi / 2, 0, 0)
						else CFrame.Angles(0, 0, math.pi / 2)
				)
			rotation = rotation:Lerp(final, smooth(0, land + 0.18, fallen))
			place = Vector3.new(place.X, y, place.Z) + apart * m * 1.6 * travel
		end
		halves[side] = { cframe = CFrame.new(place) * rotation, scale = math.max(scale, 0.02) }
	end
	return {
		kind = mark.kind,
		shown = t >= toss - 0.02 and t < GONE + 0.45,
		cut = t >= cut,
		halves = halves,
	}
end

return Fruits
