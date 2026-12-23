--!strict
-- Лайки аквариумам: на стойке у входа фото хозяина и число лайков, сердце бьётся, а после лайка из
-- него летят сердечки. Над аквариумом с самым большим числом лайков крутится корона.
-- Считает сервер (Systems/Likes): атрибуты Owner, Likes, Crown на модели аквариума.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Skins = require(ReplicatedStorage.Shared.Skins)
local Ui = require(script.Parent.Parent.Ui)

local LikesFx = {}

local S = Config.Harbor.Aquarium.Size
local HEART = "rbxassetid://123551223225225" -- тот же значок, что Ui.icon("heart")
local RED, EMPTY = Color3.fromRGB(255, 52, 92), Color3.fromRGB(150, 156, 168)
local RANGE = 170 -- дальше этого стойку не оживляем
local CROWN = 1.7

type Stand = {
	index: number,
	model: Model,
	heart: BasePart?,
	size: Vector3, -- сердце в покое
	at: CFrame,
	face: ImageLabel?,
	count: TextLabel?,
	burst: ParticleEmitter?,
	prompt: ProximityPrompt?,
	likedAt: number,
	crown: Model?,
	crownAt: CFrame,
}

local function owner(stand: Stand): number
	local value = stand.model:GetAttribute("Owner")
	return if typeof(value) == "number" then value else 0
end

local function build(model: Model, index: number): Stand
	local base = model:WaitForChild("Base") :: BasePart
	local stand: Stand = {
		index = index,
		model = model,
		heart = nil,
		size = Vector3.one,
		at = CFrame.identity,
		face = nil,
		count = nil,
		burst = nil,
		prompt = nil,
		likedAt = -10,
		crown = nil,
		-- Над входом, выше обода. Base стоит на 0,75 выше земли.
		crownAt = base.CFrame * CFrame.new(0, 0.75 + S.Y + 2.4, -S.Z / 2),
	}
	local spot = model:WaitForChild("LikeSpot", 10)
	local skin = model:FindFirstChild("Skin_like_stand")
	if spot then
		stand.prompt = spot:WaitForChild("LikePrompt", 10) :: ProximityPrompt?
	end
	if not skin then
		return stand
	end
	local heart = skin:FindFirstChild("Heart", true)
	if heart and heart:IsA("BasePart") then
		stand.heart, stand.size, stand.at = heart, heart.Size, heart.CFrame
		stand.burst = Ui.new("ParticleEmitter", {
			Texture = HEART,
			Enabled = false,
			LightEmission = 0.2,
			LightInfluence = 0,
			Lifetime = NumberRange.new(0.9, 1.7),
			Speed = NumberRange.new(7, 14),
			SpreadAngle = Vector2.new(40, 40),
			EmissionDirection = Enum.NormalId.Top,
			Acceleration = Vector3.new(0, -5, 0),
			Drag = 1.6,
			Rotation = NumberRange.new(-25, 25),
			RotSpeed = NumberRange.new(-60, 60),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.3),
				NumberSequenceKeypoint.new(0.2, 1.1),
				NumberSequenceKeypoint.new(1, 0.7),
			}),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.7, 0),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Parent = heart,
		})
	end
	local plate = skin:FindFirstChild("Plate", true)
	if plate and plate:IsA("BasePart") then
		local gui = Ui.new("SurfaceGui", {
			Name = "LikePlate",
			Adornee = plate,
			Face = Enum.NormalId.Back, -- модель повёрнута при импорте на пол-оборота
			SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
			PixelsPerStud = 80,
			LightInfluence = 0.5,
			MaxDistance = 130,
			ResetOnSpawn = false,
			Parent = Players.LocalPlayer:WaitForChild("PlayerGui"),
		})
		-- 216 × 112 точек: слева хозяин, справа сердце и сколько их.
		stand.face = Ui.new("ImageLabel", {
			AnchorPoint = Vector2.new(0, 0.5),
			Position = UDim2.new(0, 8, 0.5, 0),
			Size = UDim2.fromOffset(94, 94),
			BackgroundColor3 = Color3.fromRGB(120, 206, 255),
			Parent = gui,
		})
		Ui.corner(stand.face :: any, 14)
		Ui.border(stand.face :: any, Color3.fromRGB(74, 44, 24), 4)
		Ui.icon("heart", {
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(158, 34),
			Size = UDim2.fromOffset(56, 56),
			Parent = gui,
		})
		stand.count = Ui.label({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromOffset(158, 82),
			Size = UDim2.fromOffset(100, 46),
			TextColor3 = Color3.fromRGB(74, 44, 24),
			Outline = 0,
			Parent = gui,
		})
	end
	return stand
end

