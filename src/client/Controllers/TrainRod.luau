--!strict
-- Тренировка удочкой: игрок стоит в круге и тянет из ведра (пруда, разлома) настоящей удочкой.
--   * удочка гнётся на каждый рывок, леска натянута, на конце свой поплавок у воды;
--   * шкала полная — поплавок выдёргивает предмет, тот летит на крючке к игроку и превращается
--     в силу или деньги; поплавок падает обратно в воду.
-- Видно у всех, кто тренируется рядом с камерой. Рывки и предметы решает сервер (Systems/Training).
-- Удочка в руке от сервера (HeldRod) на это время спрятана: гнутая живёт только здесь.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Format = require(ReplicatedStorage.Shared.Format)
local RodModel = require(ReplicatedStorage.Shared.RodModel)
local ItemModels = require(script.Parent.Parent.ItemModels)
local Lure = require(script.Parent.Parent.Lure)
local RodBend = require(script.Parent.Parent.RodBend)
local TrainMotion = require(script.Parent.Parent.TrainMotion)
local Ui = require(script.Parent.Parent.Ui)

local TrainRod = {}

local RANGE = 110 -- дальше камеры не рисуем
local ITEM_SCALE = { 1.1, 1.5, 1.9 }
local LURE_SIZE = 0.62
local FLY, FLY_MONEY = 0.62, 1.05 -- секунд летит предмет на крючке
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"
local LOW, HIGH = math.rad(20), math.rad(66) -- наклон удочки: ждёт и на рывке

type Angler = {
	character: Model,
	folder: Folder,
	rod: Model,
	bend: RodBend.Rod,
	lure: Lure.Lure,
	hidden: { BasePart }, -- удочка от сервера
	glows: { Instance },
	sweat: ParticleEmitter?,
	dust: ParticleEmitter,
	tugs: number, -- последний отыгранный рывок
	lureAt: Vector3,
	item: Model?, -- что сейчас на крючке
	itemTop: number,
}

local anglers: { [Player]: Angler } = {}

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function stageOf(player: Player): Model?
	local index = player:GetAttribute("Aquarium")
	local harbor = workspace:FindFirstChild("Harbor")
	local tanks = if harbor then harbor:FindFirstChild("Aquariums") else nil
	local tank = if tanks and typeof(index) == "number"
		then tanks:FindFirstChild("Aquarium" .. index)
		else nil
	local stage = if tank then tank:FindFirstChild("TrainStage") else nil
	return if stage and stage:IsA("Model") then stage else nil
end

-- Поверхность воды места: сюда уходит леска.
local function waterOf(player: Player): Vector3?
	local stage = stageOf(player)
	if not stage then
		return nil
	end
	local bucket = stage:FindFirstChild("Bucket")
	local water = (bucket or stage):FindFirstChild("Water")
	if water and water:IsA("BasePart") then
		return water.Position + Vector3.new(0, 0.2, 0)
	end
	local anchor = stage:FindFirstChild("Anchor")
	return if anchor and anchor:IsA("BasePart")
		then anchor.Position + Vector3.new(0, 0.5, 0)
		else nil
end

local function groundOf(player: Player, root: BasePart): number
	local character = player.Character
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	return root.Position.Y - root.Size.Y / 2 - (if humanoid then humanoid.HipHeight else 2)
end

local function drop(player: Player)
	local a = anglers[player]
	if not a then
		return
	end
	anglers[player] = nil
	TrainMotion.setAim(player, nil)
	if a.sweat and a.sweat.Parent then
		a.sweat.Parent:Destroy()
	end
	for _, part in a.hidden do
		part.LocalTransparencyModifier = 0
	end
	for _, glow in a.glows do
		(glow :: any).Enabled = true
	end
	a.folder:Destroy()
	a.rod:Destroy()
end

-- Капли пота со лба и пыль из-под задней ноги.
local function effort(character: Model, folder: Folder): (ParticleEmitter?, ParticleEmitter)
	local head = character:FindFirstChild("Head")
	local sweat: ParticleEmitter? = nil
	if head and head:IsA("BasePart") then
		local spot = Ui.new("Attachment", {
			Name = "Sweat",
			Position = Vector3.new(0, head.Size.Y * 0.35, 0),
			Parent = head,
		})
		sweat = Ui.new("ParticleEmitter", {
			Enabled = false,
			Texture = SMOKE,
			Color = ColorSequence.new(Color3.fromRGB(150, 220, 255)),
			LightEmission = 0.5,
			Size = NumberSequence.new(0.34, 0.12),
			Squash = NumberSequence.new(0.8),
			Transparency = NumberSequence.new(0, 0.5),
			Lifetime = NumberRange.new(0.4, 0.6),
			Speed = NumberRange.new(7, 11),
			SpreadAngle = Vector2.new(75, 75),
			Acceleration = Vector3.new(0, -34, 0),
			Orientation = Enum.ParticleOrientation.VelocityParallel,
			Parent = spot,
		})
	end
	local ground = Ui.new("Part", {
		Name = "Dust",
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Transparency = 1,
		Size = Vector3.new(1, 0.2, 1),
		Parent = folder,
	})
	local dust = Ui.new("ParticleEmitter", {
		Enabled = false,
		Texture = SMOKE,
		Color = ColorSequence.new(Color3.fromRGB(226, 214, 186)),
		Size = NumberSequence.new(0.5, 1.7),
		Transparency = NumberSequence.new(0.45, 1),
		Lifetime = NumberRange.new(0.35, 0.6),
		Speed = NumberRange.new(3, 6),
		Drag = 4,
		SpreadAngle = Vector2.new(70, 70),
		Rotation = NumberRange.new(0, 360),
		Parent = ground,
	})
	return sweat, dust
