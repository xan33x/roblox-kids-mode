--!strict
-- Простые позы персонажей поворотом суставов (без анимаций-ассетов), видны всем:
-- каждый клиент ставит позы всем игрокам рядом по их атрибутам.
--   Carrying (рыба над головой) — руки вверх;
--   rod — просто стоит или идёт с удочкой: правая рука держит её перед собой;
--   CastPose (Systems/Fishing): charge — замах, throw — бросок, hold — держит удочку, reel — тянет;
--   haul — вытаскивает рыбу (client/HaulScene);
--   aim, windup, hurl, yank, cheer — бой с Кракеном (Controllers/KrakenFight);
--   Training — стойка всем телом (client/TrainPose): ноги врозь, обе руки на удочке, рывок назад.
--   Саму удочку гнёт Controllers/TrainRod. У старого R6 — только руки и наклон (поза train).
-- Набросок: потом заменить настоящими анимациями.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local TrainMotion = require(script.Parent.Parent.TrainMotion)
local TrainPose = require(script.Parent.Parent.TrainPose)

local Poses = {}

type Pose = {
	lean: number,
	right: number,
	left: number,
	shake: number,
	speed: number,
	firm: boolean?, -- правая рука не качается при ходьбе: держит удочку
}

-- Углы в радианах поворотом вокруг оси X туловища: руки + вперёд/вверх, наклон + назад.
local POSES: { [string]: Pose } = {
	idle = { lean = 0, right = 0, left = 0, shake = 0, speed = 10 },
	rod = { lean = 0, right = 1.15, left = 0, shake = 0, speed = 12, firm = true },
	carry = { lean = 0.05, right = 2.95, left = 2.95, shake = 0, speed = 12 },
	charge = { lean = 0.2, right = 2.9, left = 0.5, shake = 0.02, speed = 10 },
	throw = { lean = -0.3, right = 1.1, left = 0.2, shake = 0, speed = 30 },
	hold = { lean = 0, right = 0.9, left = 0.35, shake = 0, speed = 8 },
	reel = { lean = 0.25, right = 1.0, left = 0.9, shake = 0.06, speed = 10 },
	haul = { lean = 0.42, right = 1.3, left = 1.25, shake = 0.035, speed = 9 },
	train = { lean = 0.06, right = 1.12, left = 1.0, shake = 0, speed = 14, firm = true },
	-- Бой с Кракеном: гарпун над плечом, замах, бросок, выдернул обратно, победа.
	aim = { lean = 0.08, right = 2.55, left = 1.25, shake = 0, speed = 12, firm = true },
	windup = { lean = 0.34, right = 3.45, left = 1.75, shake = 0.02, speed = 11, firm = true },
	hurl = { lean = -0.42, right = 0.75, left = -0.35, shake = 0, speed = 32, firm = true },
	yank = { lean = 0.32, right = 1.35, left = 1.15, shake = 0.03, speed = 18, firm = true },
	cheer = { lean = 0.06, right = 2.95, left = 2.95, shake = 0.02, speed = 12, firm = true },
}
local RANGE = 150 -- дальше этого позы не считаем

-- Сустав: старый Motor6D (крутим C0) или новый AnimationConstraint (крутим Attachment0).
type Rig = { lean: Instance?, right: Instance?, left: Instance? }
type Current = { lean: number, right: number, left: number }

-- Фигуры не игроков, которым тоже нужна поза: двойник в катсцене заброса (Controllers/Cast).
Poses.actors = {} :: { [Model]: string }
-- Поза поверх атрибутов, пока её не уберут: бросок гарпуна идёт точно по времени.
Poses.acts = {} :: { [Player]: string }
-- Когда двойник последний раз дёрнул удочку (os.clock): поза «haul» отвечает рывком.
Poses.tugs = setmetatable({}, { __mode = "k" }) :: any

local current: { [Instance]: Current } = {}
local jerkAt: { [Player]: number } = {}
-- Transform пишет аниматор каждый кадр; мы поворачиваем поверх. Если аниматор этот сустав
-- не трогал, берём его прошлое значение, чтобы поворот не накапливался.
local written: { [Instance]: CFrame } = setmetatable({}, { __mode = "k" }) :: any
local source: { [Instance]: CFrame } = setmetatable({}, { __mode = "k" }) :: any

local turned: { [Instance]: number } = setmetatable({}, { __mode = "k" }) :: any -- кадр поворота
local frameCount = 0

local function joint(character: Model, names: { string }): Instance?
	for _, name in names do
		local j = character:FindFirstChild(name, true)
		if j and (j:IsA("Motor6D") or j:IsA("AnimationConstraint")) then
			return j
		end
	end
	return nil
end

local function rigOf(character: Model): Rig
	if character:FindFirstChild("UpperTorso") then
		return {
			lean = joint(character, { "Waist" }),
			right = joint(character, { "RightShoulder" }),
			left = joint(character, { "LeftShoulder" }),
		}
	end
	return {
		lean = joint(character, { "RootJoint" }),
		right = joint(character, { "Right Shoulder" }),
		left = joint(character, { "Left Shoulder" }),
	}
end

-- Что поставил аниматор: если он сустав не трогал, там наш прошлый кадр, и берём запомненное.
local function animated(j: any): CFrame
	local now: CFrame = j.Transform
	local anim = if written[j] and now:FuzzyEq(written[j], 1e-3) then source[j] or now else now
	source[j] = anim
	return anim
end

-- Вес стойки у ведра для каждого игрока: плавно встаёт в неё и выходит.
local stance: { [Player]: number } = {}