function LikesFx.start()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local LikeFx = remotes:WaitForChild("LikeFx") :: RemoteEvent
	local tanks = workspace:WaitForChild("Harbor"):WaitForChild("Aquariums")
	local stands: { Stand } = {}

	local function liked(): { [string]: number }
		local raw = player:GetAttribute("Liked")
		local ok, value = pcall(function()
			return HttpService:JSONDecode(if typeof(raw) == "string" then raw else "{}")
		end)
		return if ok and typeof(value) == "table" then value :: any else {}
	end

	-- Номер дня тот же, что у сервера (PlayerData.today): вчерашний лайк уже не считается.
	local function today(): number
		return math.floor(workspace:GetServerTimeNow() / 86400)
	end

	local function refresh(stand: Stand)
		local id = owner(stand)
		local likes = stand.model:GetAttribute("Likes")
		if stand.face then
			stand.face.Image = if id > 0
				then "rbxthumb://type=AvatarHeadShot&id=" .. id .. "&w=150&h=150"
				else ""
		end
		if stand.count then
			stand.count.Text = if id == 0
				then "FREE"
				else Format.big(if typeof(likes) == "number" then likes else 0)
		end
		if stand.heart then
			stand.heart.Color = if id == 0 then EMPTY else RED
		end
		-- Кнопка видна только там, где лайк ещё можно поставить.
		if stand.prompt then
			stand.prompt.Enabled = id ~= 0
				and id ~= player.UserId
				and liked()[tostring(id)] ~= today()
		end
		local crowned = stand.model:GetAttribute("Crown") == true
		if crowned and not stand.crown then
			local crown = Skins.place("crown", stand.crownAt, stand.model, CROWN)
			if crown then
				crown.Name = "Crown"
				LikesFx.paintCrown(crown)
				stand.crown = crown
			end
		elseif not crowned and stand.crown then
			stand.crown:Destroy()
			stand.crown = nil
		end
	end

	for i = 1, Config.Harbor.Aquarium.Count do
		task.spawn(function()
			local model = tanks:WaitForChild("Aquarium" .. i) :: Model
			local stand = build(model, i)
			stands[i] = stand
			for _, key in { "Owner", "Likes", "Crown" } do
				model:GetAttributeChangedSignal(key):Connect(function()
					refresh(stand)
				end)
			end
			refresh(stand)
		end)
	end
	player:GetAttributeChangedSignal("Liked"):Connect(function()
		for _, stand in stands do
			refresh(stand)
		end
	end)
	-- В полночь по UTC лайки можно ставить заново.
	task.spawn(function()
		local day = today()
		while true do
			task.wait(20)
			if today() ~= day then
				day = today()
				for _, stand in stands do
					refresh(stand)
				end
			end
		end
	end)
	LikeFx.OnClientEvent:Connect(function(index: any)
		local stand = stands[index]
		if stand then
			stand.likedAt = os.clock()
			if stand.burst then
				stand.burst:Emit(26)
			end
		end
	end)

	RunService.RenderStepped:Connect(function()
		local t = os.clock()
		local eye = workspace.CurrentCamera.CFrame.Position
		for _, stand in stands do
			local heart = stand.heart
			if heart and owner(stand) ~= 0 and (stand.at.Position - eye).Magnitude < RANGE then
				-- Два коротких удара и пауза, как у настоящего; сразу после лайка — прыжок.
				local beat = math.max(0, math.sin(t * 7)) ^ 6 * (if t % 1.8 < 0.95 then 1 else 0)
				local since = t - stand.likedAt
				local leap = if since < 1.4 then math.exp(-3 * since) * math.cos(since * 14) else 0
				heart.Size = stand.size * (1 + 0.09 * beat + 0.4 * leap)
				heart.CFrame = stand.at
					* CFrame.new(0, 0.12 * math.sin(t * 1.6) + 0.5 * math.abs(leap), 0)
					* CFrame.Angles(0, math.sin(t * 0.9) * 0.35 + 6 * math.max(0, leap), 0)
			end
			if stand.crown then
				stand.crown:PivotTo(
					stand.crownAt
						* CFrame.new(0, 0.5 + math.sin(t * 1.5) * 0.35, 0)
						* CFrame.Angles(0.12 * math.sin(t * 0.8), t * 0.8, 0)
				)
			end
		end
	end)
end

function LikesFx.paintCrown(crown: Model)
	local LOOK = {
		Gold = { Color3.fromRGB(255, 190, 24), 0.12 },
		Ruby = { Color3.fromRGB(255, 30, 76), 0.2 },
		Sapphire = { Color3.fromRGB(40, 140, 255), 0.2 },
		Velvet = { Color3.fromRGB(176, 22, 62), 0 },
	}
	for _, part in crown:GetDescendants() do
		if part:IsA("BasePart") then
			local look = LOOK[part.Name]
			if look then
				part.Color, part.Reflectance = look[1], look[2]
				part.Material = if part.Name == "Velvet"
					then Enum.Material.Fabric
					else Enum.Material.SmoothPlastic
			end
			if part.Name == "Gold" then
				crown.PrimaryPart = part
				Ui.new("ParticleEmitter", {
					Texture = "rbxasset://textures/particles/sparkles_main.dds",
					Color = ColorSequence.new(Color3.fromRGB(255, 232, 140)),
					LightEmission = 0.8,
					LightInfluence = 0,
					Rate = 9,
					Lifetime = NumberRange.new(0.6, 1.2),
					Speed = NumberRange.new(0.5, 2),
					SpreadAngle = Vector2.new(180, 180),
					Size = NumberSequence.new(0.9, 0),
					Parent = part,
				})
			end
		end
	end
end

return LikesFx
