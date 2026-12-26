--!strict
-- Щупальце Кракена бьёт по земле (Controllers/KrakenFight): плиты грунта встают дыбом вдоль удара,
-- от конца расходятся трещины, летят камни и пыль. След держится несколько секунд и уходит в землю.
-- Только вид и только у клиента: сквозь плиты можно ходить.

local Players = game:GetService("Players")
local TweenService = game:GetService("TweenService")

local KrakenStrike = require(script.Parent.KrakenStrike)

local Rubble = {}

local STAYS, SINKS = 7, 0.8 -- сколько след лежит и за сколько уходит
local MOST = 5 -- следов сразу: старые убираем раньше срока
local GROOVE = { from = -9, to = 3.5 } -- борозда: от точки удара к люку и за неё
local EARTH = Color3.fromRGB(74, 56, 44)
local DARK = Color3.fromRGB(34, 27, 24)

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
function Rubble.slam(at: Vector3, from: Vector3)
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
		local along = GROOVE.from + (GROOVE.to - GROOVE.from) * (i - 0.5) / pairsCount
		for _, hand in { -1, 1 } do
			local spot = at
				+ way * (along + rng:NextNumber(-0.6, 0.6))
				+ side * hand * rng:NextNumber(1.7, 2.5)
			local soil = Rubble.ground(spot)
			if soil and math.abs(soil.at.Y - middle.at.Y) < 2.5 then
				local size = Vector3.new(
					rng:NextNumber(1.3, 2.2),
					rng:NextNumber(0.7, 1.1),
					rng:NextNumber(1.6, 2.6)
				)
				local face = CFrame.fromMatrix(soil.at, side * hand, Vector3.yAxis)
					* CFrame.Angles(0, rng:NextNumber(-0.35, 0.35), 0)
					* CFrame.Angles(rng:NextNumber(-0.2, 0.2), 0, rng:NextNumber(0.45, 0.85))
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

function Rubble.clear()
	for _, scar in table.clone(scars) do
		sink(scar)
	end
end

return Rubble