local function trainStance(
	player: Player,
	character: Model,
	root: BasePart,
	on: boolean,
	dt: number
)
	local w = stance[player] or 0
	if not on and w == 0 then
		return
	end
	w = math.clamp(w + (if on then dt / 0.4 else -dt / 0.25), 0, 1)
	stance[player] = if w > 0 then w else nil
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then
		return
	end
	local pull = TrainMotion.pull(player)
	local world = TrainMotion.aim(player)
	local aim = if world
		then root.CFrame:VectorToObjectSpace(world)
		else Vector3.new(0, 0.5, -1).Unit
	local pose = TrainPose.solve(
		character,
		pull,
		TrainMotion.strain(player),
		aim,
		-humanoid.HipHeight - root.Size.Y / 2
	)
	if not pose then
		return
	end
	local k = w * w * (3 - 2 * w)
	for j, goal in pose do
		-- Сустав, который в этом кадре уже повернула обычная поза, берём вместе с её поворотом.
		local base: CFrame = if turned[j] == frameCount then j.Transform else animated(j)
		local result = base:Lerp(goal, k)
		j.Transform = result
		written[j] = result
	end
end

-- Поворот на angle вокруг оси X туловища (а не сустава), поверх анимации.
local function apply(j: Instance?, angle: number, still: boolean)
	if not j then
		return
	end
	local frame: CFrame
	if j:IsA("Motor6D") then
		frame = j.C0
	elseif j:IsA("AnimationConstraint") and j.Attachment0 then
		frame = j.Attachment0.CFrame
	else
		return
	end
	local motor = j :: any
	local now: CFrame = motor.Transform
	-- У двойника аниматора нет: его сустав крутим от нуля, иначе угол копился бы каждый кадр.
	local anim = if still
		then CFrame.identity
		elseif written[j] and now:FuzzyEq(written[j], 1e-3) then source[j] or now
		else now
	source[j] = anim
	local r = frame.Rotation
	local result = r:Inverse() * CFrame.Angles(angle, 0, 0) * r * anim
	motor.Transform = result
	written[j] = result
	turned[j] = frameCount
end

local function poseOf(player: Player): string
	if player:GetAttribute("Carrying") ~= nil then
		return "carry"
	end
	local act = Poses.acts[player]
	if act and POSES[act] then
		return act
	end
	local cast = player:GetAttribute("CastPose")
	if typeof(cast) == "string" and POSES[cast] then
		return cast
	end
	if player:GetAttribute("Training") == true then
		return "train"
	end
	local character = player.Character
	return if character and character:FindFirstChild("HeldRod") then "rod" else "idle"
end

function Poses.start()
	local camera = workspace.CurrentCamera
	local TrainTug =
		ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TrainTug") :: RemoteEvent
	TrainTug.OnClientEvent:Connect(function(owner: Instance?)
		if owner and owner:IsA("Player") then
			jerkAt[owner :: Player] = os.clock()
		end
	end)
	Players.PlayerRemoving:Connect(function(player: Player)
		current[player] = nil
		jerkAt[player] = nil
		stance[player] = nil
	end)

	local function step(key: Instance, character: Model, name: string, dt: number, jerkTime: number)
		local still = not key:IsA("Player")
		local t = os.clock()
		local cur = current[key]
		if name == "idle" and not cur then
			return
		end
		if not cur then
			cur = { lean = 0, right = 0, left = 0 }
			current[key] = cur
		end
		local target = POSES[name]
		local k = 1 - math.exp(-target.speed * dt)
		local jerk = 0
		if name == "haul" then
			jerk = 0.35 * math.exp(-(t - jerkTime) * 9)
		elseif name == "train" then
			-- Быстро вверх, плавно обратно; руки идут вверх вместе с удочкой, а не вниз.
			local since = t - jerkTime
			local lift = if since < 0.16 then since / 0.16 else math.exp(-(since - 0.16) * 3.2)
			jerk = 0.34 * lift
		end
		local arms = if name == "train" then jerk * 1.5 else -jerk
		local shake = target.shake * math.sin(t * 40)
		cur.lean += (target.lean + jerk - cur.lean) * k
		cur.right += (target.right + arms - cur.right) * k
		cur.left += (target.left + arms - cur.left) * k
		local rig = rigOf(character)
		apply(rig.lean, cur.lean + shake, still)
		apply(rig.right, cur.right + shake, still or target.firm == true)
		apply(rig.left, cur.left - shake, still)
		-- Вернулся в покой — больше не трогаем суставы.
		if
			name == "idle"
			and math.abs(cur.lean) + math.abs(cur.right) + math.abs(cur.left) < 0.01
		then
			apply(rig.lean, 0, still)
			apply(rig.right, 0, still)
			apply(rig.left, 0, still)
			current[key] = nil
		end
	end

	-- После аниматора и до физики: здесь Transform уже посчитан на этот кадр.
	RunService.PreSimulation:Connect(function(dt: number)
		frameCount += 1
		for _, player in Players:GetPlayers() do
			local character = player.Character
			local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
			if not (character and root and root:IsA("BasePart")) then
				continue
			end
			if camera and (root.Position - camera.CFrame.Position).Magnitude > RANGE then
				continue
			end
			local name = poseOf(player)
			-- R15 тренируется всем телом: обычная поза под стойкой нужна только на вход и выход.
			local whole = name == "train" and character:FindFirstChild("LeftFoot") ~= nil
			local under = if whole then "idle" else name
			step(player, character, under, dt, jerkAt[player] or -10)
			trainStance(player, character, root, whole, dt)
		end
		for actor, name in Poses.actors do
			if actor.Parent then
				step(actor, actor, name, dt, Poses.tugs[actor] or -10)
			else
				Poses.actors[actor] = nil
				current[actor] = nil
			end
		end
	end)
end

return Poses
