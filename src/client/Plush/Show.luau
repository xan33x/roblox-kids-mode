--!strict
-- Всё, что вокруг хинкаля во время трюков: след катаны, фрукты, сок, удар о землю, пыль.
-- Только на экране игрока, без столкновений и без влияния на правила.

local Debris = game:GetService("Debris")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local Fruits = require(script.Parent.Fruits)
local Hinkal = require(script.Parent.Hinkal)

local SLICE = Hinkal.SLICE
local JUICE = { "FF5A50", "FFE45C", "FFA65C", "FF4A63" }
local SPARK = "rbxasset://textures/particles/sparkles_main.dds"
local SMOKE = "rbxasset://textures/particles/smoke_main.dds"

type Fruit = { parts: { MeshPart }, size: Vector3 }

export type Show = {
	root: BasePart,
	base: Attachment,
	tip: Attachment,
	trail: Trail,
	glint: ParticleEmitter,
	dust: ParticleEmitter,
	ground: Attachment,
	lastTip: Vector3?,
	lastHold: number,
	lastTime: number,
	gesture: string?,
	origin: CFrame?,
	fruits: { Fruit }?,
	folder: Folder?,
}

local Show = {}

local function make(class: string, properties: { [string]: any }): any
	local item = Instance.new(class) :: any
	for key, value in properties do
		if key ~= "Parent" then
			item[key] = value
		end
	end
	item.Parent = properties.Parent
	return item
end

local function fade(from: number): NumberSequence
	return NumberSequence.new(from, 1)
end

function Show.new(root: BasePart): Show
	local base = make("Attachment", { Name = "BladeBase", Parent = root })
	local tip = make("Attachment", { Name = "BladeTip", Parent = root })
	local ground = make("Attachment", { Name = "Ground", Parent = root })
	return {
		root = root,
		base = base,
		tip = tip,
		ground = ground,
		trail = make("Trail", {
			Attachment0 = base,
			Attachment1 = tip,
			Color = ColorSequence.new(Color3.fromHex("FFFFFF"), Color3.fromHex("FF6B75")),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.35),
				NumberSequenceKeypoint.new(1, 1),
			}),
			LightEmission = 0.7,
			LightInfluence = 0.2,
			Lifetime = 0.16,
			MinLength = 0.02,
			Enabled = false,
			Parent = root,
		}),
		glint = make("ParticleEmitter", {
			Texture = SPARK,
			Enabled = false,
			Lifetime = NumberRange.new(0.2, 0.45),
			Speed = NumberRange.new(1, 4),
			SpreadAngle = Vector2.new(180, 180),
			Size = NumberSequence.new(0.5, 0),
			LightEmission = 1,
			Parent = tip,
		}),
		dust = make("ParticleEmitter", {
			Texture = SMOKE,
			Enabled = false,
			Color = ColorSequence.new(Color3.fromHex("FFF3DC")),
			Lifetime = NumberRange.new(0.35, 0.7),
			Speed = NumberRange.new(3, 7),
			SpreadAngle = Vector2.new(75, 75),
			Size = NumberSequence.new(0.5, 1.6),
			Transparency = fade(0.55),
			Drag = 4,
			Rotation = NumberRange.new(0, 360),
			Parent = ground,
		}),
		lastTip = nil,
		lastHold = 0,
		lastTime = 0,
		gesture = nil,
		origin = nil,
		fruits = nil,
		folder = nil,
	}
end

-- Убрать фрукты и след: трюк закончился, его прервали или хинкаль далеко.
function Show.clear(show: Show)
	show.trail.Enabled = false
	show.gesture = nil
	show.origin = nil
	show.fruits = nil
	show.lastTip = nil
	if show.folder then
		show.folder:Destroy()
		show.folder = nil
	end
end

local function takeFruits(show: Show)
	local templates = ReplicatedStorage.Shared:FindFirstChild("Fruits")
	if not templates then
		return
	end
	local folder = make("Folder", { Name = "SlicedFruits", Parent = Workspace })
	local list: { Fruit } = {}
	for i = 1, Fruits.COUNT do
		local template = templates:FindFirstChild(Fruits.at(i, 0).kind)
		if not template or not template:IsA("MeshPart") then
			folder:Destroy()
			return
		end
		local parts = {}
		for side = 1, 2 do
			local part = template:Clone()
			part.Anchored = true
			part.CanCollide, part.CanQuery, part.CanTouch = false, false, false
			part.Transparency = 1
			part.Parent = folder
			parts[side] = part
		end
		list[i] = { parts = parts, size = template.Size }
	end
	show.folder = folder
	show.fruits = list
end

local function effectPart(properties: { [string]: any }, life: number): BasePart
	local part = make("Part", {
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		CastShadow = false,
		Material = Enum.Material.Neon,
	})
	for key, value in properties do
		part[key] = value
	end
	part.Parent = Workspace
	Debris:AddItem(part, life)
	return part
end

