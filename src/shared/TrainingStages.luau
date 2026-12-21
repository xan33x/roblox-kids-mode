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
	local stages: { any } = Config.Training.Stages :: any
	local found: Tier? = nil
	for s, stage: any in stages do
		for g: number, grade: any in stage.grades do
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

-- Предметы, которые вылетают на этом грейде (свои у грейда или общие у этапа).
function TrainingStages.items(tier: Tier): { string }
	local stage = Config.Training.Stages[tier.stage]
	local grade = stage.grades[tier.grade] :: any
	return if grade.items then grade.items else stage.items
end

return TrainingStages
