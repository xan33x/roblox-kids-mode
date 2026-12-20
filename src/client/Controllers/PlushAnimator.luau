--!strict
-- Оживляет плюшей с 3D-моделью: собирает обстановку вокруг и двигает кости.
-- Сервер помечает плюша атрибутом Mode (wild, shelf, carried, stolen, ghost) и двигает сам шар,
-- а ходьба, бег и повороты включаются здесь по скорости шара. Анимация нужна только для красоты,
-- на правила игры она не влияет.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local PlushFolder = script.Parent.Parent.Plush
local Bear = require(PlushFolder.Bear)
local Hinkal = require(PlushFolder.Hinkal)
local Rig = require(PlushFolder.Rig)
local Show = require(PlushFolder.Show)

local NEAR = 90 -- ближе — каждый кадр
local FAR = 150 -- дальше мишка замирает, чтобы не тратить ресурсы телефона
local MAX_STEP = 0.05 -- самый длинный шаг, который принимает Bear.step
local TELEPORT = 12 -- такой скачок за кадр — перенос, а не бег

-- Плюш другого сложения: сам переносит позу на кости и показывает трюки.
type Puppet = { body: Hinkal.Body, bones: Hinkal.Bones, show: Show.Show }

type Actor = {
	hinkal: boolean,
	puppet: Puppet?,
	part: BasePart,
	root: BasePart?,
	bones: Rig.Bones?,
	bear: Bear.Bear,
	senses: Bear.Senses,
	position: Vector3,
	velocity: Vector3,
	skipped: number,
}

type Person = { player: Player, position: Vector3, velocity: Vector3 }

local PlushAnimator = {}

local actors: { [BasePart]: Actor } = {}
local seed = 0

local MODES: { [string]: Bear.Mode } = {
	wild = "wild",
	shelf = "shelf",
	carried = "carried",
	stolen = "stolen",
	ghost = "ghost",
}

local function modeOf(part: BasePart): Bear.Mode
	local mode = part:GetAttribute("Mode")
	return if typeof(mode) == "string" and MODES[mode] then MODES[mode] else "wild"
end

local function track(part: Instance)
	if not part:IsA("BasePart") or part:GetAttribute("Mode") == nil or actors[part] then
		return
	end
	seed += 1
	local hinkal = part.Name == "Plush_hinkal"
	local kind = if hinkal then Hinkal.KIND else nil
	local bear = Bear.new(modeOf(part), seed * 7919 + math.floor(os.clock() * 1000), kind)
	actors[part] = {
		hinkal = hinkal,
		puppet = nil,
		part = part,
		root = nil,
		bones = nil,
		bear = bear,
		senses = Bear.newSenses(),
		position = part.Position,
		velocity = Vector3.zero,
		skipped = 0,
	}
	if bear.mode == "shelf" then
		Bear.play(bear, "Cheer") -- донесли до полки
	end
	part:GetAttributeChangedSignal("Mode"):Connect(function()
		Bear.setMode(bear, modeOf(part))
	end)
end

-- Модель может догрузиться позже шара, поэтому кости ищем до победного.
local function bind(actor: Actor): boolean
	if actor.bones or actor.puppet then
		return true
	end
	for _, child in actor.part:GetChildren() do
		local root = if child:IsA("Model") then child.PrimaryPart else nil
		if root then
			actor.root = root
			if actor.hinkal then
				local bones = Hinkal.bind(child)
				if bones then
					actor.puppet = { body = Hinkal.newBody(), bones = bones, show = Show.new(root) }
				end
			else
				actor.bones = Rig.bind(root)
			end
		end
	end
	return actor.bones ~= nil or actor.puppet ~= nil
end

local function forget(part: BasePart)
	local actor = actors[part]
	if actor and actor.puppet then
		Show.clear(actor.puppet.show)
	end
	actors[part] = nil
end

local function people(): { Person }
	local list: { Person } = {}
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if root and root:IsA("BasePart") then
			table.insert(list, {
				player = player,
				position = root.Position,
				velocity = root.AssemblyLinearVelocity,
			})
		end
	end
	return list