-- Вспышка разреза: яркая полоса вдоль клинка, брызги сока и искры.
local function slash(show: Show, i: number, origin: CFrame)
	local fruit = Fruits.at(i, SLICE.cuts[i])
	local middle = origin
		* fruit.halves[1].cframe.Position:Lerp(fruit.halves[2].cframe.Position, 0.5)
	local facing = origin.Rotation * CFrame.Angles(0, math.rad(SLICE.turns[i]), 0)
	local along = if i == Fruits.COUNT
		then CFrame.Angles(0, 0, math.rad(8))
		else CFrame.Angles(0, 0, math.rad(90)) * CFrame.Angles(
			0,
			math.rad(if i == 2 then -30 else 30),
			0
		)
	local line = effectPart({
		Color = Color3.fromHex("FFFDF2"),
		Size = Vector3.new(1.2, 0.09, 0.09),
		CFrame = CFrame.new(middle) * facing * along,
	}, 0.5)
	TweenService
		:Create(line, TweenInfo.new(0.3, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Size = Vector3.new(6, 0.01, 0.01),
			Transparency = 1,
		})
		:Play()
	local point = make("Attachment", { WorldPosition = middle, Parent = Workspace.Terrain })
	point.WorldPosition = middle
	Debris:AddItem(point, 1.2)
	local juice = make("ParticleEmitter", {
		Texture = SPARK,
		Enabled = false,
		Color = ColorSequence.new(Color3.fromHex(JUICE[i])),
		Lifetime = NumberRange.new(0.35, 0.8),
		Speed = NumberRange.new(4, 11),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, -22, 0),
		Drag = 2,
		Size = NumberSequence.new(0.42, 0.08),
		LightEmission = 0.35,
		Parent = point,
	})
	juice:Emit(if i == Fruits.COUNT then 34 else 18)
	show.glint:Emit(4)
end

-- Удар о землю: расходится кольцо, летит пыль, по земле бьют короткие лучи.
local function slam(show: Show, origin: CFrame)
	show.dust:Emit(36)
	local floor = origin * CFrame.new(0, 0.06, 0)
	for k, color in { "FFFFFF", "FF3B48" } do
		local ring = effectPart({
			Shape = Enum.PartType.Cylinder,
			Color = Color3.fromHex(color),
			Transparency = 0.1,
			Size = Vector3.new(0.04, 1.5, 1.5),
			CFrame = floor * CFrame.new(0, 0.02 * k, 0) * CFrame.Angles(0, 0, math.pi / 2),
		}, 0.7)
		TweenService:Create(
			ring,
			TweenInfo.new(0.42 + 0.14 * k, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ Size = Vector3.new(0.02, 6 + 2 * k, 6 + 2 * k), Transparency = 1 }
		):Play()
	end
	for k = 1, 9 do
		local turn = floor * CFrame.Angles(0, (k + 0.3 * (k % 2)) / 9 * 2 * math.pi, 0)
		local ray = effectPart({
			Color = Color3.fromHex("FFE9B8"),
			Transparency = 0.15,
			Size = Vector3.new(0.2, 0.06, 0.9),
			CFrame = turn * CFrame.new(0, 0.05, -1.5),
		}, 0.6)
		TweenService
			:Create(ray, TweenInfo.new(0.36, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
				Size = Vector3.new(0.02, 0.02, 1.5),
				CFrame = turn * CFrame.new(0, 0.05, -3.6 - 0.6 * (k % 2)),
				Transparency = 1,
			})
			:Play()
	end
end

-- Каждый кадр: body — посчитанное тело, gesture и t — какой трюк идёт, yaw — куда смотрит хинкаль.
function Show.update(
	show: Show,
	body: Hinkal.Body,
	gesture: string?,
	t: number,
	yaw: number,
	dt: number
)
	local base, tip = Hinkal.blade(body, 0.9), Hinkal.blade(body, Hinkal.TIP)
	show.base.Position, show.tip.Position = base, tip
	local last = show.lastTip or tip
	local speed = (tip - last).Magnitude / math.max(dt, 1 / 240)
	show.lastTip = tip
	show.trail.Enabled = body.hold > 0.95 and speed > 14
	if body.hold > 0.6 and show.lastHold <= 0.6 or body.hold < 0.1 and show.lastHold >= 0.1 then
		show.glint:Emit(7) -- блеснула: выхватил или убрал
	end
	show.lastHold = body.hold

	local place = body.frames.Root * Vector3.new(0, 1.15, 0)
	show.ground.Position = Vector3.new(place.X, 0.15, place.Z)
	if body.lie > 0.7 and math.random() < dt * 16 then
		show.dust:Emit(1)
	end

	if gesture ~= show.gesture then
		Show.clear(show)
		show.gesture = gesture
		show.lastTip = tip
		show.lastTime = t
	end
	local function passed(moment: number): boolean
		return show.lastTime < moment and t >= moment
	end
	if gesture == "Backflip" then
		if passed(0.42) or passed(1.14) then
			show.dust:Emit(9)
		end
	elseif gesture == "BarrelRoll" then
		if passed(0.75) or passed(3) then
			show.dust:Emit(8)
		end
	elseif gesture == "FruitSlice" then
		-- Хинкаль уже повернулся к игроку: дальше фрукты живут в мире, а не на нём.
		if not show.origin and t >= SLICE.tosses[1] - 0.02 and t < SLICE.tosses[1] + 0.5 then
			show.origin = show.root.CFrame * CFrame.Angles(0, yaw, 0)
			takeFruits(show)
		end
		local origin = show.origin
		if origin then
			for i, fruit in show.fruits or {} do
				local state = Fruits.at(i, t)
				for side, part in fruit.parts do
					local half = state.halves[side]
					part.Transparency = if state.shown then 0 else 1
					part.Size = fruit.size * half.scale
					-- Пока фрукт растёт, половинки держатся вместе.
					local other = state.halves[3 - side].cframe.Position
					local middle = half.cframe.Position:Lerp(other, 0.5)
					local near =
						middle:Lerp(half.cframe.Position, if state.cut then 1 else half.scale)
					part.CFrame = origin * (half.cframe.Rotation + near)
				end
			end
			for i, moment in SLICE.cuts do
				if passed(moment) then
					slash(show, i, origin)
				end
			end
			if passed(SLICE.jump) then
				show.dust:Emit(10)
			end
			if passed(SLICE.land) then
				slam(show, origin)
			end
		end
	end
	show.lastTime = t
end

return Show
