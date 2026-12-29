--!strict
-- Щупальце Кракена бьёт по земле (Controllers/KrakenFight): плиты грунта встают дыбом вдоль удара,
-- от конца расходятся трещины, летят камни и пыль. След держится несколько секунд и уходит в землю.
-- Щупальца ползут под землёй (client/KrakenSnare): остаются валы со щелями и воронки. Они лежат весь бой,
-- а после него минуту оседают, и пляж снова ровный.
-- Только вид и только у клиента: сквозь плиты и валы можно ходить.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local Skins = require(game:GetService("ReplicatedStorage").Shared.Skins)
local KrakenStrike = require(script.Parent.KrakenStrike)

local Rubble = {}

local STAYS, SINKS = 7, 0.8 -- сколько след лежит и за сколько уходит
local MOST = 5 -- следов сразу: старые убираем раньше срока
local GROOVE = { from = -9, to = 3.5 } -- борозда: от точки удара к люку и за неё
local EARTH = Color3.fromRGB(74, 56, 44)
local DARK = Color3.fromRGB(34, 27, 24)

-- Валы и воронки: как быстро встают, за сколько оседают после боя, сколько их сразу.
local GROW, MEND, PIECES = 0.22, 60, 84
local TALL = 1 -- на столько опускаем, чтобы скрылось целиком
local SAND = Color3.fromRGB(226, 200, 154) -- цвет песка, по которому нарисованы их картинки

local scars: { Folder } = {}

export type Ground = { at: Vector3, color: Color3, material: Enum.Material }

-- Что под ногами в точке: высота, цвет и материал. near — откуда искать, по высоте.
function Rubble.ground(near: Vector3): Ground?
	local params = RaycastParams.new()
	local skipped: { Instance } = {}
	for _, player in Players:GetPlayers() do
		if player.Character then
			table.insert(skipped, player.Character)
		end
	end
	for _, scar in scars do
		table.insert(skipped, scar)
	end
	params.FilterDescendantsInstances = skipped
	params.RespectCanCollide = true
	params.IgnoreWater = true
	local hit = workspace:Raycast(near + Vector3.new(0, 4, 0), Vector3.new(0, -16, 0), params)
	if not hit then
		return nil
	end
	local color = if hit.Instance:IsA("Terrain") and hit.Material ~= Enum.Material.Water
		then workspace.Terrain:GetMaterialColor(hit.Material)
		else (hit.Instance :: BasePart).Color
	return { at = hit.Position, color = color, material = hit.Material }
end

