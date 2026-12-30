--!strict
-- Звуки шагов по поверхности: трава, песок, доски, камень, стекло Кракена, мелкая вода.
-- Стандартный бег Roblox — один пластиковый звук на всё, его глушим. Шаг считаем по пройденному
-- пути, поэтому темп сам подходит под скорость. Слышно и чужих игроков рядом.
-- Звуки — из бесплатной библиотеки Roblox (ProSoundEffects). Громкость выровнена по замеру:
-- запись травы в сорок раз тише записи досок.
-- Сухой песок — Sand_Step1 и Sand_Step2 из Creator Store (автор Denav00), верха срезает эквалайзер.
-- Своя запись (art/sounds/steps.py) осталась только для дна аквариума: глухая, с пузырьками.
-- Она лежит на одном аккаунте, и игре другого владельца Roblox даёт её, только если открыт доступ.
-- Поэтому сначала звучит библиотека, а своя запись включается, только если загрузилась.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage.Shared.Config)

local Footsteps = {}

local STRIDE = 5.4 -- студов между шагами
local RANGE = 70 -- дальше камеры шагов не слышно
local SHALLOW = Config.Harbor.WaterLevel + 0.4 -- стопа ниже — хлюпаем по воде

-- from — с какой секунды записи; muffle — срезать верха.
type Take = { id: string, volume: number, from: number?, muffle: boolean? }
type Surface = { takes: { Take }, pitch: number, length: number }

local function take(id: number, volume: number): Take
	return { id = "rbxassetid://" .. id, volume = volume }
end

local OWN = "rbxassetid://71241544939198"
-- Восемь шагов подряд в одной записи, каждому 0,6 секунды: четыре сухих, потом четыре под водой.
local function sandy(first: number, volume: number): { Take }
	local takes: { Take } = {}
	for i = 1, 4 do
		takes[i] = { id = OWN, volume = volume, from = 0.6 * (first + i - 1) }
	end
	return takes
end

-- Записи тихие, вторая тише первой. Громкость подобрана по замеру: песок и камень
-- звучат не громче шагов по стеклу Кракена (plastic).
local MUFFLE_HIGH = -14 -- дБ; ближе к -24 — глуше, ближе к 0 — звонче
local MUFFLE_MID = -4

local function softSand(id: number, volume: number): Take
	return { id = "rbxassetid://" .. id, volume = volume, muffle = true }
end

local SURFACES: { [string]: Surface } = {
	grass = { takes = { take(9120062994, 3.2) }, pitch = 1.1, length = 0.6 },
	sand = {
		takes = { softSand(138299332040168, 0.7), softSand(116763433481680, 0.87) },
		pitch = 0.95,
		length = 0.5, -- дальше в первой записи тишина и второй шаг
	},
	deep = {
		takes = { take(9114106110, 0.19), take(9114110275, 0.19), take(9114091272, 0.19) },
		pitch = 0.8,
		length = 0.5,
	},
	wood = {
		takes = { take(9113637982, 0.102), take(9113638434, 0.085) },
		pitch = 1.3,
		length = 0.5,
	},
	stone = { takes = { take(9114106643, 0.11) }, pitch = 1.7, length = 0.4 },
	water = {
		takes = { take(9117940837, 0.32), take(9117941991, 0.32) },
		pitch = 1.1,
		length = 0.9,
	},
	plastic = {
		takes = { { id = "rbxasset://sounds/action_footsteps_plastic.mp3", volume = 0.3 } },
		pitch = 1.6,
		length = 0.22,
	},
	glass = { takes = { take(9113637982, 0.14) }, pitch = 2.3, length = 0.3 },
}

local M = Enum.Material
local BY_MATERIAL: { [Enum.Material]: string } = {
	[M.Grass] = "grass",
	[M.LeafyGrass] = "grass",
	[M.Ground] = "sand",
	[M.Mud] = "sand",
	[M.Sand] = "sand",
	[M.Wood] = "wood",
	[M.WoodPlanks] = "wood",
	[M.Glass] = "glass",
	[M.Ice] = "glass",
	[M.SmoothPlastic] = "plastic",
	[M.Plastic] = "plastic",
	[M.Water] = "water",
}

local rng = Random.new()

type Walker = {
	root: BasePart,
	humanoid: Humanoid,
	sounds: { [string]: Sound },
	last: Vector3,
	walked: number,
	inAir: boolean,
	token: number,
}
local walkers: { [Model]: Walker } = {}

