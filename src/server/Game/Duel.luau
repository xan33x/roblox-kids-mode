--!strict
-- Дуэль «повтори позу»: 3 позы по ~1,4 секунды. Кто повторил больше и быстрее, тот победил.
-- При полной ничьей побеждает хозяин: так у детей реже отбирают плюшей.
-- Ответы проверяет только сервер: клиент присылает лишь выбранную позу.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Config = require(ReplicatedStorage.Shared.Config)
local Remotes = require(script.Parent.Remotes)

type Side = { score: number, time: number, answered: { [number]: boolean } }
type DuelData = {
	sequence: { string },
	currentIndex: number,
	windowOpen: boolean,
	windowStart: number,
	sides: { [Player]: Side },
}

local Duel = {}

local active: { [number]: DuelData } = {}
local nextId = 0

Remotes.DuelInput.OnServerEvent:Connect(
	function(player: Player, duelId: any, index: any, poseId: any)
		local duel = if typeof(duelId) == "number" then active[duelId] else nil
		if not duel or not duel.windowOpen or duel.currentIndex ~= index then
			return
		end
		local side = duel.sides[player]
		if not side or side.answered[duel.currentIndex] then
			return
		end
		side.answered[duel.currentIndex] = true
		if typeof(poseId) == "string" and poseId == duel.sequence[duel.currentIndex] then
			side.score += 1
			side.time += os.clock() - duel.windowStart
		else
			side.time += Config.Duel.PoseWindow
		end
	end
)

function Duel.start(owner: Player, thief: Player, onFinished: (winner: Player) -> ())
	nextId += 1
	local id = nextId
	local sequence: { string } = {}
	for i = 1, Config.Duel.PoseCount do
		sequence[i] = Config.Poses[math.random(#Config.Poses)].id
	end
	local ownerSide: Side = { score = 0, time = 0, answered = {} }
	local thiefSide: Side = { score = 0, time = 0, answered = {} }
	local duel: DuelData = {
		sequence = sequence,
		currentIndex = 0,
		windowOpen = false,
		windowStart = 0,
		sides = { [owner] = ownerSide, [thief] = thiefSide },
	}
	active[id] = duel

	task.spawn(function()
		Remotes.DuelStart:FireClient(owner, id, thief.DisplayName, "owner")
		Remotes.DuelStart:FireClient(thief, id, owner.DisplayName, "thief")
		task.wait(Config.Duel.IntroSeconds)

		for i, poseId in sequence do
			if not owner.Parent or not thief.Parent then
				break
			end
			duel.currentIndex = i
			duel.windowStart = os.clock()
			duel.windowOpen = true
			Remotes.DuelPose:FireClient(owner, id, i, #sequence, poseId, Config.Duel.PoseWindow)
			Remotes.DuelPose:FireClient(thief, id, i, #sequence, poseId, Config.Duel.PoseWindow)
			task.wait(Config.Duel.PoseWindow)
			duel.windowOpen = false
			for _, side in duel.sides do
				if not side.answered[i] then
					side.time += Config.Duel.PoseWindow
				end
			end
			task.wait(Config.Duel.GapSeconds)
		end
		active[id] = nil

		local thiefWins = thiefSide.score > ownerSide.score
			or (thiefSide.score == ownerSide.score and thiefSide.time < ownerSide.time)
		if not thief.Parent then
			thiefWins = false
		elseif not owner.Parent then
			thiefWins = true
		end

		if owner.Parent then
			Remotes.DuelEnd:FireClient(owner, id, not thiefWins, ownerSide.score, thiefSide.score)
		end
		if thief.Parent then
			Remotes.DuelEnd:FireClient(thief, id, thiefWins, thiefSide.score, ownerSide.score)
		end
		onFinished(if thiefWins then thief else owner)
	end)
end

return Duel
