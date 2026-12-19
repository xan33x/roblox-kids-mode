--!strict
-- Строит карту прототипа из простых деталей: земля, 8 баз в ряд, 3 зоны с плюшами.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)

local World = {}

function World.create(className: string, props: { [string]: any }): any
	local inst: any = Instance.new(className :: any)
	for key, value in props do
		if key ~= "Parent" then
			inst[key] = value
		end
	end
	if props.Parent then
		inst.Parent = props.Parent
	end
	return inst
end

function World.label(adornee: BasePart, text: string, offsetY: number, color: Color3?): TextLabel
	local gui = World.create("BillboardGui", {
		Size = UDim2.fromOffset(240, 64),
		StudsOffset = Vector3.new(0, offsetY, 0),
		MaxDistance = 120,
		Adornee = adornee,
		Parent = adornee,
	})
	return World.create("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = text,
		TextScaled = true,
		Font = Enum.Font.GothamBlack,
		TextColor3 = color or Color3.new(1, 1, 1),
		TextStrokeTransparency = 0.2,
		Parent = gui,
	})
end

local function block(props: { [string]: any }): Part
	props.Anchored = true
	props.TopSurface = Enum.SurfaceType.Smooth
	props.BottomSurface = Enum.SurfaceType.Smooth
	return World.create("Part", props)
end

function World.build(): ({ Types.BaseInfo }, { Types.ZoneInfo }, Folder)
	local folder: Folder = World.create("Folder", { Name = "PlushWorld", Parent = workspace })

	block({
		Name = "Ground",
		Size = Vector3.new(320, 1, 320),
		Position = Vector3.new(0, -0.5, 110),
		Color = Color3.fromRGB(120, 200, 120),
		Material = Enum.Material.Grass,
		Parent = folder,
	})
	World.create("SpawnLocation", {
		Name = "Lobby",
		Anchored = true,
		Size = Vector3.new(10, 1, 10),
		Position = Vector3.new(0, 0.5, -30),
		Neutral = true,
		Duration = 0,
		Parent = folder,
	})

	local bases: { Types.BaseInfo } = {}
	local startX = -((Config.Base.Count - 1) * Config.Base.Spacing) / 2
	for i = 1, Config.Base.Count do
		local x = startX + (i - 1) * Config.Base.Spacing
		local model: Model = World.create("Model", { Name = "Base" .. i, Parent = folder })
		local floor = block({
			Name = "Floor",
			Size = Vector3.new(26, 1, 26),
			Position = Vector3.new(x, 0.5, 0),
			Color = Color3.fromHSV((i - 1) / Config.Base.Count, 0.35, 1),
			Material = Enum.Material.SmoothPlastic,
			Parent = model,
		})
		local pad = block({
			Name = "Pad",
			Size = Vector3.new(6, 0.4, 6),
			Position = Vector3.new(x, 1.2, 0),
			Color = Color3.fromRGB(255, 240, 120),
			Material = Enum.Material.Neon,
			Parent = model,
		})
		local slots: { Part } = {}
		for s = 1, Config.Base.SlotCount do
			local angle = (s - 1) / Config.Base.SlotCount * math.pi * 2
			slots[s] = block({
				Name = "Slot" .. s,
				Size = Vector3.new(3, 1, 3),
				Position = Vector3.new(x + math.cos(angle) * 9, 1.5, math.sin(angle) * 9),
				Color = Color3.fromRGB(250, 250, 250),
				Material = Enum.Material.SmoothPlastic,
				Parent = model,
			})
		end
		model.PrimaryPart = floor
		bases[i] = {
			index = i,
			floor = floor,
			pad = pad,
			slots = slots,
			sign = World.label(pad, "Свободная база", 7),
		}
	end

	local zones: { Types.ZoneInfo } = {}
	for zi, zc in Config.Zones do
		local size = Vector3.new(240, 0.2, zc.depth)
		local center = Vector3.new(0, 0.11, zc.z)
		block({
			Name = "Zone" .. zi,
			CanCollide = false,
			Size = size,
			Position = center,
			Color = Color3.fromHSV(0.1 + zi * 0.2, 0.4, 0.95),
			Transparency = 0.3,
			Material = Enum.Material.SmoothPlastic,
			Parent = folder,
		})
		local post = block({
			Name = "ZoneSign" .. zi,
			Size = Vector3.new(1, 8, 1),
			Position = Vector3.new(0, 4, zc.z - zc.depth / 2),
			Color = Color3.fromRGB(90, 70, 50),
			Parent = folder,
		})
		local requirement = if zc.minSpeedLevel > 0
			then string.format("нужна скорость %d", zc.minSpeedLevel)
			else "для всех"
		World.label(post, string.format("%s · %s", zc.name, requirement), 6)
		zones[zi] = { index = zi, config = zc, center = center, size = size }
	end

	return bases, zones, folder
end

return World
