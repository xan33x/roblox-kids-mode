--!strict
-- Цвет воды по зоне. В Config.Zones[i].water — яркий цвет зоны для подписей и баннеров;
-- настоящая вода темнее и насыщеннее: солнце и отражение неба осветляют её сами.
-- Сервер красит воду при постройке гавани, клиент (Controllers/SeaView) — при перелёте в дальние зоны.

local SeaColors = {}

function SeaColors.water(zoneColor: Color3): Color3
	local h, s, v = zoneColor:ToHSV()
	return Color3.fromHSV(h, math.min(1, s * 1.15), v * 0.52)
end

return SeaColors
