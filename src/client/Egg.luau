--!strict
-- Яйцо, которое вытаскивают из-под воды вместо рыбы: форма настоящего яйца из множества мелких
-- кубиков (art/harbor/egg.py). Скорлупа, узор и украшения — под биом, где клюнуло: песок и
-- волны, кораллы, листья, огни глубины, лёд, лава. Круглые пятна показывают редкость и меняют
-- цвет, пока считаются иксы (client/HaulScene). В конце скорлупа трескается светом и
-- разлетается кубиками. Только вид: что внутри, уже решил сервер.
-- Яйцо Кракена (зона Egg.Kraken) то же, но живое: его обвивают щупальца, присоски светятся цветом
-- редкости, а спереди моргает глаз и смотрит по сторонам.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local ModelInfo = require(ReplicatedStorage.Shared.ModelInfo)
local Ui = require(script.Parent.Ui)

local Egg = {}

export type Egg = {
	folder: Folder,
	height: number, -- высота при размере 1
	place: (at: CFrame, size: number) -> (),
	gems: (color: Color3, glow: boolean) -> (), -- цвет редкости; glow — пятна светятся
	crack: (stage: number) -> (), -- 1…3, трещин всё больше
	burst: (power: number) -> (), -- разлетается и гаснет само
	-- Только у яйца Кракена: куда смотрит зрачок (−1…1) и закрыт ли глаз. Лицо яйца — ось −Z.
	eye: (x: number, y: number, closed: boolean) -> (),
}

local WHITE = Color3.new(1, 1, 1)
local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

type Look = {
	shell: Color3,
	shade: Color3, -- второй оттенок скорлупы: по нему видны кубики
	pattern: Color3,
	deco: Color3,
	patternGlow: boolean?,
	decoGlow: boolean?,
	shape: number?, -- узор какого биома взять, если своего в модели нет
}
Egg.Kraken = 7
-- По биомам из Config.Zones.
local BIOMES: { Look } = {
	{
		shell = rgb(255, 226, 158),
		shade = rgb(246, 208, 132),
		pattern = rgb(52, 196, 214),
		deco = rgb(255, 122, 74),
	},
	{
		shell = rgb(255, 150, 158),
		shade = rgb(246, 128, 142),
		pattern = rgb(255, 214, 206),
		deco = rgb(190, 70, 200),
	},
	{
		shell = rgb(116, 178, 86),
		shade = rgb(98, 158, 74),
		pattern = rgb(48, 104, 52),
		deco = rgb(168, 230, 72),
	},
	{
		shell = rgb(38, 74, 166),
		shade = rgb(30, 60, 146),
		pattern = rgb(96, 236, 255),
		deco = rgb(110, 250, 230),
		patternGlow = true,
		decoGlow = true,
	},
	{
		shell = rgb(176, 224, 250),
		shade = rgb(156, 208, 242),
		pattern = rgb(250, 253, 255),
		deco = rgb(120, 206, 255),
	},
	{
		shell = rgb(66, 52, 56),
		shade = rgb(54, 42, 46),
		pattern = rgb(255, 120, 26),
		deco = rgb(30, 26, 32),
		patternGlow = true,
	},
	{
		shell = rgb(104, 50, 150),
		shade = rgb(86, 38, 130),
		pattern = rgb(255, 104, 190),
		deco = rgb(255, 170, 60),
		shape = 4,
	},
}

local HEIGHT = 6
local SHARDS = 230 -- кубиков разлетается
local PLAIN, NEON = Enum.Material.SmoothPlastic, Enum.Material.Neon

type Piece = { part: BasePart, at: CFrame, size: Vector3 }

-- Модель ещё не загружена в проект: простое гладкое яйцо, чтобы сцена не сломалась.
local function source(): Instance?
	local models = ReplicatedStorage.Shared:FindFirstChild("Models")
	local folder = if models then models:FindFirstChild("egg") else nil
	return if folder then folder:FindFirstChild("egg") else nil
