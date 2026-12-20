--!strict
-- Клип-момент победы: кадр для записи в TikTok. После победы в дуэли и у «Короля позы»
-- камера на 2 секунды плавно наезжает на своего персонажа спереди: рамка, конфетти и
-- крупное «ПОБЕДА!». Потом камера возвращается к обычной.
-- Только видимость на этом клиенте: управление персонажем не блокируется, итоги дуэли
-- и турнира по-прежнему решает сервер (здесь мы лишь слушаем его события).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local Workspace = game:GetService("Workspace")

local MOMENT_SECONDS = 2
local MOVE_SECONDS = 0.45 -- наезд и возврат камеры
local CAMERA_DISTANCE = 7.5 -- спереди от персонажа
local CAMERA_HEIGHT = 1.6
local CONFETTI = 70
local CONFETTI_COLORS = {
	Color3.fromRGB(255, 220, 60),
	Color3.fromRGB(255, 90, 140),
	Color3.fromRGB(90, 200, 255),
	Color3.fromRGB(130, 255, 150),
	Color3.fromRGB(200, 150, 255),
}
-- Встроенная текстура Roblox: загружать ничего не нужно.
local CONFETTI_TEXTURE = "rbxasset://textures/particles/sparkles_main.dds"

local ClipMoment = {}

local player = Players.LocalPlayer
local playing = false

local function makeOverlay(): (ScreenGui, UIScale)
	local gui = Instance.new("ScreenGui")
	gui.Name = "ClipMoment"
	gui.ResetOnSpawn = false
	gui.IgnoreGuiInset = true
	gui.DisplayOrder = 20

	-- Рамка по краю экрана: кадр выглядит как готовый клип.
	local frame = Instance.new("Frame")
	frame.Size = UDim2.fromScale(1, 1)
	frame.BackgroundTransparency = 1
	frame.Parent = gui
	local stroke = Instance.new("UIStroke")
	stroke.Thickness = 10
	stroke.Color = Color3.fromRGB(255, 220, 60)
	stroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	stroke.Parent = frame

	local title = Instance.new("TextLabel")
	title.AnchorPoint = Vector2.new(0.5, 0.5)
	title.Position = UDim2.fromScale(0.5, 0.2)
	title.Size = UDim2.fromScale(0.7, 0.18)
	title.BackgroundTransparency = 1
	title.Text = "ПОБЕДА!"
	title.TextScaled = true
	title.Font = Enum.Font.GothamBlack
	title.TextColor3 = Color3.fromRGB(255, 220, 60)
	title.TextStrokeTransparency = 0
	title.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Scale = 0.3
	scale.Parent = title

	gui.Parent = player:WaitForChild("PlayerGui")
	return gui, scale
end

local function burstConfetti(root: BasePart): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Position = Vector3.new(0, 3, 0)
	attachment.Parent = root
	for _, color in CONFETTI_COLORS do
		local emitter = Instance.new("ParticleEmitter")
		emitter.Texture = CONFETTI_TEXTURE
		emitter.Color = ColorSequence.new(color)
		emitter.LightEmission = 0.6
		emitter.Size = NumberSequence.new(0.45)
		emitter.Lifetime = NumberRange.new(1.2, 1.8)
		emitter.Speed = NumberRange.new(12, 18)
		emitter.SpreadAngle = Vector2.new(60, 60)
		emitter.Acceleration = Vector3.new(0, -22, 0)
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.RotSpeed = NumberRange.new(-200, 200)
		emitter.Enabled = false
		emitter.Parent = attachment
		emitter:Emit(math.floor(CONFETTI / #CONFETTI_COLORS))
	end
	return attachment
end

-- Камера спереди от персонажа, смотрит в лицо.
local function frontView(root: BasePart): CFrame
	local look = root.CFrame.LookVector * Vector3.new(1, 0, 1)
	if look.Magnitude < 0.01 then
		look = Vector3.new(0, 0, -1)
	end
	look = look.Unit
	local face = root.Position + Vector3.new(0, CAMERA_HEIGHT, 0)
	local eye = face + look * CAMERA_DISTANCE + Vector3.new(0, 0.6, 0)
	return CFrame.lookAt(eye, face)
end

function ClipMoment.play()
	if playing then
		return
	end
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	local humanoid = if character then character:FindFirstChildOfClass("Humanoid") else nil
	local camera = Workspace.CurrentCamera
	if
		not root
		or not root:IsA("BasePart")
		or not humanoid
		or humanoid.Health <= 0
		or not camera
	then
		return
	end
	playing = true

	local startCFrame = camera.CFrame
	local startType = camera.CameraType
	local overlay, titleScale = makeOverlay()
	local confetti = burstConfetti(root)

	camera.CameraType = Enum.CameraType.Scriptable
	local zoomIn = TweenService:Create(
		camera,
		TweenInfo.new(MOVE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ CFrame = frontView(root) }
	)
	zoomIn:Play()
	TweenService:Create(
		titleScale,
		TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()

	task.wait(MOMENT_SECONDS - MOVE_SECONDS)

	-- Возврат: туда, где камера была, затем обычное управление камерой.
	local zoomOut = TweenService:Create(
		camera,
		TweenInfo.new(MOVE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut),
		{ CFrame = startCFrame }
	)
	zoomOut:Play()
	zoomOut.Completed:Wait()

	camera.CameraType = if startType == Enum.CameraType.Scriptable
		then Enum.CameraType.Custom
		else startType
	local current = player.Character
	local currentHumanoid = if current then current:FindFirstChildOfClass("Humanoid") else nil
	if currentHumanoid then
		camera.CameraSubject = currentHumanoid
	end
	overlay:Destroy()
	task.delay(2, function()
		confetti:Destroy() -- даём частицам долететь
	end)
	playing = false
end

local function isListed(names: any): boolean
	if typeof(names) ~= "string" then
		return false
	end
	for name in string.gmatch(names, "[^,]+") do
		local trimmed = string.match(name, "^%s*(.-)%s*$")
		if trimmed == player.DisplayName then
			return true
		end
	end
	return false
end

function ClipMoment.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local duelEnd = remotes:WaitForChild("DuelEnd") :: RemoteEvent
	local freezeState = remotes:WaitForChild("FreezeState") :: RemoteEvent

	duelEnd.OnClientEvent:Connect(function(_id: any, won: any)
		if won == true then
			task.spawn(ClipMoment.play)
		end
	end)
	freezeState.OnClientEvent:Connect(function(stateName: any, info: any)
		if stateName == "end" and isListed(info) then
			task.spawn(ClipMoment.play)
		end
	end)
end

return ClipMoment
