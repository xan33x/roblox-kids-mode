--!strict
-- Клип-момент победы: кадр для записи в TikTok. После победы в дуэли и у «Короля позы»
-- камера на 2 секунды плавно наезжает на своего персонажа спереди: рамка, конфетти и
-- крупное «ПОБЕДА!». Потом камера возвращается к обычной.
-- Только видимость на этом клиенте: управление персонажем не блокируется, итоги дуэли
-- и турнира по-прежнему решает сервер (здесь мы лишь слушаем его события).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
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

-- Пока идёт момент, персонаж виден целиком: стандартная камера делает его полупрозрачным,
-- когда подходит близко, а в режиме Scriptable она эту прозрачность не обновляет.
local function keepVisible(character: Model): RBXScriptConnection
	return RunService.RenderStepped:Connect(function()
		for _, part in character:GetDescendants() do
			if part:IsA("BasePart") or part:IsA("Decal") then
				part.LocalTransparencyModifier = 0
			end
		end
	end)
end

-- moveCamera = false — только рамка, конфетти и надпись: вору после победы нужно убегать,
-- и камера не должна мешать (у него 5 секунд ускорения).
function ClipMoment.play(moveCamera: boolean)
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
	TweenService:Create(
		titleScale,
		TweenInfo.new(0.35, Enum.EasingStyle.Back, Enum.EasingDirection.Out),
		{ Scale = 1 }
	):Play()

	if not moveCamera then
		task.wait(MOMENT_SECONDS)
		overlay:Destroy()
		task.delay(2, function()
			confetti:Destroy()
		end)
		playing = false
		return
	end

	local visible = keepVisible(character :: Model)
	camera.CameraType = Enum.CameraType.Scriptable
	local zoomIn = TweenService:Create(
		camera,
		TweenInfo.new(MOVE_SECONDS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ CFrame = frontView(root) }
	)
	zoomIn:Play()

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
	visible:Disconnect()
	overlay:Destroy()
	task.delay(2, function()
		confetti:Destroy() -- даём частицам долететь
	end)
	playing = false
end

local function isListed(winnerIds: any): boolean
	if typeof(winnerIds) ~= "table" then
		return false
	end
	return table.find(winnerIds, player.UserId) ~= nil
end

function ClipMoment.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local duelStart = remotes:WaitForChild("DuelStart") :: RemoteEvent
	local duelEnd = remotes:WaitForChild("DuelEnd") :: RemoteEvent
	local freezeState = remotes:WaitForChild("FreezeState") :: RemoteEvent

	local roles: { [any]: string } = {}
	duelStart.OnClientEvent:Connect(function(id: any, _opponent: any, role: any)
		if typeof(role) == "string" then
			roles[id] = role
		end
	end)
	duelEnd.OnClientEvent:Connect(function(id: any, won: any)
		local role = roles[id]
		roles[id] = nil
		if won == true then
			task.spawn(ClipMoment.play, role ~= "thief")
		end
	end)
	freezeState.OnClientEvent:Connect(function(stateName: any, _names: any, winnerIds: any)
		if stateName == "end" and isListed(winnerIds) then
			task.spawn(ClipMoment.play, true)
		end
	end)
end

return ClipMoment
