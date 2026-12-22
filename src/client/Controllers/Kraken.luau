--!strict
-- Кракен под стеклом (прототип). Сервер даёт только время прорыва (Systems/Kraken), здесь:
--   спокойно — тени щупалец плавают в глубине, редкий удар снизу по стеклу;
--   последняя минута — удары чаще, загораются глаза, таймер краснеет;
--   последние 10 секунд — трещины; ноль — щупальца прорываются наружу и машут.
-- Удары считаются от времени сервера, поэтому у всех игроков они одновременно.
-- Всё рисуется, только когда камера рядом: на телефоне это бесплатно с другого конца пляжа.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Ui = require(script.Parent.Parent.Ui)

local Kraken = {}

local K = Config.Harbor.Kraken
local TOP = Config.Harbor.LandHeight + 0.35
local CENTER = Vector3.new(K.X, TOP, K.Z)
local RANGE = 170
local ARMS, LINKS = 6, 11
local SKIN, BELLY = Color3.fromRGB(96, 40, 92), Color3.fromRGB(214, 120, 150)

local function count(seconds: number): string
	local s = math.max(0, math.ceil(seconds))
	return string.format("%d:%02d", s // 60, s % 60)
end

function Kraken.start()
	local gate = workspace:WaitForChild("Harbor"):WaitForChild("KrakenGate") :: Model
	local glass = gate:WaitForChild("Glass") :: BasePart
	local glow = gate:WaitForChild("DeepGlow") :: BasePart
	local clock =
		gate:WaitForChild("Clock"):WaitForChild("ClockGui"):WaitForChild("Time") :: TextLabel

	local folder = Instance.new("Folder")
	folder.Name = "KrakenView"
	local function piece(props: { [string]: any }): BasePart
		props.Anchored = true
		props.CanCollide = false
		props.CanQuery = false
		props.CanTouch = false
		props.CastShadow = false
		props.Parent = folder
		return Ui.new("Part", props)
	end

	-- Щупальце — цепочка шаров, которые к концу тоньше; снизу светлые присоски.
	local parts: { BasePart } = {}
	local arms: { { BasePart } } = {}
	for arm = 1, ARMS do
		arms[arm] = {}
		for link = 1, LINKS do
			local fat = 3.4 * (1 - (link - 1) / LINKS) ^ 0.8 + 0.5
			local p = piece({
				Name = "Tentacle",
				Size = Vector3.new(fat, fat, fat * 1.5),
				Color = SKIN:Lerp(BELLY, if link % 2 == 0 then 0.18 else 0),
				Material = Enum.Material.SmoothPlastic,
				Reflectance = 0.04,
			})
			Ui.new("SpecialMesh", { MeshType = Enum.MeshType.Sphere, Parent = p })
			arms[arm][link] = p
			table.insert(parts, p)
		end
	end
	local eyes: { BasePart } = {}
	for _, side in { -1, 1 } do
		table.insert(
			eyes,
			piece({
				Name = "Eye",
				Shape = Enum.PartType.Ball,
				Size = Vector3.one * 3.6,
				Position = CENTER + Vector3.new(side * 5, -21, 2),
				Color = Color3.fromRGB(255, 196, 40),
				Material = Enum.Material.Neon,
			})
		)
	end
	-- Трещины: тонкие белые лучи из точки удара.
	local cracks: { BasePart } = {}
	local rng = Random.new(8)
	for i = 1, 16 do
		cracks[i] = piece({
			Name = "Crack",
			Size = Vector3.new(0.14, 0.06, rng:NextNumber(3, 9)),
			Color = Color3.fromRGB(240, 252, 255),
			Material = Enum.Material.Neon,
			Transparency = 1,
		})
	end
	local thud = Ui.new("Sound", {
		SoundId = "rbxasset://sounds/collide.wav",
		Volume = 0.9,
		PlaybackSpeed = 0.38,
		RollOffMaxDistance = 150,
		Parent = glass,
	})
	local roar = Ui.new("Sound", {
		SoundId = "rbxasset://sounds/bass.wav",
		Volume = 1.4,
		PlaybackSpeed = 0.42,
		RollOffMaxDistance = 260,
		Parent = glass,
	})

	local shownText = ""
	local lastHit = -1
	local wasOpen = false
	local wasOut = false
	local cframes: { CFrame } = table.create(#parts, CFrame.identity)

	RunService.RenderStepped:Connect(function()
		local openAt, closeAt = gate:GetAttribute("OpenAt"), gate:GetAttribute("CloseAt")
		local camera = workspace.CurrentCamera
		if typeof(openAt) ~= "number" or typeof(closeAt) ~= "number" or not camera then
			return
		end
		local now = workspace:GetServerTimeNow()
		local left = openAt - now
		local open = left <= 0 and now < closeAt
		local text = if open then "🐙 KRAKEN!!!" else "🐙 KRAKEN\n" .. count(left)
		if text ~= shownText then
			shownText = text
			clock.Text = text
			clock.TextColor3 = if left < 60
				then Color3.fromRGB(255, 80, 70)
				else Color3.fromRGB(150, 240, 255)
		end

		local near = (camera.CFrame.Position - CENTER).Magnitude < RANGE
		folder.Parent = if near then workspace else nil
		if not near then
			return
		end

		-- Удары: интервал зависит от времени до прорыва, момент у всех один.
		local every = if left < 10 then 1.4 elseif left < 60 then 4 else 17
		local beat = now / every
		local hitIndex = math.floor(beat)
		local since = (beat - hitIndex) * every
		local hitArm = hitIndex % ARMS + 1
		local seed = Random.new(hitIndex)
		local hitAt = Vector3.new(seed:NextNumber(-10, 10), 0, seed:NextNumber(-10, 10))
		-- 0..1: щупальце поднялось к стеклу и ударило на 0,5 с.
		local lunge = math.clamp(since / 0.5, 0, 1) ^ 3 * (1 - math.clamp((since - 0.7) / 1, 0, 1))
		if hitIndex ~= lastHit and since >= 0.5 and not open then
			lastHit = hitIndex
			thud.PlaybackSpeed = seed:NextNumber(0.32, 0.44)
			thud:Play()
			for _, crack in cracks do
				local a = rng:NextNumber(0, math.pi * 2)
				crack.CFrame = CFrame.new(CENTER + hitAt + Vector3.new(0, 0.05, 0))
					* CFrame.Angles(0, a, 0)
					* CFrame.new(0, 0, -crack.Size.Z / 2)
			end
		end
		local fresh = if left < 10 then 0 else math.clamp((since - 0.5) / 2.4, 0, 1)
		for i, crack in cracks do
			-- В последние секунды трещин больше и они не гаснут.
			local shown = open or (since >= 0.5 and (left < 60 or i <= 7))
			crack.Transparency = if shown then fresh else 1
		end
		if open ~= wasOpen then
			wasOpen = open
			if open then
				roar:Play()
			end
		end

		-- Глаза: в спокойные минуты едва видны, перед прорывом горят и моргают.
		local anger = math.clamp((60 - left) / 60, 0, 1)
		local blink = if math.sin(now * 0.9) > 0.97 then 0.1 else 1
		for i, eye in eyes do
			eye.Color = Color3.fromRGB(70, 54, 20):Lerp(Color3.fromRGB(255, 170, 30), anger)
			eye.Size = Vector3.new(3.6, 3.6 * blink, 3.6)
			eye.Position = CENTER
				+ Vector3.new(
					(if i == 1 then -5 else 5) + math.sin(now * 0.4) * 2,
					-21 + anger * 7,
					2
				)
		end
		glow.Color = Color3.fromRGB(14, 74, 92):Lerp(Color3.fromRGB(120, 26, 30), anger)
		glass.Transparency = if open then 0.92 else 0.55

		-- Прорыв: щупальца растут из люка за секунду и так же прячутся.
		local out = if open
			then math.min(math.clamp(now - openAt, 0, 1), math.clamp(closeAt - now, 0, 1))
			else 0
		local n = 0
		for arm = 1, ARMS do
			local a = arm / ARMS * math.pi * 2 + math.sin(now * 0.13 + arm) * 0.35
			local radial = Vector3.new(math.cos(a), 0, math.sin(a))
			local side = Vector3.new(-radial.Z, 0, radial.X)
			local root = CENTER + radial * 7 + Vector3.new(0, -25, 0)
			local reach = 2.3 + 2 * out
			local prev = root
			for link = 1, LINKS do
				local u = link / LINKS
				local wave = math.sin(now * 1.1 + arm * 1.7 - link * 0.55)
				local pos = root
					+ Vector3.new(0, link * reach * (0.62 + 0.38 * out), 0)
					+ radial * (math.sin(u * 2.6) * 6 + out * u * u * 9)
					+ side * wave * u * (3.4 + out * 3)
				if out == 0 then
					-- Под стеклом конец щупальца не должен вылезать наружу.
					pos = Vector3.new(pos.X, math.min(pos.Y, TOP - 3.4), pos.Z)
					if arm == hitArm then
						local target = CENTER + hitAt - Vector3.new(0, 1.7 + (1 - u) * 14, 0)
						pos = pos:Lerp(target, lunge * u)
					end
				end
				n += 1
				if out > 0 or wasOut then
					-- Растянутое щупальце не должно распадаться на бусины: звенья тянутся за ним.
					local fat = parts[n].Size.X
					local long = if out > 0
						then math.max(fat * 1.5, (pos - prev).Magnitude * 2.1)
						else fat * 1.5
					parts[n].Size = Vector3.new(fat, fat, long)
				end
				cframes[n] = if (pos - prev).Magnitude > 0.05
					then CFrame.lookAt(pos, prev)
					else CFrame.new(pos)
				prev = pos
			end
		end
		wasOut = out > 0
		workspace:BulkMoveTo(parts, cframes, Enum.BulkMoveMode.FireCFrameChanged)

		-- Тряска: рядом с люком каждый удар чувствуется.
		local distance = (camera.CFrame.Position - CENTER).Magnitude
		local kick = if open then 0.12 else 0.35 * math.exp(-math.max(0, since - 0.5) * 7)
		if
			(open or since >= 0.5)
			and distance < 60
			and camera.CameraType == Enum.CameraType.Custom
		then
			local power = kick * (1 - distance / 60)
			camera.CFrame *= CFrame.new(
				math.noise(now * 21, 1) * power,
				math.noise(now * 23, 7) * power,
				0
			)
		end
	end)
end

return Kraken
