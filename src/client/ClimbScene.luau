--!strict
-- Подъём с яйцом обратно сквозь все биомы (Controllers/Cast, сразу после поклёвки). Крючок рвётся
-- вверх рывками: на каждый рывок мир дёргается вниз, а из яйца вылетает икс и вливается в общий счёт
-- (HaulScene.begin). Скорость сама: бросок в начале, дальше почти ровно (Fishing.rush).
-- Навстречу летят подарки ×2 (client/GiftCatch). Счётчик метров бежит к нулю, биомы сменяются в
-- обратном порядке. Кончается у самой поверхности, дальше — HaulScene.play.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local DiveScene = require(script.Parent.DiveScene)
local Egg = require(script.Parent.Egg)
local Fishing = require(game:GetService("ReplicatedStorage").Shared.Fishing)
local HaulScene = require(script.Parent.HaulScene)
local Lure = require(script.Parent.Lure)
local ScreenFx = require(script.Parent.ScreenFx)

local ClimbScene = {}

local H = Config.Haul
local HEAVE = 1.05 -- рывок не реже, даже если иксы кончились

export type Stage = {
	egg: Egg.Egg,
	size: number, -- размер яйца
	turn: number, -- как оно повёрнуто сейчас
	hook: Lure.Lure,
	nest: DiveScene.Nest,
	ground: number, -- где сейчас дно
	from: Vector3, -- где сейчас яйцо
	zone: number,
	depth: number,
	seconds: number,
	score: HaulScene.Score,
	alive: () -> boolean,
	view: (frame: (dt: number) -> ()) -> (),
	tug: (power: number) -> (), -- рывок
	enter: (zone: number, section: number, big: boolean) -> (), -- новая секция или биом
	meters: (depth: number) -> (),
	gifts: (clock: number, at: Vector3) -> (), -- кадр подарков: сколько секунд поднимаемся, где яйцо
}

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

function ClimbScene.play(stage: Stage)
	local camera = workspace.CurrentCamera
	local score = stage.score
	local egg = stage.egg
	local deep = stage.zone
	local clock = 0
	local ground, turn = stage.ground, stage.turn
	local chips = score.left()
	-- Много иксов — подъём чуть длиннее: каждый нужно успеть прочесть.
	local seconds = math.max(stage.seconds, chips * H.ChipGap / 0.86 + 0.3)
	local fired = 0
	local chipAt, tugAt = -10, 0
	local heave = 0 -- рывок: 1 и к нулю
	local over = false

	local function pull(power: number)
		heave = math.max(heave, 0.55 + 0.45 * power)
		tugAt = clock
		stage.tug(power)
	end
	pull(0.6)
	local lean, punch = 1, 0 -- ворота толкают камеру то вправо, то влево
	DiveScene.route({
		up = true,
		depth = stage.depth,
		zone = deep,
		seconds = seconds,
		entered = function(zone, section, big)
			lean, punch = -lean, if big then 1 else 0.5
			stage.enter(zone, section, big)
			pull(if big then 0.6 else 0.3)
		end,
	})

	stage.view(function(dt: number)
		dt = math.min(dt, 0.1)
		clock += dt
		heave *= math.exp(-3.6 * dt)
		local x = math.min(clock / seconds, 1)
		local u, rush = Fishing.rush(x, deep, true)
		-- Иксы вылетают через равное время; последний — чуть раньше поверхности.
		local due = (0.02 + 0.86 * (fired + 1) / math.max(1, chips)) * seconds
		if fired < chips and clock >= due and clock - chipAt >= H.ChipGap then
			fired += 1
			chipAt = clock
			local power = score.step(DiveScene.Origin, egg)
			pull(power)
			if power > 0.35 then
				ScreenFx.shake(0.4 * power)
			end
		elseif clock - tugAt > HEAVE then
			pull(0.15)
		end

		local depth = if u >= 1 then 0 else Fishing.depthAt(stage.depth, 1 - u)
		stage.meters(depth)
		local start = smooth(clock / 0.5)
		-- Наверх летим заметно быстрее, чем опускались.
		local speed = -DiveScene.step(dt, -(80 + 60 * rush + 90 * heave) * start, clock)
		ground -= speed * dt
		if ground > -190 then
			stage.nest.place(ground)
		end
		DiveScene.mood(1 - math.exp(-6 * dt))

		-- Яйцо рвётся вверх на каждый рывок и чуть отстаёт между ними.
		turn += dt * (0.7 + 2.4 * heave)
		local sway = Vector3.new(math.sin(clock * 1.9) * 1.3, math.sin(clock * 2.7) * 0.4, 0)
		local goal = DiveScene.Origin + sway * start + Vector3.new(0, 1.6 * heave, 0)
		local at = stage.from:Lerp(goal, start)
		local tilt = math.sin(clock * 2.6) * 0.14 + math.sin(clock * 21) * 0.05 * heave
		local size = stage.size * (1 - 0.07 * heave)
		egg.place(CFrame.new(at) * CFrame.Angles(0.1 * heave, turn, tilt), size)
		stage.hook.grip(
			CFrame.new(at) * CFrame.Angles(0, math.pi + math.sin(clock * 1.2) * 0.5, tilt),
			egg.height,
			size
		)

		-- Камера чуть снизу: сверху к яйцу бежит свет.
		local eye = DiveScene.Origin
			+ Vector3.new(6 * math.cos(clock * 0.45), -3.4 + 1.2 * math.sin(clock * 0.5), 25)
			+ Vector3.new(math.noise(clock * 9, 1), math.noise(clock * 9, 5), 0) * 0.5 * heave
		-- Яйцо чуть выше середины: под ним общий икс.
		local aim = CFrame.lookAt(eye, at + Vector3.new(0, 0.9, 0))
		punch *= math.exp(-3.6 * dt)
		aim *= CFrame.Angles(0, 0, 0.12 * punch * lean)
		camera.CFrame = camera.CFrame:Lerp(aim, 1 - math.exp(-8 * dt))
		camera.FieldOfView += (62 + 9 * heave + 4 * rush + 7 * punch - camera.FieldOfView) * (1 - math.exp(
			-7 * dt
		))
		stage.gifts(clock, at)
		if x >= 1 and fired >= chips and clock - chipAt > 0.3 then
			over = true
		end
	end)
	while stage.alive() and not over do
		task.wait()
	end
end

return ClimbScene
