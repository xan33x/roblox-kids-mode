--!strict
-- Твёрдые стены барьеров для своего персонажа. Сервер ставит барьеры без столкновений,
-- а здесь для каждого барьера, которому не хватает кроссовок, создаётся невидимая
-- локальная стена: своим персонажем управляет клиент, поэтому она его держит.
-- После покупки кроссовок стены пересчитываются сразу. При касании закрытой стены
-- раз в 3 секунды на экране подсказка «👟 Прокачай кроссовки до N».
-- Сервер всё равно проверяет положение игрока (PlushGame.checkBiomes).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Biomes = require(ReplicatedStorage.Shared.Biomes)

local BiomeBarriers = {}

local WALL_HEIGHT = 60

function BiomeBarriers.start()
	local player = Players.LocalPlayer

	local folder = Instance.new("Folder")
	folder.Name = "LocalBarriers"
	folder.Parent = workspace

	local gui = Instance.new("ScreenGui")
	gui.Name = "BarrierHint"
	gui.ResetOnSpawn = false
	gui.Parent = player:WaitForChild("PlayerGui")
	local hint = Instance.new("TextLabel")
	hint.AnchorPoint = Vector2.new(0.5, 0.5)
	hint.Position = UDim2.fromScale(0.5, 0.38)
	hint.Size = UDim2.fromOffset(560, 44)
	hint.BackgroundTransparency = 1
	hint.Font = Enum.Font.GothamBlack
	hint.TextScaled = true
	hint.TextColor3 = Color3.fromRGB(150, 220, 255)
	hint.TextStrokeTransparency = 0
	hint.Visible = false
	hint.Parent = gui
	local scale = Instance.new("UIScale")
	scale.Parent = hint
	local camera = workspace.CurrentCamera
	local function refreshScale()
		scale.Scale = math.clamp(camera.ViewportSize.Y / 560, 0.6, 1)
	end
	camera:GetPropertyChangedSignal("ViewportSize"):Connect(refreshScale)
	refreshScale()

	local lastHint = 0
	local hintToken = 0
	local function showHint(level: number)
		if os.clock() - lastHint < 3 then
			return
		end
		lastHint = os.clock()
		hintToken += 1
		local token = hintToken
		hint.Text = string.format("👟 Прокачай кроссовки до %d", level)
		hint.Visible = true
		task.delay(2.5, function()
			if token == hintToken then
				hint.Visible = false
			end
		end)
	end

	-- Ширина стены — вся ширина поля: берём её у серверного барьера.
	local world = workspace:WaitForChild("PlushWorld")
	local serverBarriers = world:WaitForChild("Barriers")

	local walls: { [number]: BasePart } = {}

	local function widthFor(zi: number): number
		local server = serverBarriers:FindFirstChild("Barrier" .. zi)
		return if server and server:IsA("BasePart") then server.Size.X else 400
	end

	local function refresh()
		local level = player:GetAttribute("SpeedLevel")
		local speedLevel = if typeof(level) == "number" then level else 0
		for zi, zc in Config.Zones do
			local closed = zc.minSpeedLevel > speedLevel
			local wall = walls[zi]
			if closed and not wall then
				local part = Instance.new("Part")
				part.Name = "LocalBarrier" .. zi
				part.Anchored = true
				part.CanCollide = true
				part.Transparency = 1
				part.CastShadow = false
				part.Size = Vector3.new(widthFor(zi), WALL_HEIGHT, 2)
				part.Position = Vector3.new(0, WALL_HEIGHT / 2, Biomes.barrierZ(zc) - 0.5)
				local need = zc.minSpeedLevel
				part.Touched:Connect(function(hit: BasePart)
					local character = player.Character
					if character and hit:IsDescendantOf(character) then
						showHint(need)
					end
				end)
				part.Parent = folder
				walls[zi] = part
			elseif not closed and wall then
				wall:Destroy()
				walls[zi] = nil
			end
		end
	end

	player:GetAttributeChangedSignal("SpeedLevel"):Connect(refresh)
	serverBarriers.ChildAdded:Connect(refresh)
	refresh()
end

return BiomeBarriers