local function step(walker: Walker, name: string, power: number)
	local surface = SURFACES[name]
	local pick = surface.takes[rng:NextInteger(1, #surface.takes)]
	local sound = walker.sounds[pick.id]
	if not sound then
		sound = Instance.new("Sound")
		sound.Name = "Step"
		sound.SoundId = pick.id
		sound.RollOffMinDistance = 12
		sound.RollOffMaxDistance = RANGE
		sound.Parent = walker.root
		if pick.muffle then
			local eq = Instance.new("EqualizerSoundEffect")
			eq.Name = "Muffle"
			eq.HighGain = MUFFLE_HIGH
			eq.MidGain = MUFFLE_MID
			eq.LowGain = 0
			eq.Parent = sound
		end
		walker.sounds[pick.id] = sound
	end
	sound.Volume = pick.volume * power * rng:NextNumber(0.85, 1.1)
	sound.PlaybackSpeed = surface.pitch * rng:NextNumber(0.92, 1.08)
	sound.TimePosition = pick.from or 0
	sound:Play()
	-- Обрываем хвост записи, если за это время не начался следующий шаг.
	walker.token += 1
	local mine = walker.token
	task.delay(surface.length, function()
		if walker.token == mine then
			sound:Stop()
		end
	end)
end

-- Внутри бака с водой любой пол звучит глухо.
local function submerged(at: Vector3): boolean
	for _, inst in CollectionService:GetTagged("AquariumInside") do
		if inst:IsA("BasePart") then
			local p, half = inst.CFrame:PointToObjectSpace(at), inst.Size / 2
			if math.abs(p.X) < half.X and math.abs(p.Y) < half.Y and math.abs(p.Z) < half.Z then
				return true
			end
		end
	end
	return false
end

local function surfaceOf(walker: Walker): string
	local root, humanoid = walker.root, walker.humanoid
	if submerged(root.Position) then
		return "deep"
	end
	local foot = root.Position.Y - root.Size.Y / 2 - humanoid.HipHeight
	if foot < SHALLOW then
		return "water"
	end
	return BY_MATERIAL[humanoid.FloorMaterial] or "stone"
end

-- Для катсцен: какая это поверхность и шаг по ней. part — у чьих ног звучит.
function Footsteps.kind(material: Enum.Material): string
	return if material == M.Metal or material == M.DiamondPlate
		then "metal"
		else BY_MATERIAL[material] or "stone"
end

local actors: { [BasePart]: Walker } = setmetatable({}, { __mode = "k" }) :: any

function Footsteps.hit(part: BasePart, kind: string, power: number)
	local walker = actors[part]
	if not walker then
		walker = {
			root = part,
			humanoid = nil :: any, -- походку ведёт сцена
			sounds = {},
			last = part.Position,
			walked = 0,
			inAir = false,
			token = 0,
		}
		actors[part] = walker
	end
	step(walker, if SURFACES[kind] then kind else "wood", power)
end

local function follow(character: Model)
	local root = character:WaitForChild("HumanoidRootPart", 20)
	local humanoid = character:WaitForChild("Humanoid", 20)
	if not root or not root:IsA("BasePart") or not humanoid or not humanoid:IsA("Humanoid") then
		return
	end
	-- Стандартный звук бега: скрипт Roblox включает его сам, поэтому держим громкость на нуле.
	local function mute(inst: Instance)
		if inst:IsA("Sound") and inst.Name == "Running" then
			inst.Volume = 0
			inst:GetPropertyChangedSignal("Volume"):Connect(function()
				if inst.Volume > 0 then
					inst.Volume = 0
				end
			end)
		end
	end
	for _, inst in root:GetChildren() do
		mute(inst)
	end
	root.ChildAdded:Connect(mute)
	walkers[character] = {
		root = root,
		humanoid = humanoid,
		sounds = {},
		last = root.Position,
		walked = 0,
		inAir = false,
		token = 0,
	}
	character.Destroying:Connect(function()
		walkers[character] = nil
	end)
end

-- Своя запись дна доступна — берём её. PreloadAsync тут врёт: говорит Success и для звука, которого
-- игре не дают. Верим только IsLoaded.
local function tryOwn()
	local probe = Instance.new("Sound")
	probe.SoundId = OWN
	probe.Parent = SoundService
	local since = os.clock()
	while not probe.IsLoaded and os.clock() - since < 30 do
		task.wait(0.5)
	end
	if probe.IsLoaded and probe.TimeLength > 0 then
		SURFACES.deep = { takes = sandy(4, 0.16), pitch = 1, length = 0.5 }
	end
	probe:Destroy()
end

function Footsteps.start()
	task.spawn(tryOwn)
	local function join(player: Player)
		player.CharacterAdded:Connect(follow)
		player.CharacterRemoving:Connect(function(character)
			walkers[character] = nil
		end)
		if player.Character then
			task.spawn(follow, player.Character)
		end
	end
	for _, player in Players:GetPlayers() do
		join(player)
	end
	Players.PlayerAdded:Connect(join)

	RunService.Heartbeat:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		for _, walker in walkers do
			local at = walker.root.Position
			local move = (at - walker.last) * Vector3.new(1, 0, 1)
			walker.last = at
			if (at - eye).Magnitude > RANGE then
				continue
			end
			local state = walker.humanoid:GetState()
			local grounded = walker.humanoid.FloorMaterial ~= M.Air
				and state ~= Enum.HumanoidStateType.Swimming
			if not grounded then
				walker.inAir = state ~= Enum.HumanoidStateType.Swimming
				walker.walked = STRIDE * 0.6 -- после прыжка первый шаг слышен скоро
				continue
			end
			if walker.inAir then
				walker.inAir = false
				walker.walked = 0
				step(walker, surfaceOf(walker), 1.35) -- приземление
				continue
			end
			-- Больше пяти студов за кадр — это телепорт (возврат с катсцены), а не бег.
			walker.walked += if move.Magnitude > 5 then 0 else move.Magnitude
			if walker.walked >= STRIDE then
				walker.walked = 0
				step(walker, surfaceOf(walker), 1)
			end
		end
	end)
end

return Footsteps
