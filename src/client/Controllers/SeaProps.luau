--!strict
-- Покачивание декора в море (тег SeaBob, атрибуты Amp, Phase и Tilt — доля
-- наклона: большие суда почти не кренятся) и вращение винтов
-- вертолётов (тег SeaSpin, атрибут Speed). Только на клиенте, только рядом с камерой.

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")

local SeaProps = {}

local RANGE = 700

function SeaProps.start()
	local base: { [Model]: CFrame } = {}
	RunService.RenderStepped:Connect(function()
		local camera = workspace.CurrentCamera
		if not camera then
			return
		end
		local eye = camera.CFrame.Position
		local t = os.clock()
		for _, inst in CollectionService:GetTagged("SeaBob") do
			if not inst:IsA("Model") then
				continue
			end
			local b = base[inst]
			if not b then
				b = inst:GetPivot()
				base[inst] = b
			end
			if (b.Position - eye).Magnitude > RANGE then
				continue
			end
			local amp = inst:GetAttribute("Amp")
			local phase = inst:GetAttribute("Phase")
			local a = if typeof(amp) == "number" then amp else 0.3
			local ph = if typeof(phase) == "number" then phase else 0
			local tilt = inst:GetAttribute("Tilt")
			local lean = if typeof(tilt) == "number" then tilt else 1
			local wave = t * 1.4 + ph
			inst:PivotTo(
				b
					* CFrame.new(0, math.sin(wave) * a, 0)
					* CFrame.Angles(
						math.sin(wave * 0.8) * 0.04 * lean,
						0,
						math.cos(wave * 0.7) * 0.05 * lean
					)
			)
		end
		for _, inst in CollectionService:GetTagged("SeaSpin") do
			if inst:IsA("Model") then
				local speed = inst:GetAttribute("Speed")
				local pivot = inst:GetPivot()
				inst:PivotTo(
					pivot
						* CFrame.Angles(
							0,
							(if typeof(speed) == "number" then speed else 10) / 60,
							0
						)
				)
			end
		end
	end)
end

return SeaProps
