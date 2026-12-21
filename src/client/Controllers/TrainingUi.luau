--!strict
-- Тренировка «Вытащи со дна»: у мостков своего аквариума появляется крупная кнопка PULL.
-- Тап — рывок (сервер проверяет расстояние и частоту), над головой всплывает «+сила».

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Format = require(ReplicatedStorage.Shared.Format)
local Ui = require(script.Parent.Parent.Ui)

local TrainingUi = {}

local RANGE = 9

function TrainingUi.start()
	local player = Players.LocalPlayer
	local TrainPull =
		ReplicatedStorage:WaitForChild("Remotes"):WaitForChild("TrainPull") :: RemoteEvent
	local gui = Ui.screen("Training", 2)

	local button = Ui.button({
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -150),
		Size = UDim2.fromOffset(150, 150),
		BackgroundColor3 = Color3.fromRGB(120, 200, 80),
		Text = "⚓\nPULL",
		Visible = false,
		Parent = gui,
	})
	Ui.corner(button, 75)
	Ui.stroke(button, Ui.WHITE, 3)
	Ui.scaled(button)
	local load = Ui.label({
		AnchorPoint = Vector2.new(1, 1),
		Position = UDim2.new(1, -24, 1, -306),
		Size = UDim2.fromOffset(220, 30),
		Visible = false,
		TextStrokeTransparency = 0.3,
		Parent = gui,
	})
	Ui.scaled(load)

	local function spot(): BasePart?
		local index = player:GetAttribute("Aquarium")
		local harbor = workspace:FindFirstChild("Harbor")
		local tanks = if harbor then harbor:FindFirstChild("Aquariums") else nil
		local model = if tanks and typeof(index) == "number"
			then tanks:FindFirstChild("Aquarium" .. index)
			else nil
		local part = if model then model:FindFirstChild("TrainingSpot") else nil
		return if part and part:IsA("BasePart") then part else nil
	end

	local lastStrength = 0
	local function floatGain()
		local strength = player:GetAttribute("Strength")
		if typeof(strength) ~= "number" then
			return
		end
		local gain = strength - lastStrength
		lastStrength = strength
		if gain <= 0 or not button.Visible then
			return
		end
		local text = Ui.label({
			AnchorPoint = Vector2.new(0.5, 1),
			Position = UDim2.fromScale(0.5, 0),
			Size = UDim2.fromOffset(140, 36),
			TextColor3 = Ui.ACCENT,
			TextStrokeTransparency = 0,
			Text = "+" .. Format.big(gain) .. " 💪",
			Parent = button,
		})
		TweenService:Create(text, TweenInfo.new(0.8), {
			Position = UDim2.new(0.5, 0, 0, -60),
			TextTransparency = 1,
			TextStrokeTransparency = 1,
		}):Play()
		task.delay(0.85, function()
			text:Destroy()
		end)
	end
	local initial = player:GetAttribute("Strength")
	lastStrength = if typeof(initial) == "number" then initial else 0
	player:GetAttributeChangedSignal("Strength"):Connect(floatGain)

	button.Activated:Connect(function()
		TrainPull:FireServer()
	end)

	RunService.Heartbeat:Connect(function()
		local part = spot()
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		local near = part ~= nil
			and root ~= nil
			and root:IsA("BasePart")
			and (root.Position - part.Position).Magnitude <= RANGE
		button.Visible = near
		load.Visible = near
		local loadName = player:GetAttribute("TrainLoad")
		load.Text = "Pulling: " .. (if typeof(loadName) == "string" then loadName else "Old Boot")
	end)
end

return TrainingUi
