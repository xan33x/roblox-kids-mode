--!strict
-- Общее у катсцен (заброс — Controllers/Cast, бой с Кракеном — Controllers/KrakenFight): прячет
-- остальной интерфейс, таблички мира и управление, а потом возвращает всё как было.

local GuiService = game:GetService("GuiService")
local Players = game:GetService("Players")
local StarterGui = game:GetService("StarterGui")

local Ui = require(script.Parent.Ui)

local Cutscene = {}

local hidden: { LayerCollector } = {}
local savedFov = 70
local running = false

-- Полоса Roblox сверху: на время катсцены просим её убрать. В Studio (26.12.2026) она остаётся,
-- хотя документация обещает иное, поэтому чат из неё убираем отдельно: это работает.
local function topbar(on: boolean)
	pcall(function()
		StarterGui:SetCore("TopbarEnabled", on)
	end)
	StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Chat, on)
end

-- keep — экраны самой катсцены.
function Cutscene.enter(keep: { ScreenGui })
	if running then
		return
	end
	running = true
	Ui.closeWindow(true)
	savedFov = workspace.CurrentCamera.FieldOfView
	for _, other in Players.LocalPlayer:WaitForChild("PlayerGui"):GetChildren() do
		if
			other:IsA("ScreenGui")
			and other.Enabled
			and other.Name ~= "TouchGui"
			and other.Name ~= "ScreenFx" -- вспышки и затемнение — часть катсцены
			and not table.find(keep, other)
		then
			other.Enabled = false
			table.insert(hidden, other)
		end
	end
	-- Таблички мира (стрелки CAST, часы Кракена) в кадре мешают.
	for _, inst in workspace:WaitForChild("Harbor"):GetDescendants() do
		if inst:IsA("BillboardGui") and inst.Enabled then
			inst.Enabled = false
			table.insert(hidden, inst)
		end
	end
	GuiService.TouchControlsEnabled = false
	topbar(false)
end

-- Камера после катсцены встаёт за спину персонажа.
function Cutscene.leave()
	if not running then
		return
	end
	running = false
	for _, other in hidden do
		other.Enabled = true
	end
	table.clear(hidden)
	GuiService.TouchControlsEnabled = true
	topbar(true)
	local camera = workspace.CurrentCamera
	camera.FieldOfView = savedFov
	local character = Players.LocalPlayer.Character
	local root = if character then character:FindFirstChild("HumanoidRootPart") else nil
	if root and root:IsA("BasePart") then
		local back = root.Position + root.CFrame.LookVector * -13 + Vector3.new(0, 6, 0)
		camera.CFrame = CFrame.lookAt(back, root.Position + Vector3.new(0, 1.5, 0))
	end
	camera.CameraType = Enum.CameraType.Custom
end

return Cutscene
