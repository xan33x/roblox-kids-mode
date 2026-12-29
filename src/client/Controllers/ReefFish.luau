--!strict
-- Живое море у пирса: стайки мелких рыб кружат над рифом, мимо проплывают черепаха и скат,
-- а дальше в заливе стайка дельфинов выпрыгивает из воды.
-- Их нельзя поймать, это украшение: у каждого игрока свои, сервер о них не знает.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AquariumSwim = require(script.Parent.AquariumSwim)
local Config = require(ReplicatedStorage.Shared.Config)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
local SeaFx = require(script.Parent.Parent.SeaFx)
local Ui = require(script.Parent.Parent.Ui)

local ReefFish = {}

local WATER = Config.Harbor.WaterLevel
local RANGE = 130 -- дальше камеры не двигаем

type Shoal = {
	id: string,
	count: number,
	size: number,
	center: Vector3, -- Y — глубина под водой
	wide: number, -- полуоси круга
	deep: number,
	speed: number, -- оборотов в минуту; минус — в другую сторону
}
local SHOALS: { Shoal } = {
	{
		id = "sardine",
		count = 7,
		size = 1.7,
		center = Vector3.new(-33, 1.2, 24),
		wide = 12,
		deep = 8,
		speed = 3.2,
	},
	{
		id = "clownfish",
		count = 5,
		size = 1.5,
		center = Vector3.new(32, 1.2, 21),
		wide = 9,
		deep = 6,
		speed = -3,
	},
	{
		id = "damselfish",
		count = 6,
		size = 1.5,
		center = Vector3.new(21, 1.5, 42),
		wide = 11,
		deep = 8,
		speed = 2.6,
	},
	{
		id = "angelfish",
		count = 4,
		size = 2,
		center = Vector3.new(-21, 1.5, 42),
		wide = 10,
		deep = 8,
		speed = -2.2,
	},
	{
		id = "parrotfish",
		count = 4,
		size = 2.3,
		center = Vector3.new(57, 1.5, 34),
		wide = 12,
		deep = 9,
		speed = 2,
	},
	{
		id = "sea_turtle",
		count = 1,
		size = 5,
		center = Vector3.new(-4, 1.7, 46),
		wide = 36,
		deep = 13,
		speed = 0.8,
	},
	{
		id = "manta_ray",
		count = 1,
		size = 7,
		center = Vector3.new(6, 3, 66),
		wide = 46,
		deep = 14,
		speed = -0.75,
	},
	-- Глубже: косяки кружат у кромки «Голубой дыры» и в лесу водорослей.
	{
		id = "anchovy",
		count = 9,
		size = 1.6,
		center = Vector3.new(0, 11, 74),
		wide = 17,
		deep = 15,
		speed = 3.4,
	},
	{
		id = "clownfish",
		count = 5,
		size = 1.6,
		center = Vector3.new(-42, 12, 74),
		wide = 9,
		deep = 8,
		speed = -2.6,
	},
	{
		id = "angelfish",
		count = 5,
		size = 2.1,
		center = Vector3.new(44, 12, 80),
		wide = 11,
		deep = 9,
		speed = 2.2,
	},
	{
		id = "damselfish",
		count = 6,
		size = 1.6,
		center = Vector3.new(0, 14, 102),
		wide = 26,
		deep = 7,
		speed = -2,
	},
	-- У границы плавания, среди мин.
	{
		id = "sardine",
		count = 8,
		size = 1.7,
		center = Vector3.new(-46, 15, 116),
		wide = 18,
		deep = 9,
		speed = 2.6,
	},
	{
		id = "parrotfish",
		count = 5,
		size = 2.4,
		center = Vector3.new(42, 17, 118),
		wide = 17,
		deep = 9,
		speed = -2.1,
	},
	{
		id = "seahorse",
		count = 3,
		size = 1.8,
		center = Vector3.new(-52, 9, 60),
		wide = 6,
		deep = 5,
		speed = 1.4,
	},
}

-- Дельфины: стайка плывёт по овалу и раз в несколько секунд прыгает друг за другом.
local PODS = {
	{ count = 3, size = 5, center = Vector3.new(-20, 0, 132), wide = 58, deep = 20, speed = 17 },
}
local POD_RANGE = 300
local LEAP = 1.35 -- секунд в воздухе
local EVERY = 7 -- между прыжками одного дельфина

type Dolphin = {
	model: Model,
	rig: any,
	pod: number,
	order: number,
	a: number, -- место на овале
	wet: boolean, -- под водой
}

type Swimmer = { model: Model, rig: any, shoal: Shoal, lag: number, off: Vector3 }

