--!strict
-- Простые позы персонажей поворотом суставов (без анимаций-ассетов), видны всем:
-- каждый клиент ставит позы всем игрокам рядом по их атрибутам.
--   Carrying (рыба в руках) — обе ладони лежат на её брюхе (точки считает shared/FishHold);
--   Poses.hatch — сценка у яйца всем телом (client/HatchAct, HatchPose);
--   rod — просто стоит или идёт с удочкой: правая рука держит её перед собой;
--   CastPose (Systems/Fishing): charge — замах, throw — бросок, hold — держит удочку, reel — тянет;
--   haul — вытаскивает рыбу (client/HaulScene);
--   двойник в катсцене заброса двигается всем телом (Poses.bodies, client/CastPose);
--   Poses.guns — бой с Кракеном: стойка с ружьём всем телом (client/GunPose), cheer — победа;
--   Training — стойка всем телом (client/TrainPose): ноги врозь, обе руки на удочке, рывок назад.
--   Саму удочку гнёт Controllers/TrainRod.
-- У старого R6 вместо стоек всем телом — только руки и наклон (позы train и gun).
-- Набросок: потом заменить настоящими анимациями.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local BodyRig = require(script.Parent.Parent.BodyRig)
local CastPose = require(script.Parent.Parent.CastPose)
local GunPose = require(script.Parent.Parent.GunPose)
local HatchPose = require(script.Parent.Parent.HatchPose)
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
	load = { lean = 0.07, right = 0, left = 0, shake = 0, speed = 12 },
	charge = { lean = 0.2, right = 2.9, left = 0.5, shake = 0.02, speed = 10 },
	throw = { lean = -0.3, right = 1.1, left = 0.2, shake = 0, speed = 30 },
	wind = { lean = 0.35, right = 3.1, left = 0.6, shake = 0.02, speed = 9 },
	watch = { lean = -0.05, right = 1.2, left = 0.3, shake = 0, speed = 6 },
	hold = { lean = 0, right = 0.9, left = 0.35, shake = 0, speed = 8 },
	reel = { lean = 0.25, right = 1.0, left = 0.9, shake = 0.06, speed = 10 },
	haul = { lean = 0.42, right = 1.3, left = 1.25, shake = 0.035, speed = 9 },
	train = { lean = 0.06, right = 1.12, left = 1.0, shake = 0, speed = 14, firm = true },
	-- Бой с Кракеном: ружьё в обеих руках (только R6), победа.
	gun = { lean = -0.05, right = 1.5, left = 1.42, shake = 0, speed = 12, firm = true },
	cheer = { lean = 0.06, right = 2.95, left = 2.95, shake = 0.02, speed = 12, firm = true },
}
local RANGE = 150 -- дальше этого позы не считаем

-- Сустав: старый Motor6D (крутим C0) или новый AnimationConstraint (крутим Attachment0).
type Rig = { lean: Instance?, right: Instance?, left: Instance? }
type Current = { lean: number, right: number, left: number }

-- Фигуры не игроков, которым тоже нужна поза: двойник в катсцене заброса (Controllers/Cast).
Poses.actors = {} :: { [Model]: string }
-- Стойка двойника всем телом, если он R15; у старого R6 остаётся поза из actors.
Poses.bodies = {} :: { [Model]: CastPose.State }
-- Сценка у яйца: и двойник, и настоящий игрок после Кракена.
Poses.hatch = {} :: { [Model]: HatchPose.State }
-- Поза поверх атрибутов, пока её не уберут.
Poses.acts = {} :: { [Player]: string }
-- Стойка с ружьём: каждый кадр ставит Controllers/KrakenFight, nil — опустить.
Poses.guns = {} :: { [Player]: GunPose.State }
-- Где при этом ружьё, в системе корня.
Poses.held = {} :: { [Player]: CFrame }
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

-- Ставит суставы в pose с весом w поверх того, что уже стоит в этом кадре.
local function blend(pose: { [any]: CFrame }, w: number)
	local k = w * w * (3 - 2 * w)
	for j, goal in pose do
		-- Сустав, который в этом кадре уже повернула обычная поза, берём вместе с её поворотом.
		local base: CFrame = if turned[j] == frameCount then j.Transform else animated(j)
		local result = base:Lerp(goal, k)
		j.Transform = result
		written[j] = result
	end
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
	blend(pose, w)
end

-- Стойка с ружьём: так же плавно берёт его и опускает.
local armed: { [Player]: { w: number, state: GunPose.State } } = {}

local function gunStance(player: Player, character: Model, root: BasePart, dt: number)
	local now = Poses.guns[player]
	local one = armed[player]
	if not one then
		if not now then
			return
		end
		one = { w = 0, state = now }
		armed[player] = one
	end
	one.state = now or one.state
	one.w = math.clamp(one.w + (if now then dt / 0.22 else -dt / 0.25), 0, 1)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if one.w <= 0 or not humanoid then
		armed[player], Poses.held[player] = nil, nil
		return
	end
	local pose, held = GunPose.solve(character, one.state, -humanoid.HipHeight - root.Size.Y / 2)
	Poses.held[player] = held
	if pose then
		blend(pose, one.w)
	end
end

