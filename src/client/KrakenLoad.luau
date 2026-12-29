--!strict
-- Сцена заряжания (один-два раза за бой, Config.Kraken.Load секунд): боец подбрасывает ружьё, ловит,
-- камера летит к патронташу, нужный патрон выскакивает, вертится перед камерой и ложится в ствол.
-- Здесь только расписание и кадры; ружьё ведёт client/GunPose, патрон — client/KrakenShells, всё
-- вместе — Controllers/KrakenFight. k — секунды от начала сцены.

local Config = require(game:GetService("ReplicatedStorage").Shared.Config)
local GunPose = require(script.Parent.GunPose)

local KrakenLoad = {}

KrakenLoad.Long = Config.Kraken.Load
KrakenLoad.Catch = 0.6 -- поймал ружьё
KrakenLoad.Pop = 0.98 -- патрон вылетел из зажимов
KrakenLoad.Seat = 1.84 -- лёг в лоток
KrakenLoad.Lock = 2.02 -- затвор закрыт
KrakenLoad.Leap = KrakenLoad.Long - 0.34 -- дальше кадр ведёт прыжок

local function smooth(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
end

function KrakenLoad.stance(stance: GunPose.State, k: number)
	stance.toss = math.clamp((k - 0.04) / (KrakenLoad.Catch - 0.04), 0, 1)
	stance.show = smooth((k - 0.5) / 0.35) * (1 - smooth((k - 2.02) / 0.22))
	-- Поймал — ружьё тянет руки вниз.
	stance.kick = 0.35
		* math.exp(-9 * math.max(0, k - KrakenLoad.Catch))
		* (if k > KrakenLoad.Catch then 1 else 0)
	stance.crouch = 0.12 + 0.3 * math.exp(-7 * math.abs(k - KrakenLoad.Catch))
	stance.tuck = 0
end

-- Насколько отведён затвор: открылся под патрон и захлопнулся за ним.
function KrakenLoad.bolt(k: number): number
	return smooth((k - 1.5) / 0.14) * (1 - smooth((k - KrakenLoad.Seat - 0.06) / 0.12))
end

-- Где патрон на своём пути (KrakenShells.path) и сколько оборотов сделал. Перед вылетом дрожит.
function KrakenLoad.feed(k: number): (number, number)
	local spin = 2.2 * smooth((k - KrakenLoad.Pop) / 0.75)
	if k < KrakenLoad.Pop then
		return 0.018 * smooth((k - 0.72) / 0.1) * (0.5 + 0.5 * math.sin(k * 95)), 0
	elseif k < 1.16 then
		return 0.25 * (1 - (1 - (k - KrakenLoad.Pop) / 0.18) ^ 2), spin
	elseif k < 1.56 then
		return 0.4, spin
	elseif k < KrakenLoad.Seat then
		return 0.6 + 0.28 * (k - 1.56) / (KrakenLoad.Seat - 1.56), spin
	end
	return 0.88 + 0.12 * math.clamp((k - KrakenLoad.Seat) / 0.14, 0, 1), spin
end

-- Свет патрона бежит от лотка к дулу.
function KrakenLoad.glow(k: number): number
	return smooth((k - KrakenLoad.Seat - 0.08) / 0.36)
end

-- Кадр: куда встать, угол, как быстро ехать и имя кадра. gun — ружьё, shell — патрон, home — боец.
function KrakenLoad.shot(
	k: number,
	gun: CFrame,
	shell: CFrame,
	home: CFrame
): (CFrame, number, number, string)
	local ahead = (home.LookVector * Vector3.new(1, 0, 1)).Unit
	local left = Vector3.new(0, 1, 0):Cross(ahead)
	if k < KrakenLoad.Catch - 0.06 then
		-- Снизу сбоку: ружьё взлетает над головой.
		local u = k / KrakenLoad.Catch
		local eye = home.Position
			+ ahead * (5.6 - 1.2 * u)
			+ left * (4.6 - 1.2 * u)
			- Vector3.new(0, 1.7, 0)
		return CFrame.lookAt(
			eye,
			home.Position + Vector3.new(0, 1.7 + 0.9 * math.sin(u * math.pi), 0)
		),
			58,
			12,
			"toss"
	end
	-- Ось кадра не дрожит вместе с дыханием: только место и направление ствола.
	local axis = CFrame.lookAlong(gun.Position, gun.LookVector)
	local function at(x: number, y: number, z: number): Vector3
		return axis * Vector3.new(x, y, z)
	end
	if k < KrakenLoad.Pop then
		local u = smooth((k - KrakenLoad.Catch) / 0.36)
		return CFrame.lookAt(
			at(-3.5 + 1.1 * u, 0.7 + 0.75 * u, 0.95 - 1.45 * u),
			at(-0.35, 0.02, -0.06)
		),
			50 - 9 * u,
			13,
			"clip"
	elseif k < 1.56 then
		local u = (k - KrakenLoad.Pop) / 0.58
		return CFrame.lookAt(
			at(-3.15 + 0.3 * u, 1.5 + 0.1 * u, -0.8 - 0.3 * u),
			shell.Position:Lerp(at(-0.5, 0.2, -0.2), 0.12)
		),
			40 - 7 * u,
			12,
			"shell"
	elseif k < KrakenLoad.Seat + 0.1 then
		return CFrame.lookAt(at(-2, 1.75, -1.75), at(0, 0.3, -0.55)), 50, 14, "seat"
	end
	-- Вдоль ствола за светом, к плечу.
	local u = smooth((k - KrakenLoad.Seat - 0.1) / 0.35)
	return CFrame.lookAt(at(-1.9 - 0.9 * u, 1.2 + 0.2 * u, 0.9 + 1.6 * u), at(0, 0.4, -2.2 - 2 * u)),
		56 + 8 * u,
		11,
		"ready"
end

return KrakenLoad
