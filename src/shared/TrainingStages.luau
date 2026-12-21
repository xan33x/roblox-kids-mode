--!strict
-- Где игрок на лестнице тренировки: этап и грейд по уровню (раздел 3.6).
-- Общее для сервера (сила за предмет, вид места) и клиента (панель прогресса).

local Config = require(script.Parent.Config)

local TrainingStages = {}

export type Tier = {
	stage: number,
	grade: number,
	name: string,
	gain: number,
	color: Color3,
	level: number, -- с какого уровня открыт этот грейд
	nextLevel: number?, -- уровень следующего грейда, nil на последнем
	nextName: string?,
	nextIsStage: boolean, -- следующий шаг меняет само место
}

function TrainingStages.tier(level: number): Tier
	local stages = Config.Training.Stages
	local found: Tier? = nil
	for s, stage in stages do
		for g, grade in stage.grades do
			if level >= grade.level then
				found = {
					stage = s,
					grade = g,
					name = grade.name,
					gain = grade.gain,
					color = grade.color,
					level = grade.level,
					nextLevel = nil,
					nextName = nil,
					nextIsStage = false,
				}
			elseif found then
				found.nextLevel = grade.level
				found.nextName = grade.name
				found.nextIsStage = g == 1
				return found
			end
		end
	end
	return found :: Tier
end

function TrainingStages.item(stage: number, roll: number): string
	local items = Config.Training.Stages[stage].items
	return items[(roll % #items) + 1]
end

return TrainingStages