local function sink(folder: Folder)
	if folder:GetAttribute("Sinking") then
		return
	end
	folder:SetAttribute("Sinking", true)
	local info = TweenInfo.new(SINKS, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
	for _, part in folder:GetChildren() do
		if part:IsA("BasePart") then
			TweenService:Create(
				part,
				info,
				{ CFrame = part.CFrame + Vector3.new(0, -1.6, 0), Transparency = 1 }
			):Play()
		end
	end
	task.delay(SINKS, function()
		local place = table.find(scars, folder)
		if place then
			table.remove(scars, place)
		end
		folder:Destroy()
	end)
end

-- at — точка удара, from — откуда тянется щупальце (середина люка).
-- round — плиты встают кольцом вокруг точки, а не вдоль борозды.
function Rubble.slam(at: Vector3, from: Vector3, round: boolean?)
	local middle = Rubble.ground(at)
	if not middle then
		return
	end
	local way = (at - from) * Vector3.new(1, 0, 1)
	way = if way.Magnitude > 0.1 then way.Unit else Vector3.zAxis
	local side = way:Cross(Vector3.yAxis)
	local folder = Instance.new("Folder")
	folder.Name = "KrakenScar"
	table.insert(scars, folder)
	if #scars > MOST then
		sink(scars[1])
	end
	local rng = Random.new()
	local pop = TweenInfo.new(0.2, Enum.EasingStyle.Back, Enum.EasingDirection.Out)

	-- Плиты по обе стороны борозды: ребром вверх, наклонены наружу.
	local pairsCount = 6
	for i = 1, pairsCount do
		local a = (i + rng:NextNumber(-0.15, 0.15)) / pairsCount * math.pi
		local along = GROOVE.from + (GROOVE.to - GROOVE.from) * (i - 0.5) / pairsCount
		for _, hand in { -1, 1 } do
			local out = side * hand
			local spot = at
				+ way * (along + rng:NextNumber(-0.6, 0.6))
				+ out * rng:NextNumber(1.7, 2.5)
			if round then
				out = (way * math.cos(a) + side * math.sin(a)) * hand
				spot = at + out * rng:NextNumber(3.6, 4.3)
			end
			local soil = Rubble.ground(spot)
			if soil and math.abs(soil.at.Y - middle.at.Y) < 2.5 then
				local size = Vector3.new(
					rng:NextNumber(1.3, 2.2),
					rng:NextNumber(0.7, 1.1) * (if round then 0.55 else 1),
					rng:NextNumber(1.6, 2.6)
				)
				local face = CFrame.fromMatrix(soil.at, out, Vector3.yAxis)
					* CFrame.Angles(0, rng:NextNumber(-0.35, 0.35), 0)
					* CFrame.Angles(
						rng:NextNumber(-0.2, 0.2),
						0,
						rng:NextNumber(0.45, 0.85) * (if round then 0.55 else 1)
					)
				local shade = soil.color:Lerp(EARTH, rng:NextNumber(0, 0.22))
				local slab = KrakenStrike.ghost({
					Name = "Slab",
					Size = size,
					CFrame = face - Vector3.new(0, 1.4, 0),
					Color = shade,
					Material = soil.material,
					Parent = folder,
				})
				slab.CastShadow = true
				local risen = face + Vector3.new(0, size.Y * 0.12, 0)
				TweenService:Create(slab, pop, { CFrame = risen }):Play()
				-- Свежий излом под плитой.
				local raw = KrakenStrike.ghost({
					Name = "Soil",
					Size = size * Vector3.new(0.92, 0.7, 0.94),
					CFrame = face - Vector3.new(0, 1.9, 0),
					Color = EARTH,
					Material = Enum.Material.Ground,
					Parent = folder,
				})
				TweenService
					:Create(raw, pop, { CFrame = risen * CFrame.new(0.1, -size.Y * 0.6, 0) })
					:Play()
			end
		end
	end

	-- Трещины: ломаные лучи от конца щупальца.
	for i = 1, 7 do
		local a = (i / 7 + rng:NextNumber(-0.05, 0.05)) * math.pi * 2
		local spot = middle.at + Vector3.new(0, 0.05, 0)
		for piece = 1, 2 do
			local out = Vector3.new(math.cos(a), 0, math.sin(a))
			local long = rng:NextNumber(1.6, 2.8)
			local next = spot + out * long
			local soil = Rubble.ground(next)
			if not soil or math.abs(soil.at.Y - spot.Y) > 1.2 then
				break
			end
			next = soil.at + Vector3.new(0, 0.05, 0)
			local wide = 0.55 - 0.2 * piece
			KrakenStrike.ghost({
				Name = "Crack",
				Size = Vector3.new(wide, 0.06, (next - spot).Magnitude + 0.2),
				CFrame = CFrame.lookAt((spot + next) / 2, next),
				Color = DARK,
				Material = Enum.Material.SmoothPlastic,
				Parent = folder,
			})
			spot = next
			a += rng:NextNumber(-0.6, 0.6)
		end
	end
	folder.Parent = workspace

	KrakenStrike.dust(middle.at, 2)
	KrakenStrike.chunks(
		middle.at + Vector3.new(0, 0.6, 0),
		Vector3.new(0, 0.7, 0),
		10,
		middle.color:Lerp(EARTH, 0.3),
		true
	)
	task.delay(STAYS, sink, folder)
end

-- Валы и воронки -----------------------------------------------------------------------------------

type Mound = { part: BasePart, rest: CFrame, tall: number, mending: boolean }
local mounds: { Mound } = {}
local yard: Folder? = nil

local function flatten(mound: Mound, seconds: number)
	if mound.mending then
		return
	end
	mound.mending = true
	-- Каждый кусок оседает в своём темпе: земля затягивается не вся разом.
	local long = seconds * (0.82 + 0.18 * math.random())
	TweenService:Create(
		mound.part,
		TweenInfo.new(long, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut),
		{ CFrame = mound.rest - Vector3.new(0, mound.tall, 0) }
	):Play()
	task.delay(long, function()
		local place = table.find(mounds, mound)
		if place then
			table.remove(mounds, place)
		end
		mound.part:Destroy()
	end)
end

-- Ставит кусок: name — burrow_ridge или burrow_hole, way — вдоль чего лежит, size — во сколько раз.
function Rubble.raise(name: string, at: Vector3, way: Vector3, size: number)
	local soil = Rubble.ground(at)
	if not soil then
		return
	end
	local folder: Folder = yard or Instance.new("Folder")
	if not yard then
		folder.Name = "KrakenMounds"
		folder.Parent = workspace
		yard = folder
	end
	local flat = way * Vector3.new(1, 0, 1)
	flat = if flat.Magnitude > 0.05 then flat.Unit else Vector3.zAxis
	-- Высоту берём у земли: at бывает и под ней, и чуть выше.
	local sunk = math.min(0, at.Y - soil.at.Y)
	local spot = Vector3.new(at.X, soil.at.Y + (if name == "burrow_ridge" then sunk else 0), at.Z)
	local model = Skins.place(name, CFrame.lookAlong(spot, flat), folder, size)
	local part = if model then model:FindFirstChildWhichIsA("BasePart", true) else nil
	if not part then
		return
	end
	part.CastShadow = false
	local skin = part:FindFirstChildOfClass("SurfaceAppearance")
	if
		skin
		and soil.material ~= Enum.Material.Slate
		and soil.material ~= Enum.Material.WoodPlanks
	then
		-- Красит картинку под здешний грунт.
		local c = soil.color
		skin.Color = Color3.new(
			math.min(1, c.R / SAND.R),
			math.min(1, c.G / SAND.G),
			math.min(1, c.B / SAND.B)
		)
	end
	local mound = { part = part, rest = part.CFrame, tall = TALL * size, mending = false }
	table.insert(mounds, mound)
	if #mounds > PIECES then
		for _, old in mounds do
			if not old.mending then
				flatten(old, 3)
				break
			end
		end
	end
	part.CFrame = mound.rest - Vector3.new(0, mound.tall, 0)
	TweenService:Create(
		part,
		TweenInfo.new(GROW, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ CFrame = mound.rest }
	):Play()
end

-- Бой кончился: земля минуту затягивается.
function Rubble.mend()
	for _, mound in table.clone(mounds) do
		flatten(mound, MEND)
	end
end

-- Боец приземлился на кулак: земля вокруг просела и встала плитами по кругу.
function Rubble.crater(at: Vector3)
	Rubble.slam(at, at - Vector3.xAxis, true)
end

function Rubble.clear()
	for _, scar in table.clone(scars) do
		sink(scar)
	end
end

return Rubble
