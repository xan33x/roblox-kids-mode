--!strict
-- Поплавок удочки: у каждой свой (art/harbor/lures.py), в цветах удочки, со светом и искрами.
-- Снизу три хромовых когтя: в полёте сжаты, над яйцом раскрываются и хватают его.
-- Качается на леске, крутится в полёте. Только вид, живёт в катсцене (Controllers/Cast).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local RodModel = require(ReplicatedStorage.Shared.RodModel)
local Ui = require(script.Parent.Ui)

local Lure = {}

export type Lure = {
	model: Model,
	core: BasePart, -- середина поплавка; на ней LineEnd — сюда привязана леска
	place: (at: CFrame, size: number) -> (),
	hang: (from: Vector3, long: number, size: number, dt: number) -> (), -- качается на леске
	claws: (open: number, reach: number) -> (), -- 0 — сжаты, 1 — раскрыты; reach — длина
	grip: (egg: CFrame, high: number, size: number) -> (), -- держит яйцо высотой high сверху
	lit: (light: boolean, trail: boolean) -> (),
	hide: () -> (),
}

local WHITE, INK = Color3.fromRGB(248, 250, 255), Color3.fromRGB(12, 11, 22)
local CHROME = Color3.fromRGB(206, 216, 232)
local HINGE = CFrame.new(0, -1.02, -0.3)
local CLOSED, OPEN = -0.25, 1.15 -- наклон когтей, радиан
local GRIP, REACH = 0.36, 2.1 -- и как они держат яйцо
local SEAT = 1.32 -- от середины поплавка до макушки яйца
local EGG = 7.2 -- высота яйца, под которую подобраны GRIP и REACH

type Piece = { part: BasePart, at: CFrame, size: Vector3, claw: number, spin: boolean }

local function source(): Instance?
	local models = ReplicatedStorage.Shared:FindFirstChild("Models")
	local folder = if models then models:FindFirstChild("social") else nil
	return if folder then folder:FindFirstChild("lures") else nil
end

