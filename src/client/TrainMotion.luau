--!strict
-- Ритм тренировки у ведра: один на позу (TrainPose), удочку (Controllers/TrainRod) и камеру
-- (Controllers/TrainCamera), поэтому они двигаются вместе. Рывки присылает сервер
-- (Systems/Training); между ними здесь считается, где сейчас тело:
--   −0.2 — подался к ведру перед рывком, 0 — тянется вперёд, 1 — рванул на себя, 1.3 — выдернул предмет.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local TrainMotion = {}

local RISE = 0.2 -- секунд на сам рывок
local READY = -0.2 -- замах перед следующим рывком

type State = {
	tugAt: number,
	from: number, -- где было тело в начале рывка
	period: number, -- секунд между рывками: с кнопкой ×2 вдвое меньше
	big: boolean, -- этим рывком выдернут предмет
	count: number,
	aim: Vector3?, -- куда на самом деле смотрит удочка (пишет Controllers/TrainRod)
}

local states: { [Player]: State } = {}

local function stateOf(player: Player): State
	local old = states[player]
	if old then
		return old
	end
	local s: State = { tugAt = -100, from = READY, period = 1, big = false, count = 0, aim = nil }
	states[player] = s
	return s
end

local function ease(u: number): number
	local k = math.clamp(u, 0, 1)
	return k * k * (3 - 2 * k)
end

-- Насколько игрок сейчас вытянул удочку на себя.
function TrainMotion.pull(player: Player): number
	local s = stateOf(player)
	local t = os.clock() - s.tugAt
	local top = if s.big then 1.3 else 1
	local rise = math.min(RISE, s.period * 0.28)
	if t < rise then
		-- Резко, с небольшим перелётом.
		local k = t / rise - 1
		return s.from + (top - s.from) * (1 + 2.4 * k ^ 3 + 1.4 * k ^ 2)
	end
	local hold = s.period * (if s.big then 0.5 else 0.4)
	if t < hold then
		-- Упирается и дотягивает: два коротких подёргивания вместо замершей позы.
		local u = (t - rise) / (hold - rise)
		return top - 0.13 * math.sin(u * math.pi * 2) ^ 2
	end
	local down = s.period * 0.86
	if t < down then
		return top * (1 - ease((t - hold) / (down - hold)))
	end
	return READY * ease((t - down) / (s.period * 0.14))
end

-- Секунд между рывками сейчас.
function TrainMotion.period(player: Player): number
	return stateOf(player).period
end

-- Напряжение 0..1 сразу после рывка: дрожь рук и тела.
function TrainMotion.strain(player: Player): number
	local s = stateOf(player)
	return math.exp(-(os.clock() - s.tugAt) / s.period * 3)
end

-- Номер рывка: сменился — был новый рывок.
function TrainMotion.count(player: Player): (number, boolean)
	local s = stateOf(player)
	return s.count, s.big
end

function TrainMotion.setAim(player: Player, aim: Vector3?)
	stateOf(player).aim = aim
end

function TrainMotion.aim(player: Player): Vector3?
	return stateOf(player).aim
end

task.spawn(function()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local TrainTug = remotes:WaitForChild("TrainTug") :: RemoteEvent
	local TrainItem = remotes:WaitForChild("TrainItem") :: RemoteEvent
	TrainTug.OnClientEvent:Connect(function(owner: Instance?)
		if not (owner and owner:IsA("Player")) then
			return
		end
		local player = owner :: Player
		local s = stateOf(player)
		local from, gap = TrainMotion.pull(player), os.clock() - s.tugAt
		s.from, s.tugAt, s.big = from, os.clock(), false
		s.period = if gap < 1.5 then math.clamp(gap, 0.45, 1.1) else 1
		s.count += 1
	end)
	-- Предмет приходит сразу за своим рывком и делает его сильнее.
	TrainItem.OnClientEvent:Connect(function(owner: Instance?)
		if owner and owner:IsA("Player") then
			stateOf(owner :: Player).big = true
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		states[player] = nil
	end)
end)

return TrainMotion