end

local function take(player: Player, character: Model): Angler?
	local hand = character:FindFirstChild("RightHand") or character:FindFirstChild("Right Arm")
	local held = character:FindFirstChild("HeldRod")
	if not (hand and hand:IsA("BasePart") and held) then
		return nil
	end
	local value = player:GetAttribute("RodEquipped")
	local tier = if typeof(value) == "number" then value else 1
	local rod = RodModel.build(tier, true)
	rod.Name = "TrainRod"
	RodModel.weld(rod, hand)
	local folder = Instance.new("Folder")
	folder.Name = "TrainRod"
	folder.Parent = workspace
	rod.Parent = folder
	local bend = RodBend.new(rod)
	local tip = rod:FindFirstChild("RodTip", true)
	if not bend or not (tip and tip:IsA("Attachment")) then
		folder:Destroy()
		return nil
	end
	local lure = Lure.build(tier, folder)
	lure.claws(0.25, 1)
	local eye = lure.core:FindFirstChild("LineEnd")
	Ui.new("Beam", {
		Attachment0 = tip,
		Attachment1 = eye,
		Width0 = 0.07,
		Width1 = 0.07,
		FaceCamera = true,
		Segments = 1,
		LightInfluence = 0.3,
		LightEmission = 0.4,
		Color = ColorSequence.new(Color3.fromRGB(236, 246, 255)),
		Transparency = NumberSequence.new(0.15),
		Parent = folder,
	})
	local hidden: { BasePart }, glows: { Instance } = {}, {}
	for _, inst in held:GetDescendants() do
		if inst:IsA("BasePart") then
			table.insert(hidden, inst)
		elseif
			(inst:IsA("PointLight") or inst:IsA("Trail") or inst:IsA("ParticleEmitter"))
			and (inst :: any).Enabled
		then
			(inst :: any).Enabled = false
			table.insert(glows, inst)
		end
	end
	bend.follow = 26 -- за рывком тела удочка идёт сразу
	local sweat, dust = effort(character, folder)
	local a: Angler = {
		character = character,
		folder = folder,
		rod = rod,
		bend = bend,
		lure = lure,
		hidden = hidden,
		glows = glows,
		sweat = sweat,
		dust = dust,
		tugs = TrainMotion.count(player),
		lureAt = (tip :: Attachment).WorldPosition,
		item = nil,
		itemTop = 0,
	}
	anglers[player] = a
	return a
end

-- Надпись над предметом: сколько силы или денег он дал.
local function tagOf(item: Model, text: string, color: Color3)
	local tag = Ui.new("BillboardGui", {
		Size = UDim2.fromOffset(200, 40),
		StudsOffsetWorldSpace = Vector3.new(0, 2.2, 0),
		AlwaysOnTop = true,
		Parent = item.PrimaryPart,
	})
	local label = Ui.label({
		Size = UDim2.fromScale(1, 1),
		Text = text,
		TextColor3 = color,
		Outline = 4,
		Parent = tag,
	})
	Ui.scaled(label)
end

