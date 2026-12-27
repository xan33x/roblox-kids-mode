--!strict
-- «+8 XP» на каждый рывок тренировки (раздел 3.6): числа вылетают за спиной игрока, по
-- очереди слева и справа, и не закрывают табло над ведром. Поймал кружок — они крупнее и другого цвета, чем выше серия, тем жарче.
-- Видит их только сам игрок.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Format = require(ReplicatedStorage.Shared.Format)
local Ui = require(script.Parent.Parent.Ui)

local TrainNumbers = {}

local MANY = 5 -- столько чисел видно сразу
local RISE, LASTS = 1.3, 0.85 -- на сколько студов и за сколько секунд поднимается
local SIZE = Vector2.new(220, 46)

-- Цвет ускорения: обычный рывок, ×2, ×3, ×4. Тем же цветом кружок (Controllers/TrainingUi).
function TrainNumbers.tint(times: number): Color3
	return if times >= 4
		then Color3.fromRGB(255, 92, 92)
		elseif times >= 3 then Color3.fromRGB(255, 176, 48)
		elseif times >= 2 then Color3.fromRGB(222, 140, 255)
		else Color3.fromRGB(150, 238, 255)
end

type Float = { spot: Attachment, board: BillboardGui, label: TextLabel, pop: UIScale }

function TrainNumbers.start()
	local player = Players.LocalPlayer
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local TrainTug = remotes:WaitForChild("TrainTug") :: RemoteEvent
	local floats: { Float } = {}
	for i = 1, MANY do
		local spot = Ui.new("Attachment", { Name = "TrainNumber", Parent = workspace.Terrain })
		local board = Ui.new("BillboardGui", {
			Name = "TrainNumber" .. i,
			Adornee = spot,
			AlwaysOnTop = true,
			ResetOnSpawn = false,
			Enabled = false,
			Parent = player:WaitForChild("PlayerGui"),
		})
		local label = Ui.label({
			AnchorPoint = Vector2.new(0.5, 0.5),
			Position = UDim2.fromScale(0.5, 0.5),
			Size = UDim2.fromOffset(SIZE.X, SIZE.Y),
			Outline = 4,
			Parent = board,
		})
		floats[i] = {
			spot = spot,
			board = board,
			label = label,
			pop = Ui.new("UIScale", { Parent = label }),
		}
	end
	local turn = 0
	TrainTug.OnClientEvent:Connect(function(owner: any, _stage: any, gain: any, times: any)
		local character = player.Character
		local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
		if owner ~= player or typeof(gain) ~= "number" or not (root and root:IsA("BasePart")) then
			return
		end
		turn += 1
		local float = floats[turn % MANY + 1]
		local boost = if typeof(times) == "number" then times else 1
		local k = Ui.scale() * (0.86 + 0.14 * boost)
		float.board.Size = UDim2.fromOffset(SIZE.X * k * 1.3, SIZE.Y * k * 1.3)
		float.label.Text = "+" .. Format.big(gain) .. " XP"
		float.label.TextColor3 = TrainNumbers.tint(boost)
		-- Камера сбоку, поэтому «вперёд и назад» для игрока — это вправо и влево на экране.
		float.spot.WorldPosition = root.CFrame
			* Vector3.new(0, 1.7, if turn % 2 == 0 then 3.4 else 2)
		float.board.StudsOffsetWorldSpace = Vector3.zero
		float.board.Enabled = true
		float.pop.Scale = k * 0.4
		TweenService:Create(float.pop, TweenInfo.new(0.22, Enum.EasingStyle.Back), { Scale = k })
			:Play()
		local rise = TweenService:Create(
			float.board,
			TweenInfo.new(LASTS, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			{ StudsOffsetWorldSpace = Vector3.new(0, RISE, 0) }
		)
		rise:Play()
		local mine = turn
		task.delay(LASTS - 0.16, function()
			if mine + MANY > turn then
				TweenService:Create(float.pop, TweenInfo.new(0.16), { Scale = 0 }):Play()
			end
		end)
	end)
end

return TrainNumbers