function ReefFish.start()
	local folder = Ui.new("Folder", { Name = "ReefFish", Parent = workspace })
	local swimmers: { Swimmer } = {}
	task.spawn(function()
		for _, shoal in SHOALS do
			for i = 1, shoal.count do
				if not FishModel.has(shoal.id) then
					continue
				end
				local model = FishModel.create(FishModel.light(shoal.id), shoal.size, nil)
				model.Parent = folder
				table.insert(swimmers, {
					model = model,
					rig = FishModel.rig(model),
					shoal = shoal,
					lag = i * 0.16 + math.random() * 0.1,
					off = Vector3.new(
						math.random() * 3 - 1.5,
						math.random() * 0.8 - 0.4,
						math.random() * 3 - 1.5
					) * (if shoal.count > 1 then 1 else 0),
				})
				task.wait() -- по одной за кадр, чтобы вход не дёргался
			end
		end
	end)
	local dolphins: { Dolphin } = {}
	task.spawn(function()
		if not FishModel.has("dolphin") then
			return
		end
		for index, pod in PODS do
			for order = 1, pod.count do
				local size = pod.size * (1 - 0.14 * (order - 1))
				local model = FishModel.create("dolphin", size, nil)
				table.insert(dolphins, {
					model = model,
					rig = FishModel.rig(model),
					pod = index,
					order = order,
					a = -order * 0.13,
					wet = true,
				})
				task.wait()
			end
		end
	end)

	-- Прыжок: дуга над водой, нос идёт по касательной, на входе и выходе всплеск.
	local function swim(one: Dolphin, eye: Vector3, dt: number, t: number)
		local pod = PODS[one.pod]
		local slope = Vector3.new(-math.sin(one.a) * pod.wide, 0, math.cos(one.a) * pod.deep)
		one.a += pod.speed * dt / slope.Magnitude
		local beat = (t - one.order * 0.55) % EVERY
		local k = beat / LEAP
		local up = k < 1
		local at = pod.center
			+ Vector3.new(math.cos(one.a) * pod.wide, 0, math.sin(one.a) * pod.deep)
			+ slope.Unit:Cross(Vector3.yAxis) * (one.order - 2) * 4.5
		local shown = (at - eye).Magnitude < POD_RANGE
		if up == one.wet then
			one.wet = not up
			if shown then
				SeaFx.splash(Vector3.new(at.X, WATER, at.Z), if up then 1 else 1.5)
			end
		end
		-- Между прыжками идёт у самой поверхности: видны спина и плавник.
		local depth = if up
			then 0
			else -1.5 - 1.3 * math.sin((beat - LEAP) / (EVERY - LEAP) * math.pi)
		local high = if up then math.sin(k * math.pi) * 6.5 - 1.5 else depth
		local climb = if up then math.cos(k * math.pi) * 6.5 * math.pi / LEAP / pod.speed else 0
		one.model.Parent = if shown then folder else nil
		if shown then
			one.model:PivotTo(
				CFrame.lookAlong(
					Vector3.new(at.X, WATER + high, at.Z),
					slope.Unit + Vector3.new(0, climb, 0)
				) * CFrame.Angles(0, 0, if up then (one.order - 2) * 0.35 * k else 0)
			)
			FishModel.animate(one.rig, t * (if up then 2.6 else 1.6) + one.order)
		end
	end

	RunService.RenderStepped:Connect(function(dt)
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		-- В катсцене их прячут вместе с рыбами аквариумов: под водой своя сцена.
		folder.Parent = if AquariumSwim.veiled then nil else workspace
		if AquariumSwim.veiled then
			return
		end
		local t = os.clock()
		for _, one in dolphins do
			swim(one, eye, math.min(dt, 0.1), t)
		end
		for _, one in swimmers do
			local s = one.shoal
			local middle = Vector3.new(s.center.X, WATER - s.center.Y, s.center.Z)
			if (middle - eye).Magnitude > RANGE + s.wide then
				continue
			end
			local way = if s.speed < 0 then -1 else 1
			local a = t * s.speed * math.pi / 30 - one.lag * way
			-- Круг неровный: радиус дышит, стайка то сжимается, то растягивается.
			local k = 1 + 0.18 * math.sin(a * 2.3 + s.center.X)
			local at = middle
				+ Vector3.new(math.cos(a) * s.wide * k, 0, math.sin(a) * s.deep * k)
				+ one.off * (1 + 0.3 * math.sin(t * 0.7 + one.lag * 9))
				+ Vector3.new(0, math.sin(t * 1.3 + one.lag * 20) * 0.18, 0)
			local ahead = Vector3.new(-math.sin(a) * s.wide, 0, math.cos(a) * s.deep) * way
			one.model:PivotTo(
				CFrame.lookAlong(at, ahead)
					* CFrame.Angles(0, math.sin(t * 5 + one.lag * 30) * 0.1, 0)
			)
			FishModel.animate(one.rig, t * 1.4 + one.lag * 8)
		end
	end)
end

return ReefFish
