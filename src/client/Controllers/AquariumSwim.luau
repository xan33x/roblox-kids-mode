--!strict
-- Живые рыбы: сервер ставит их неподвижно, клиент водит по аквариуму (тег AquariumFish)
-- и машет хвостом, в том числе рыбе над головой игрока (тег CarriedFish). Движение только
-- у себя на экране, поэтому сеть не нагружается; дальние рыбы не анимируются.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local FishFx = require(script.Parent.Parent.FishFx)
local FishModel = require(ReplicatedStorage.Shared.FishModel)

local AquariumSwim = {
	veiled = false, -- идёт катсцена: рыбы над головами не светятся (Controllers/Cast)
}

local FX_DISTANCE = 90 -- дальше сияния и искр не видно, выключаем
local MAX_DISTANCE = 140 -- дальше камеры рыбы стоят на месте (раздел 3.5, производительность)

type Swimmer = {
	rig: FishModel.Rig,
	home: Vector3?, -- nil — рыбу несёт игрок, по кругу она не плавает
	wide: number, -- полуоси овала, по которому плавает
	deep: number,
	turn: CFrame, -- поворот аквариума
	speed: number,
	phase: number,
	fx: FishFx.Handle?, -- сияние редкости и искры мутации
}

-- Вызывать, когда рыба дошла с сервера целиком: до этого и кости, и место неизвестны.
local function settle(model: Model, swims: boolean): Swimmer
	local function attr(name: string, default: number): number
		local value = model:GetAttribute(name)
		return if typeof(value) == "number" then value else default
	end
	return {
		rig = FishModel.rig(model),
		home = if swims then model:GetPivot().Position else nil,
		wide = attr("SwimX", 4),
		deep = attr("SwimZ", 3),
		turn = CFrame.Angles(0, attr("SwimTurn", 0), 0),
		speed = 0.25 + math.random() * 0.35,
		phase = math.random() * math.pi * 2,
		fx = FishFx.attach(model, not swims, if swims then 0.6 else 1),
	}
end

function AquariumSwim.start()
	local waiting: { [Model]: boolean } = {} -- ещё в пути; значение — плавает ли сама
	local swimmers: { [Model]: Swimmer } = {}

	local function add(inst: Instance, swims: boolean)
		if inst:IsA("Model") then
			waiting[inst] = swims
		end
	end
	local tags: { [string]: boolean } = { AquariumFish = true, CarriedFish = false }
	for tag, swims in tags do
		for _, inst in CollectionService:GetTagged(tag) do
			add(inst, swims)
		end
		CollectionService:GetInstanceAddedSignal(tag):Connect(function(inst)
			add(inst, swims)
		end)
		CollectionService:GetInstanceRemovedSignal(tag):Connect(function(inst)
			if inst:IsA("Model") then
				waiting[inst] = nil
				swimmers[inst] = nil
			end
		end)
	end

	RunService.RenderStepped:Connect(function()
		local eye = workspace.CurrentCamera.CFrame.Position
		local t = os.clock()
		for model, swims in waiting do
			if FishModel.arrived(model) then
				waiting[model] = nil
				swimmers[model] = settle(model, swims)
			end
		end
		for model, s in swimmers do
			local home = s.home
			local away = ((home or model:GetPivot().Position) - eye).Magnitude
			if s.fx then
				s.fx.enable(away < FX_DISTANCE and (home ~= nil or not AquariumSwim.veiled))
			end
			if away > MAX_DISTANCE then
				continue
			end
			FishModel.animate(s.rig, t + s.phase)
			if home then
				local a = t * s.speed + s.phase
				local pos = home
					+ s.turn
						* Vector3.new(
							math.cos(a) * s.wide,
							math.sin(a * 1.7) * 0.8,
							math.sin(a) * s.deep
						)
				local ahead = s.turn * Vector3.new(-math.sin(a) * s.wide, 0, math.cos(a) * s.deep)
				model:PivotTo(CFrame.lookAlong(pos, ahead))
			end
		end
	end)
end

return AquariumSwim