function Lure.build(tier: number, parent: Instance): Lure
	local look = RodModel.palette(tier)
	local model = Instance.new("Model")
	model.Name = "Lure"
	local core: BasePart = Ui.new("Part", {
		Name = "Core",
		Shape = Enum.PartType.Ball,
		Size = Vector3.one * 0.2,
		Transparency = 1,
		Anchored = true,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
		Parent = model,
	})
	model.PrimaryPart = core
	local pieces: { Piece } = {}
	local function dress(part: BasePart, name: string)
		part.Reflectance = 0
		part.Material = Enum.Material.SmoothPlastic
		if name == "Body" then
			part.Color, part.Material, part.Reflectance = look.body, look.material, look.shine
		elseif name == "Trim" then
			part.Color, part.Reflectance = look.trim, 0.12
		elseif name == "Glow" or name == "Iris" or name == "ClawGlow" then
			part.Color, part.Material = look.glow, Enum.Material.Neon
		elseif name == "Spin" then
			part.Color = look.spin or look.glow
			part.Material = if look.spin then Enum.Material.SmoothPlastic else Enum.Material.Neon
			part.Reflectance = if look.spin then 0.08 else 0
		elseif name == "White" then
			part.Color = WHITE
		elseif name == "Dark" then
			part.Color, part.Reflectance = INK, 0.1
		elseif name == "Claw" then
			part.Color, part.Reflectance = CHROME, 0.5
		end
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Parent = model
	end
	local origin = source()
	if origin then
		local yaw = origin:GetAttribute("Yaw")
		local turn = CFrame.Angles(0, math.rad(if typeof(yaw) == "number" then yaw else 0), 0)
		local prefix = "T" .. math.clamp(tier, 1, 12) .. "_"
		for _, inst in origin:GetDescendants() do
			if not inst:IsA("BasePart") then
				continue
			end
			local claw = inst.Name == "Claw" or inst.Name == "ClawGlow"
			if not claw and string.sub(inst.Name, 1, #prefix) ~= prefix then
				continue
			end
			local name = if claw then inst.Name else string.sub(inst.Name, #prefix + 1)
			for k = 1, if claw then 3 else 1 do
				local part = inst:Clone()
				part.Name = name
				dress(part, name)
				table.insert(pieces, {
					part = part,
					at = turn * inst.CFrame,
					size = inst.Size,
					claw = if claw then k else 0,
					spin = name == "Spin",
				})
			end
		end
	else
		-- Модель ещё не загружена в проект: простой шарик, чтобы сцена не сломалась.
		local ball = Ui.new("Part", { Shape = Enum.PartType.Ball })
		dress(ball, "Body")
		pieces[1] = {
			part = ball,
			at = CFrame.identity,
			size = Vector3.one * 1.5,
			claw = 0,
			spin = false,
		}
	end

	local lineEnd = Ui.new("Attachment", { Name = "LineEnd", Parent = core })
	local low = Ui.new("Attachment", { Parent = core })
	local light = Ui.new("PointLight", {
		Name = "Glow",
		Color = look.glow,
		Range = 5,
		Brightness = 0.5,
		Shadows = false,
		Parent = core,
	})
	local trail = Ui.new("Trail", {
		Attachment0 = lineEnd,
		Attachment1 = low,
		Lifetime = 0.4,
		LightEmission = 0.7,
		Color = ColorSequence.new(look.glow:Lerp(WHITE, 0.5), look.glow),
		Transparency = NumberSequence.new(0.4, 1),
		WidthScale = NumberSequence.new(1, 0),
		Enabled = false,
		Parent = core,
	})
	RodModel.emit(tier, core, 1)

	local open, reach = 0, 1
	local bob: Vector3? = nil
	local hangs = 0 -- длина лески сейчас: меняется плавно
	local speed = Vector3.zero
	local parts: { BasePart } = { core }
	for _, piece in pieces do
		table.insert(parts, piece.part)
	end
	local sized, reached = 0, 0
	local lean = CLOSED

	local self: Lure
	self = {
		model = model,
		core = core,
		place = function(at: CFrame, size: number)
			local resize = math.abs(size - sized) > 0.001 or math.abs(reach - reached) > 0.001
			if resize then
				sized, reached = size, reach
				for _, piece in pieces do
					piece.part.Size = piece.size * size * (if piece.claw > 0 then reach else 1)
				end
				lineEnd.Position = Vector3.new(0, 1.6 * size, 0)
				low.Position = Vector3.new(0, -0.9 * size, 0)
			end
			local t = os.clock()
			local whirl = CFrame.Angles(0, t * 2.6, 0)
			local frames: { CFrame } = { at }
			for i, piece in pieces do
				local local_ = piece.at
				if piece.claw > 0 then
					local hinge = CFrame.Angles(0, piece.claw * math.pi * 2 / 3 + 0.5, 0)
						* HINGE
						* CFrame.Angles(lean, 0, 0)
					local_ = hinge * CFrame.new(local_.Position * reach) * local_.Rotation
				elseif piece.spin then
					local_ = whirl * local_
				end
				frames[i + 1] = at * (CFrame.new(local_.Position * size) * local_.Rotation)
			end
			workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
			-- Огоньки дышат.
			light.Brightness = 0.5 + 0.2 * math.sin(t * 4)
		end,
		hang = function(from: Vector3, long: number, size: number, dt: number)
			hangs = if bob then hangs + (long - hangs) * (1 - math.exp(-5 * dt)) else long
			long = hangs
			-- Груз на леске: отстаёт от кончика удочки, раскачивается и успокаивается.
			local now = bob or from - Vector3.new(0, long, 0)
			local t = os.clock()
			local step = math.min(dt, 0.05)
			local wind = Vector3.new(math.sin(t * 1.3) * 5, 0, math.cos(t * 0.9) * 3)
			speed += (Vector3.new(0, -60, 0) + wind - speed * 1.4) * step
			local free = now + speed * step
			local rope = free - from
			local fixed = from
				+ (if rope.Magnitude > 0.01 then rope.Unit else -Vector3.yAxis) * long
			speed = (fixed - now) / math.max(step, 1 / 240)
			if speed.Magnitude > 60 then
				speed = speed.Unit * 60
			end
			bob = fixed
			local up = (from - fixed).Unit
			local side = up:Cross(Vector3.zAxis)
			side = if side.Magnitude > 0.05 then side.Unit else Vector3.xAxis
			local cf = CFrame.fromMatrix(fixed, side, up)
			-- Медленно поворачивается то одним, то другим боком: лицо почти всегда видно.
			self.place(cf * CFrame.Angles(0, math.pi + math.sin(t * 0.8) * 0.6, 0), size)
		end,
		claws = function(value: number, long: number)
			open, reach = value, long
			lean = CLOSED + (OPEN - CLOSED) * open
		end,
		grip = function(egg: CFrame, high: number, size: number)
			-- Когти подобраны под яйцо высотой EGG: к другому поплавок просто масштабируется.
			local k = high / EGG * size
			reach, lean = REACH, GRIP
			self.place(egg * CFrame.new(0, high * size / 2 + SEAT * k, 0), k)
		end,
		lit = function(on: boolean, tail: boolean)
			light.Enabled = on
			trail.Enabled = tail
		end,
		hide = function()
			for _, inst in model:GetDescendants() do
				if inst:IsA("BasePart") then
					inst.Transparency = 1
				elseif
					inst:IsA("PointLight")
					or inst:IsA("Trail")
					or inst:IsA("ParticleEmitter")
				then
					inst.Enabled = false
				end
			end
		end,
	}
	model.Parent = parent
	return self
end

Lure.Grip = GRIP
Lure.Reach = REACH
Lure.Seat = SEAT
Lure.Closed = CLOSED
Lure.Open = OPEN

return Lure
