--!strict
-- Камера тренировки, как в катсцене: встал в круг — она уходит вбок и показывает и игрока, и ведро,
-- медленно плывёт по дуге и вздрагивает на рывках. Повёл камеру сам — она снова твоя до
-- следующей тренировки. Ушёл из круга — обычная камера.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local TrainMotion = require(script.Parent.Parent.TrainMotion)

local TrainCamera = {}

local STEP = "TrainCamera"
local FOV, USUAL = 48, 70
local ANGLE = math.rad(62) -- 0 — из-за спины, 90 — ровно сбоку
local SWAY = math.rad(9)
local HEIGHT = 0.27 -- насколько выше смотрит, доля расстояния
local AHEAD = 2.6 -- середина кадра между игроком и ведром, ближе к игроку: слева кнопки меню
local SPAN = 12.5 -- студов от середины кадра до края по горизонтали
local LOWER = -0.7 -- точка взгляда ниже пояса: внизу экрана полоса силы, ноги должны быть над ней
local ENTER = 0.9

local active = false

local function rootOf(player: Player): BasePart?
	local character = player.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	return if root and root:IsA("BasePart") then root else nil
end

local function release()
	if not active then
		return
	end
	active = false
	RunService:UnbindFromRenderStep(STEP)
	local camera = workspace.CurrentCamera
	if camera.CameraType == Enum.CameraType.Scriptable then
		camera.CameraType = Enum.CameraType.Custom
	end
	-- Угол обзора возвращается сам, если его не забрала другая сцена.
	local from, t0 = camera.FieldOfView, os.clock()
	local link: RBXScriptConnection
	link = RunService.RenderStepped:Connect(function()
		local u = math.min(1, (os.clock() - t0) / 0.35)
		if active or camera.CameraType ~= Enum.CameraType.Custom then
			link:Disconnect()
			return
		end
		camera.FieldOfView = from + (USUAL - from) * (1 - (1 - u) ^ 3)
		if u >= 1 then
			link:Disconnect()
		end
	end)
end

local function hold(player: Player)
	local camera = workspace.CurrentCamera
	if active or not rootOf(player) or camera.CameraType ~= Enum.CameraType.Custom then
		return
	end
	active = true
	local start, startFov, t0 = camera.CFrame, camera.FieldOfView, os.clock()
	local seen = TrainMotion.count(player)
	local punch, speed = 0, 0 -- пружина удара на рывок
	local lean = 0 -- кадр мягко едет за телом
	camera.CameraType = Enum.CameraType.Scriptable
	RunService:BindToRenderStep(STEP, Enum.RenderPriority.Camera.Value + 1, function(dt: number)
		local root = rootOf(player)
		if not root or camera.CameraType ~= Enum.CameraType.Scriptable then
			release()
			return
		end
		local count, big = TrainMotion.count(player)
		if count ~= seen then
			seen = count
			speed += if big then 11 else 5
		end
		local left = math.min(dt, 0.1)
		while left > 0 do
			local h = math.min(left, 1 / 120)
			speed += (-punch * 120 - speed * 13) * h
			punch += speed * h
			left -= h
		end
		lean += (math.max(0, TrainMotion.pull(player)) - lean) * (1 - math.exp(-5 * dt))

		local t = os.clock() - t0
		local forward = root.CFrame.LookVector
		local right = root.CFrame.RightVector
		local angle = ANGLE + math.sin(t * 0.4) * SWAY
		local fov = FOV - 5 * punch
		-- На узком экране отъезжаем: ведро и игрок всегда в кадре.
		local view = camera.ViewportSize
		local tan = math.tan(math.rad(FOV / 2))
		local away = math.clamp(SPAN / (tan * view.X / math.max(1, view.Y)), 13, 34)
		local focus = root.Position + forward * (AHEAD - 0.5 * lean) + Vector3.new(0, LOWER, 0)
		local from = (right * math.sin(angle) - forward * math.cos(angle) + Vector3.new(
			0,
			HEIGHT + 0.03 * math.sin(t * 0.55),
			0
		)).Unit
		local goal = CFrame.lookAt(focus + from * away, focus) * CFrame.Angles(0, 0, 0.012 * punch)
		local u = math.min(1, t / ENTER)
		local k = u * u * (3 - 2 * u)
		camera.CFrame = if u < 1 then start:Lerp(goal, k) else goal
		camera.FieldOfView = startFov + (fov - startFov) * k
	end)
end

function TrainCamera.start()
	local player = Players.LocalPlayer
	player:GetAttributeChangedSignal("Training"):Connect(function()
		if player:GetAttribute("Training") == true then
			hold(player)
		else
			release()
		end
	end)
	-- Повёл камеру сам: правая кнопка мыши, палец по экрану мимо кнопок, правый стик.
	UserInputService.InputBegan:Connect(function(input: InputObject, used: boolean)
		if not used and input.UserInputType == Enum.UserInputType.MouseButton2 then
			release()
		end
	end)
	UserInputService.TouchPan:Connect(function(_, moved: Vector2, _, _, used: boolean)
		if not used and moved.Magnitude > 24 then
			release()
		end
	end)
	UserInputService.InputChanged:Connect(function(input: InputObject)
		if
			input.KeyCode == Enum.KeyCode.Thumbstick2
			and (input.Position * Vector3.new(1, 1, 0)).Magnitude > 0.4
		then
			release()
		end
	end)
end

return TrainCamera