end

-- Точка на скорлупе: s — от низа (−1) до макушки (1), a — угол вокруг.
local function onShell(s: number, a: number): Vector3
	local r = HEIGHT * 0.385 * math.sqrt(math.max(0, 1 - s * s)) * (1 - 0.16 * s)
	return Vector3.new(math.cos(a) * r, s * HEIGHT / 2, math.sin(a) * r)
end

type Face = { pupil: { Piece }, rest: { CFrame }, lids: { BasePart }, suckers: { BasePart } }

-- Щупальца, присоски и глаз яйца Кракена — из тех же кубиков, что и скорлупа.
local function dress(folder: Folder, pieces: { Piece }): Face
	local face: Face = { pupil = {}, rest = {}, lids = {}, suckers = {} }
	local function cube(name: string, at: CFrame, size: Vector3, color: Color3): Piece
		local part = Ui.new("Part", { Name = name, Size = size, Color = color, Parent = folder })
		local piece: Piece = { part = part, at = at, size = size }
		table.insert(pieces, piece)
		return piece
	end
	local ARM, ARM_LIGHT, PINK = rgb(52, 24, 92), rgb(68, 32, 114), rgb(255, 150, 196)
	local JOINTS = 18
	for k = 0, 3 do
		local start = -math.pi / 2 + math.pi / 4 + k * math.pi / 2
		local lift = if k % 2 == 0 then 1.42 else 1.16 -- две руки выше, две ниже
		for i = 0, JOINTS + 4 do
			local u = i / JOINTS
			local s, a = -0.97 + lift * math.min(u, 1), start + 1.25 * u + 0.16 * math.sin(u * 8)
			local size = 0.98 - 0.6 * math.min(u, 1.1)
			local on = onShell(s, a)
			local out = on.Unit
			-- Кончик отлипает от скорлупы и закручивается наружу.
			local free = math.max(0, u - 1) * JOINTS / 4
			local at = on
				+ out * (size * 0.28 + 0.75 * math.sin(free * 2.2))
				+ Vector3.new(0, 0.7 * free * (1 - 0.6 * free), 0)
			local frame = CFrame.lookAt(at, at + out)
			cube("Arm", frame, Vector3.one * size, if i % 2 == 0 then ARM else ARM_LIGHT)
			if i % 2 == 1 and i < JOINTS then
				local wide = size * 0.46
				local side = if i % 4 == 1 then 0.24 else -0.24
				local sucker = cube(
					"Sucker",
					frame * CFrame.new(side * size, 0, -size * 0.5 - 0.03),
					Vector3.new(wide, wide, 0.14),
					PINK
				)
				table.insert(face.suckers, sucker.part)
			end
		end
	end
	-- Глаз: ряды кубиков складываются в круг. Зрачок — вертикальная щель, веки — такие же ряды.
	local on = onShell(0.2, -math.pi / 2)
	local socket = CFrame.lookAt(on, on + Vector3.new(0, 0.12, -1))
	for row, wide in { 0.95, 1.65, 1.95, 1.65, 0.95 } do
		local y = (3 - row) * 0.36
		local line = Vector3.new(wide, 0.37, 0.3)
		cube("Rim", socket * CFrame.new(0, y, -0.08), line + Vector3.new(0.42, 0.34, 0), ARM)
		cube("Iris", socket * CFrame.new(0, y, -0.2), line, rgb(255, 176, 44))
		local lid = cube(
			"Lid",
			socket * CFrame.new(0, y, -0.4),
			line + Vector3.new(0.06, 0.01, 0),
			if row % 2 == 0 then rgb(120, 62, 168) else rgb(104, 50, 150)
		)
		table.insert(face.lids, lid.part)
	end
	for _, one in
		{
			cube(
				"Pupil",
				socket * CFrame.new(0, 0, -0.34),
				Vector3.new(0.46, 1.36, 0.1),
				rgb(18, 8, 26)
			),
			cube(
				"Glint",
				socket * CFrame.new(-0.2, 0.36, -0.4),
				Vector3.new(0.24, 0.24, 0.06),
				WHITE
			),
		}
	do
		table.insert(face.pupil, one)
		table.insert(face.rest, one.at)
	end
	return face
