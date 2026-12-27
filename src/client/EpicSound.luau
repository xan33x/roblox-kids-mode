--!strict
-- Звуки люка Кракена и заброса. Свои записи (art/sounds/epic.py) лежат на одном аккаунте, и игре
-- другого владельца Roblox их не даёт, пока он не откроет доступ. Поэтому, пока своя запись не
-- загрузилась, звучат похожие из бесплатной библиотеки (ProSoundEffects, APM).

local SoundService = game:GetService("SoundService")

local Ui = require(script.Parent.Ui)

local EpicSound = {}

local OWN = "rbxassetid://111128777744778"
local SLOT = 2.4 -- секунд на каждый кусок записи

-- slot — номер куска своей записи; long — сколько секунд он звучит.
type Take = { slot: number, long: number, spare: number, loud: number, speed: number }
local TAKES: { [string]: Take } = {
	petal = { slot = 0, long = 1.4, spare = 9116889379, loud = 0.6, speed = 1.5 },
	lock = { slot = 1, long = 2.3, spare = 9125661444, loud = 0.7, speed = 1.1 },
	charge = { slot = 2, long = 2.36, spare = 1837834196, loud = 0.6, speed = 0.6 },
	whip = { slot = 3, long = 2.36, spare = 1837834196, loud = 1, speed = 1.3 },
	boom = { slot = 4, long = 2.36, spare = 9119476512, loud = 0.7, speed = 1 },
}

local probe: Sound? = nil

-- Начать загрузку заранее: PreloadAsync про закрытый звук говорит Success, верим только IsLoaded.
function EpicSound.warm()
	if not probe then
		probe = Ui.new("Sound", { Name = "EpicProbe", SoundId = OWN, Parent = SoundService })
	end
end

-- at — часть, от которой слышно; без неё звук слышен везде одинаково.
function EpicSound.play(name: string, volume: number, speed: number, at: BasePart?): Sound
	EpicSound.warm()
	local take = TAKES[name]
	local own = probe ~= nil and probe.IsLoaded and probe.TimeLength > SLOT
	local rate = if own then speed else speed * take.speed
	local sound: Sound = Ui.new("Sound", {
		SoundId = if own then OWN else "rbxassetid://" .. take.spare,
		Volume = if own then volume else volume * take.loud,
		PlaybackSpeed = rate,
		TimePosition = if own then take.slot * SLOT else 0,
		RollOffMode = Enum.RollOffMode.Linear,
		RollOffMinDistance = 14,
		RollOffMaxDistance = 130,
		Parent = at or SoundService,
	})
	sound:Play()
	-- Дальше на той же записи чужие куски: обрываем.
	task.delay(take.long / rate, function()
		sound:Destroy()
	end)
	return sound
end

return EpicSound
