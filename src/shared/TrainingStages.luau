--!strict
-- Лестница тренировки: ведро → пруд → разлом, внутри — грейды, каждый покупают за деньги
-- (раздел 3.6). Общее для сервера (опыт за предмет, вид места) и клиента (панель улучшения).

local Config = require(script.Parent.Config)

local TrainingStages = {}

export type Tier = {
	index: number, -- номер на всей лестнице, с 1
	stage: number,
	grade: number,
	name: string,
	gain: number,
	color: Color3,
	price: number,
}

local TIERS: { Tier } = {}
for s, stage: any in Config.Training.Stages :: any do
	for g: number, grade: any in stage.grades do
		table.insert(TIERS, {
			index = #TIERS + 1,
			stage = s,
			grade = g,
			name = grade.name,
			gain = grade.gain,
			color = grade.color,
			price = grade.price,
		})
	end
end
TrainingStages.count = #TIERS

function TrainingStages.tier(index: number): Tier
	return TIERS[math.clamp(index, 1, #TIERS)]
end

-- Опыт за один рывок, если бы предмет ничего не добавлял: по нему места и сравнивают.
function TrainingStages.rate(tier: Tier): number
	return tier.gain / Config.Training.TugsPerItem[tier.stage]
end

-- До 23.12.2026 место росло само по уровню тренировки. Пороги — чтобы перенести старые профили.
local OLD_LEVELS = { 0, 15, 30, 50, 75, 100, 600, 1000, 1600, 2500, 4000, 6000, 9000 }
function TrainingStages.fromLevel(level: number): number
	local index = 1
	for i, from in OLD_LEVELS do
		if level >= from then
			index = i
		end
	end
	return index
end

-- Предметы, которые вылетают на этом грейде (свои у грейда или общие у этапа).
function TrainingStages.items(tier: Tier): { string }
	local stage = Config.Training.Stages[tier.stage]
	local grade = stage.grades[tier.grade] :: any
	return if grade.items then grade.items else stage.items
end

return TrainingStages