end

function Egg.build(parent: Instance, zone: number): Egg
	local folder: Folder = Ui.new("Folder", { Name = "Egg", Parent = parent })
	local look = BIOMES[zone] or BIOMES[1]
	local pieces: { Piece } = {}
	local named: { [string]: BasePart } = {}
	local origin = source()
	if origin then
		local copy = origin:Clone()
		-- Импорт в Roblox сбивает масштаб и поворот: приводим к размеру и нулю из art/harbor/egg.py.
		local shellAt: BasePart? = copy:FindFirstChild("ShellA", true) :: BasePart?
		local yaw = copy:GetAttribute("Yaw")
		local turn = CFrame.Angles(0, math.rad(if typeof(yaw) == "number" then yaw else 0), 0)
		if shellAt then
			local k = ModelInfo.egg.size.Y / shellAt.Size.Y
			local zero = shellAt.CFrame
			for _, inst in copy:GetDescendants() do
				if not inst:IsA("BasePart") then
					continue
				end
				local suffix = string.match(inst.Name, "^%a+(%d)$")
				local theme = string.match(inst.Name, "^Pattern")
					or string.match(inst.Name, "^Deco")
				if theme and tonumber(suffix) ~= (look.shape or zone) then
					continue -- узоры чужих биомов
				end
				local offset = zero:ToObjectSpace(inst.CFrame)
				local at = turn * (CFrame.new(offset.Position * k) * offset.Rotation)
				table.insert(pieces, { part = inst, at = at, size = inst.Size * k })
				named[string.gsub(inst.Name, "%d$", "")] = inst
				if string.match(inst.Name, "^Crack") then
					named[inst.Name] = inst
				end
			end
		end
		for _, piece in pieces do
			piece.part.Parent = folder
		end
		copy:Destroy()
	end
	if #pieces == 0 then
		local ball =
			Ui.new("Part", { Shape = Enum.PartType.Ball, Name = "ShellA", Parent = folder })
		named.ShellA = ball
		pieces[1] = { part = ball, at = CFrame.new(), size = Vector3.new(4.7, HEIGHT, 4.7) }
	end
	local function paint(name: string, color: Color3, glow: boolean?)
		local part = named[name]
		if part then
			part.Color = color
			part.Material = if glow then NEON else PLAIN
		end
	end
	local face: Face = if zone == Egg.Kraken
		then dress(folder, pieces)
		else { pupil = {}, rest = {}, lids = {}, suckers = {} }
	local parts: { BasePart } = {}
	for _, piece in pieces do
		local part = piece.part
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = part.Name == "ShellA"
		part.Material = PLAIN
		table.insert(parts, part)
	end
	for _, lid in face.lids do
		lid.Transparency = 1
	end
	paint("ShellA", look.shell)
	paint("ShellB", look.shade)
	paint("Pattern", look.pattern, look.patternGlow)
	paint("Deco", look.deco, look.decoGlow)
	paint("Gems", rgb(226, 230, 236))
	for stage = 1, 3 do
		paint("Crack" .. stage, WHITE, true)
		if named["Crack" .. stage] then
			named["Crack" .. stage].Transparency = 1
		end
	end

	local pivot, scale, gone = CFrame.new(), 0, false
	local gemColor = WHITE
	local self: Egg
	self = {
		folder = folder,
		height = HEIGHT,
		place = function(at: CFrame, size: number)
			if gone then
				return
			end
			if math.abs(size - scale) > 0.001 then
				scale = size
				for _, piece in pieces do
					piece.part.Size = piece.size * size
				end
			end
			pivot = at
			local frames: { CFrame } = {}
			for i, piece in pieces do
				frames[i] = at * (CFrame.new(piece.at.Position * size) * piece.at.Rotation)
			end
			workspace:BulkMoveTo(parts, frames, Enum.BulkMoveMode.FireCFrameChanged)
		end,
		gems = function(color: Color3, glow: boolean)
			gemColor = color
			paint("Gems", color, glow)
			for _, sucker in face.suckers do
				sucker.Color = color:Lerp(WHITE, 0.2)
				sucker.Material = if glow then NEON else PLAIN
			end
		end,
		crack = function(stage: number)
			for i = 1, math.min(stage, 3) do
				local part = named["Crack" .. i]
				if part then
					part.Transparency = 0
					part.Color = gemColor:Lerp(WHITE, 0.7)
				end
			end
		end,
		eye = function(x: number, y: number, closed: boolean)
			if gone then
				return
			end
			for i, piece in face.pupil do
				piece.at = face.rest[i] * CFrame.new(-x * 0.5, y * 0.24, 0)
				piece.part.Transparency = if closed then 1 else 0
			end
			for _, lid in face.lids do
				lid.Transparency = if closed then 0 else 1
			end
		end,
		burst = function(power: number)
			if gone then
				return
			end
			gone = true
			for _, part in parts do
				part:Destroy()
			end
			-- Кубики скорлупы, узора и пятен: разложены по поверхности яйца.
			local tints = { look.shell, look.shell, look.shade, look.pattern, look.deco, gemColor }
			local shards: { BasePart } = {}
			local places: { Vector3 }, speeds: { Vector3 } = {}, {}
			local spins: { Vector3 }, sizes: { number } = {}, {}
			for i = 1, SHARDS do
				local s = 1 - 2 * (i - 0.5) / SHARDS
				local a = i * 2.39996
				local r = HEIGHT * 0.385 * math.sqrt(1 - s * s) * (1 - 0.16 * s)
				local out = Vector3.new(math.cos(a) * r, s * HEIGHT / 2, math.sin(a) * r)
				local which = (i * 7) % #tints + 1
				sizes[i] = (0.16 + math.random() * 0.2) * scale
				local shard: BasePart = Ui.new("Part", {
					Name = "Shard",
					Size = Vector3.one * sizes[i],
					Color = tints[which],
					Material = if which == 6 then NEON else PLAIN,
					Anchored = true,
					CanCollide = false,
					CanQuery = false,
					CanTouch = false,
					CastShadow = false,
					Parent = folder,
				})
				shards[i] = shard
				places[i] = pivot * (out * scale)
				speeds[i] = (pivot.Rotation * out.Unit)
						* (9 + math.random() * 13)
						* power
						* scale ^ 0.5
					+ Vector3.new(0, 4 + math.random() * 9, 0)
				spins[i] = Vector3.new(
					math.random() * 18 - 9,
					math.random() * 18 - 9,
					math.random() * 18 - 9
				)
			end
			task.spawn(function()
				local t = 0
				while t < 1.4 and folder.Parent do
					local dt = math.min(task.wait(), 0.05)
					t += dt
					local frames: { CFrame } = {}
					for i, shard in shards do
						speeds[i] -= Vector3.new(0, 40 * dt, 0)
						places[i] += speeds[i] * dt
						local turn = spins[i] * t
						frames[i] = CFrame.new(places[i]) * CFrame.Angles(turn.X, turn.Y, turn.Z)
						if t > 0.8 then
							shard.Size = Vector3.one * sizes[i] * math.max(0.03, (1.4 - t) / 0.6)
						end
					end
					workspace:BulkMoveTo(shards, frames, Enum.BulkMoveMode.FireCFrameChanged)
				end
				folder:Destroy()
			end)
		end,
	}
	return self
end

return Egg