-- Двойник: аниматора у него нет, стойка ставится целиком. false — скелет не подошёл.
local function castStance(actor: Model): boolean
	local state = Poses.bodies[actor]
	local root = actor:FindFirstChild("HumanoidRootPart")
	local humanoid = actor:FindFirstChildOfClass("Humanoid")
	if not (state and humanoid and root and root:IsA("BasePart")) then
		return false
	end
	local pose = CastPose.solve(actor, state, -humanoid.HipHeight - root.Size.Y / 2)
	if not pose then
		return false
	end
	for j, goal in pose do
		j.Transform = goal
	end
	return true
end

-- Рыба в руках: руки сами тянутся к точкам на её брюхе, куда бы ни качнулось тело при ходьбе.
local loaded: { [Model]: { w: number, left: Vector3, right: Vector3, over: boolean } } = {}

local function carryStance(character: Model, on: boolean, dt: number)
	local one = loaded[character]
	local fish = if on then character:FindFirstChild("CarriedFish") else nil
	local left, right =
		if fish then fish:GetAttribute("PalmLeft") else nil,
		if fish then fish:GetAttribute("PalmRight") else nil
	if fish and typeof(left) == "Vector3" and typeof(right) == "Vector3" then
		one = one or { w = 0, left = left, right = right, over = false }
		one.left, one.right, one.over = left, right, fish:GetAttribute("Over") == true
		one.w = math.min(1, one.w + dt / 0.2)
		loaded[character] = one
	elseif one then
		one.w -= dt / 0.25
		if one.w <= 0 then
			loaded[character] = nil
			return
		end
	else
		return
	end
	local rig = BodyRig.of(character)
	local rightHand = character:FindFirstChild("RightHand")
	local leftHand = character:FindFirstChild("LeftHand")
	if
		not (
			rig
			and rightHand
			and rightHand:IsA("BasePart")
			and leftHand
			and leftHand:IsA("BasePart")
		)
	then
		return
	end
	local root, waist = rig.Root, rig.Waist
	local hips = root.c0 * root.inst.Transform * root.c1:Inverse()
	local chest = hips * waist.c0 * waist.inst.Transform * waist.c1:Inverse()
	local out: BodyRig.Pose = {}
	for side, hand in { Right = rightHand, Left = leftHand } :: { [string]: BasePart } do
		local fingers, face, pole = BodyRig.cup(side, one.over)
		BodyRig.palm(
			rig,
			out,
			side,
			hand,
			chest,
			chest * (if side == "Right" then one.right else one.left),
			chest:VectorToWorldSpace(fingers),
			chest:VectorToWorldSpace(face),
			chest:VectorToWorldSpace(pole)
		)
	end
	blend(out, one.w)
end

-- Сценка у яйца поверх всего остального. Рыбу ставит здесь же, чтобы ладонь и брюхо не
-- расходились ни на кадр.
local function hatchStance(character: Model, root: BasePart, actor: boolean, dt: number): boolean
	local state = Poses.hatch[character]
	if not state then
		return false
	end
	state.w = math.clamp(state.w + (if state.on then dt / 0.18 else -dt / 0.2), 0, 1)
	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if (state.w <= 0 and not state.on) or not humanoid then
		Poses.hatch[character] = nil
		return false
	end
	local pose, fish =
		HatchPose.solve(character, state, root.CFrame, -humanoid.HipHeight - root.Size.Y / 2, dt)
	if not pose then
		return false
	end
	if actor then
		local k = state.w * state.w * (3 - 2 * state.w)
		for j, goal in pose do
			j.Transform = j.Transform:Lerp(goal, k)
		end
	else
		blend(pose, state.w)
	end
	if fish and state.fish then
		state.fish.model:PivotTo(root.CFrame * fish)
	end
	return true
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
	if Poses.guns[player] then
		return "gun"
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
		for _, list in { loaded :: any, Poses.hatch :: any } do
			for character in list do
				if not character.Parent then
					list[character] = nil
				end
			end
		end
		armed[player], Poses.guns[player], Poses.held[player] = nil, nil, nil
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
			local jointed = character:FindFirstChild("LeftFoot") ~= nil
			local whole = jointed and (name == "train" or name == "gun")
			local held = if jointed and name == "carry"
				then character:FindFirstChild("CarriedFish")
				else nil
			local arms = held ~= nil and held:GetAttribute("PalmLeft") ~= nil
			local acting = Poses.hatch[character] ~= nil
			local under = if whole or acting then "idle" elseif arms then "load" else name
			step(player, character, under, dt, jerkAt[player] or -10)
			trainStance(player, character, root, whole and name == "train", dt)
			gunStance(player, character, root, dt)
			carryStance(character, arms and not acting, dt)
			hatchStance(character, root, false, dt)
		end
		for actor, name in Poses.actors do
			if actor.Parent then
				if not castStance(actor) then
					step(actor, actor, name, dt, Poses.tugs[actor] or -10)
				end
				local root = actor:FindFirstChild("HumanoidRootPart")
				if root and root:IsA("BasePart") then
					hatchStance(actor, root, true, dt)
				end
			else
				Poses.actors[actor], Poses.bodies[actor] = nil, nil
				Poses.hatch[actor] = nil
				current[actor] = nil
			end
		end
	end)
end

return Poses