end

local function yawTo(root: BasePart, direction: Vector3): number
	local flat = root.CFrame:VectorToObjectSpace(direction)
	return math.atan2(-flat.X, -flat.Z)
end

local function sense(actor: Actor, root: BasePart, list: { Person }, dt: number)
	local senses = actor.senses
	local position = actor.part.Position
	local moved = position - actor.position
	actor.position = position
	if moved.Magnitude > TELEPORT then
		moved = Vector3.zero
	end
	-- Сервер присылает положение рывками, поэтому скорость сглаживаем.
	local flat = Vector3.new(moved.X, 0, moved.Z) / math.max(dt, 1 / 240)
	actor.velocity = actor.velocity:Lerp(flat, 1 - math.exp(-9 * dt))
	senses.speed = actor.velocity.Magnitude
	if senses.speed > 0.1 then
		senses.moveYaw = yawTo(root, actor.velocity)
	end

	local eyes = root.Position + Vector3.new(0, 2.6, 0)
	senses.playerDistance = math.huge
	senses.threatDistance = math.huge
	senses.threatApproach = 0
	for _, person in list do
		local away = person.position - root.Position
		local distance = away.Magnitude
		-- Мишка охотнее смотрит на того, кто играет за этим экраном.
		local interest = if person.player == Players.LocalPlayer then distance * 0.5 else distance
		local current = senses.playerDistance * (if senses.playerIsLocal then 0.5 else 1)
		if interest < current then
			senses.playerDistance = distance
			senses.playerIsLocal = person.player == Players.LocalPlayer
			senses.playerYaw = yawTo(root, away)
			local up = person.position + Vector3.new(0, 1.5, 0) - eyes
			senses.playerPitch =
				math.deg(math.atan2(up.Y, math.max(1, Vector3.new(up.X, 0, up.Z).Magnitude)))
		end
		if distance < senses.threatDistance then
			senses.threatDistance = distance
			senses.threatApproach = if distance > 0.1
				then -person.velocity:Dot(away / distance)
				else 0
		end
	end
	senses.party = ReplicatedStorage:GetAttribute("StormActive") == true
end

local function update(dt: number)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end
	local eye = camera.CFrame.Position
	local list = people()
	for part, actor in actors do
		if not part.Parent then
			forget(part)
			continue
		end
		local distance = (part.Position - eye).Magnitude
		actor.skipped += dt
		local puppet = actor.puppet
		local shown = actor.bones ~= nil or puppet ~= nil
		if shown and (distance > FAR or distance > NEAR and actor.skipped < 1 / 30) then
			if puppet and distance > FAR then
				Show.clear(puppet.show)
			end
			continue
		end
		if not bind(actor) then
			continue
		end
		puppet = actor.puppet
		local root, bones = actor.root, actor.bones
		if root then
			local elapsed = math.min(actor.skipped, 0.25)
			actor.skipped = 0
			sense(actor, root, list, elapsed)
			-- На низком fps догоняем время короткими шагами, а не замедляем мишку.
			while elapsed > MAX_STEP do
				Bear.step(actor.bear, actor.senses, MAX_STEP)
				elapsed -= MAX_STEP
			end
			local bear = actor.bear
			local pose = Bear.step(bear, actor.senses, elapsed)
			if puppet then
				local body = Hinkal.solve(puppet.body, pose, elapsed)
				Hinkal.apply(puppet.bones, body)
				Show.update(puppet.show, body, bear.gesture, bear.stateTime, bear.yaw, elapsed)
			elseif bones then
				Rig.apply(bones, pose)
			end
		end
	end
end

function PlushAnimator.start()
	local world = Workspace:WaitForChild("PlushWorld")
	world.ChildAdded:Connect(track)
	world.ChildRemoved:Connect(function(child: Instance)
		if child:IsA("BasePart") then
			forget(child)
		end
	end)
	for _, child in world:GetChildren() do
		track(child)
	end
	RunService.PreSimulation:Connect(update)
end

return PlushAnimator
