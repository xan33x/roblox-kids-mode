--!strict
-- Живое море у пирса: стайки мелких рыб кружат над рифом, мимо проплывают черепаха и скат.
-- Их нельзя поймать, это украшение: у каждого игрока свои, сервер о них не знает.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local AquariumSwim = require(script.Parent.AquariumSwim)
local Config = require(ReplicatedStorage.Shared.Config)
local FishModel = require(ReplicatedStorage.Shared.FishModel)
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
				local model = FishModel.create(shoal.id, shoal.size, nil)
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
	RunService.RenderStepped:Connect(function()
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