-- Предмет выдернут из воды: висит на крючке и дугой летит к игроку.
local function pull(owner: Player, name: string, stage: number, gain: number, bonus: number)
	local a, water, root = anglers[owner], waterOf(owner), rootOf(owner)
	if not (a and water and root) then
		return
	end
	local item = ItemModels.build(name)
	item:ScaleTo(ITEM_SCALE[math.clamp(stage, 1, #ITEM_SCALE)])
	local _, size = item:GetBoundingBox()
	local mine = owner == Players.LocalPlayer
	if bonus > 0 then
		tagOf(item, "+$" .. Format.big(bonus), Ui.GOOD)
	elseif mine then
		tagOf(item, "+" .. Format.big(gain) .. " POWER", Ui.ACCENT)
	end
	-- Прошлый предмет ещё летит: он долетит сам, крючок уже у нового.
	a.item, a.itemTop = item, size.Y / 2
	a.bend.kick(-9)
	local start = water
	local base = item:GetScale()
	local spin = Vector3.new(math.random() * 2 - 1, math.random() * 6 - 3, math.random() * 2 - 1)
	local t0 = os.clock()
	local lasts = if bonus > 0 then FLY_MONEY else FLY
	item:PivotTo(CFrame.new(start))
	item.Parent = a.folder
	local link: RBXScriptConnection
	link = RunService.RenderStepped:Connect(function()
		local u = math.min(1, (os.clock() - t0) / lasts)
		if u >= 1 or not item.Parent or not root.Parent then
			link:Disconnect()
			if a.item == item then
				a.item = nil
			end
			item:Destroy()
			return
		end
		-- К груди игрока. Дуга невысокая: камера сбоку, и предмет не должен уйти за верх экрана.
		local finish = root.CFrame * Vector3.new(0.7, 1, -1.7)
		local k = 1 - (1 - u) ^ 1.6
		local at = start:Lerp(finish, k)
			+ Vector3.new(0, math.sin(k * math.pi) * (0.8 + size.Y * 0.2), 0)
		-- В конце втягивается в игрока.
		local shrink = math.clamp((u - 0.8) / 0.2, 0, 1)
		item:ScaleTo(base * (1 - 0.9 * shrink * shrink))
		item:PivotTo(CFrame.new(at) * CFrame.Angles(spin.X * u, spin.Y * u, spin.Z * u))
	end)
end

function TrainRod.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local TrainTug = remotes:WaitForChild("TrainTug") :: RemoteEvent
	local TrainItem = remotes:WaitForChild("TrainItem") :: RemoteEvent
	TrainTug.OnClientEvent:Connect(function(owner: Instance?)
		local a = if owner and owner:IsA("Player") then anglers[owner :: Player] else nil
		if a then
			a.bend.kick(9)
		end
	end)
	TrainItem.OnClientEvent:Connect(
		function(owner: any, item: any, stage: any, gain: any, bonus: any)
			if typeof(owner) == "Instance" and typeof(item) == "string" then
				-- owner — игрок: событие шлёт только Systems/Training.
				pull(
					owner,
					item,
					if typeof(stage) == "number" then stage else 1,
					if typeof(gain) == "number" then gain else 0,
					if typeof(bonus) == "number" then bonus else 0
				)
			end
		end
	)
	Players.PlayerRemoving:Connect(drop)

	RunService.RenderStepped:Connect(function(dt: number)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local eye, t = camera.CFrame.Position, os.clock()
		for _, player in Players:GetPlayers() do
			local root = rootOf(player)
			local water = if player:GetAttribute("Training") == true and root
				then waterOf(player)
				else nil
			local a = anglers[player]
			if not (root and water) or (root.Position - eye).Magnitude > RANGE then
				drop(player)
				continue
			end
			local character = root.Parent :: Model
			-- Новый персонаж или сменил удочку: сервер вложил в руку другую.
			if a and (a.character ~= character or not a.hidden[1] or not a.hidden[1].Parent) then
				drop(player)
				a = nil
			end
			local angler = a or take(player, character)
			if not angler then
				continue
			end
			for _, part in angler.hidden do
				part.LocalTransparencyModifier = 1
			end
			-- Удочка идёт вместе с телом: рывок вверх, потом плавно обратно к воде.
			local lift = math.max(0, TrainMotion.pull(player))
			local count, big = TrainMotion.count(player)
			if count ~= angler.tugs then
				angler.tugs = count
				if angler.sweat then
					angler.sweat:Emit(if big then 7 else 3)
				end
				local foot = root.CFrame * Vector3.new(0.62, 0, 0.9)
				local puff = angler.dust.Parent :: BasePart
				puff.Position = Vector3.new(foot.X, groundOf(player, root) + 0.2, foot.Z)
				angler.dust:Emit(if big then 8 else 3)
			end
			local flat = (water - root.Position) * Vector3.new(1, 0, 1)
			if flat.Magnitude < 0.1 then
				continue
			end
			local pitch = LOW + (HIGH - LOW) * lift
			angler.bend.aim = flat.Unit * math.cos(pitch) + Vector3.new(0, math.sin(pitch), 0)
			angler.bend.goal = 0.5 + 0.95 * lift
			angler.bend.step(dt)
			TrainMotion.setAim(player, angler.bend.direction)

			local item = angler.item
			local goal: Vector3
			if item and item.Parent then
				goal = item:GetPivot().Position
					+ Vector3.new(0, angler.itemTop + 0.75 * LURE_SIZE, 0)
				angler.lureAt = goal
			else
				-- Качается на воде; на рывке ныряет.
				goal = water
					+ Vector3.new(
						math.sin(t * 1.3) * 0.25,
						math.sin(t * 3.1) * 0.1 - 0.5 * lift,
						math.cos(t * 1.1) * 0.25
					)
				angler.lureAt = angler.lureAt:Lerp(goal, 1 - math.exp(-9 * dt))
			end
			-- Лицом к игроку.
			angler.lure.place(
				CFrame.lookAlong(angler.lureAt, -flat.Unit)
					* CFrame.Angles(math.sin(t * 2.3) * 0.12, 0, math.sin(t * 1.9) * 0.14),
				LURE_SIZE
			)
		end
	end)
end

return TrainRod
