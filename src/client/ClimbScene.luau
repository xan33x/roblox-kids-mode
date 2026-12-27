--!strict
-- Подъём с яйцом обратно сквозь все биомы (Controllers/Cast, сразу после поклёвки). Удочка тянет
-- рывками: на каждый рывок мир дёргается вниз, а из яйца вылетает икс и вливается в общий счёт
-- (HaulScene.begin). Счётчик метров бежит к нулю, биомы сменяются в обратном порядке, в углу видно,
-- как тянет рыбак (client/AnglerView). Кончается у самой поверхности, дальше — HaulScene.play.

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
	pace: () -> number, -- во сколько раз быстрее: палец на экране
	tug: (power: number) -> (), -- рыбак дёрнул
	enter: (zone: number) -> (), -- название биома, вспышка
	meters: (depth: number) -> (),
}

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

function ClimbScene.play(stage: Stage)
	local camera = workspace.CurrentCamera
	local score = stage.score
	local egg = stage.egg
	local seconds = stage.seconds
	local spent = 0 -- сколько подъёма пройдено, с учётом ускорения
	local clock = 0
	local zone = stage.zone
	local ground, turn = stage.ground, stage.turn
	local chips = score.left()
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

	-- Иксы лежат на пути равномерно; последний — чуть раньше поверхности.
	local function mark(i: number): number
		return 0.04 + 0.86 * i / math.max(1, chips)
	end

	stage.view(function(dt: number)
		dt = math.min(dt, 0.1)
		local pace = stage.pace()
		clock += dt
		heave *= math.exp(-3.6 * dt)
		-- Не обгоняем иксы: каждому нужно время, чтобы его прочли.
		local limit = if fired < chips then mark(fired + 1) * seconds + 0.02 else seconds
		spent = math.min(spent + dt * pace * (0.72 + 0.7 * heave), limit)
		local u = spent / seconds
		if fired < chips and u >= mark(fired + 1) - 0.001 and clock - chipAt >= H.ChipGap then
			fired += 1
			chipAt = clock
			local power = score.step(DiveScene.Origin, egg)
			pull(power)
			if power > 0.35 then
				ScreenFx.shake(0.4 * power)
			end
		elseif clock - tugAt > HEAVE / pace then
			pull(0.15)
		end

		local depth = if u >= 1 then 0 else Fishing.depthAt(stage.depth, 1 - u)
		stage.meters(depth)
		local now = math.min(Fishing.zoneFor(depth), zone)
		if now < zone then
			zone = now
			DiveScene.rise(zone)
			stage.enter(zone)
			pull(0.5)
		end

		local start = smooth(clock / 0.5)
		local speed = (95 + 130 * heave) * start * pace
		ground -= speed * dt
		if ground > -190 then
			stage.nest.place(ground)
		end
		DiveScene.step(dt, -speed, zone, clock)
		DiveScene.mood(zone, 1 - math.exp(-5 * dt))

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
		camera.CFrame = camera.CFrame:Lerp(aim, 1 - math.exp(-6 * dt))
		camera.FieldOfView += (62 + 12 * heave + 6 * (pace - 1) - camera.FieldOfView) * (1 - math.exp(
			-7 * dt
		))
		if u >= 1 and fired >= chips and clock - chipAt > 0.3 then
			over = true
		end
	end)
	while stage.alive() and not over do
		task.wait()
	end
end

return ClimbScene
