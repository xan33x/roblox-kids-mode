--!strict
-- Часы Кракена: раз в Period секунд он ломится сквозь стекло и держится ShowTime секунд.
-- Сервер ведёт только время (атрибуты на модели KrakenGate), удары и щупальца рисует клиент
-- (Controllers/Kraken). Прототип: наград и боя пока нет.

local Kraken = {}

local PERIOD = 300 -- пять минут до прорыва
local SHOW_TIME = 12

function Kraken.start()
	local gate = workspace:WaitForChild("Harbor"):WaitForChild("KrakenGate")
	while true do
		local at = workspace:GetServerTimeNow() + PERIOD
		gate:SetAttribute("OpenAt", at)
		gate:SetAttribute("CloseAt", at + SHOW_TIME)
		task.wait(PERIOD + SHOW_TIME)
	end
end

return Kraken
