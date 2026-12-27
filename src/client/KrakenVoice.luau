--!strict
-- Голос Кракена: рёв, рычание, стон от удара. Записи зверей и чудищ из библиотеки ProSoundEffects:
-- они открыты любой игре. Раньше тут был замедленный взрыв, и он звучал как гром.
-- Рёв из двух слоёв: чудище на средних частотах (его слышно и в динамике телефона) и горловое рычание
-- под ним. Эквалайзер срезает верх, чтобы не резало уши. Громкость — по замеру: рёв втрое тише
-- прежнего.

local SoundService = game:GetService("SoundService")

local Ui = require(script.Parent.Ui)

local KrakenVoice = {}

-- from и long — какой кусок записи звучит, секунды.
type Layer = { id: number, volume: number, speed: number, from: number, long: number }
local BEAST = 9113987603 -- Creature Vocal Giant Crab, Monster Roars
local THROAT = 9113972977 -- Creature Growls Lion, Gurgling Groan
local RUMBLE = 9125470992 -- Creature Growls Lion, Deep Guttural Rumbling
local CALLS: { [string]: { Layer } } = {
	-- Вырвался из люка: долгий рёв на весь пляж.
	rise = {
		{ id = BEAST, volume = 0.5, speed = 0.72, from = 0.45, long = 2.6 },
		{ id = RUMBLE, volume = 0.35, speed = 0.8, from = 1.2, long = 2.6 },
	},
	-- Ревёт в лицо бойцу: коротко, пасть открыта секунду.
	roar = {
		{ id = BEAST, volume = 0.42, speed = 0.82, from = 0.95, long = 1.7 },
		{ id = THROAT, volume = 0.35, speed = 0.75, from = 0, long = 1.5 },
	},
	-- Гарпун попал: недовольное кряхтение.
	hurt = { { id = THROAT, volume = 0.3, speed = 1, from = 0.7, long = 0.85 } },
	-- Побеждён: стонет и уходит под воду.
	beaten = {
		{ id = BEAST, volume = 0.32, speed = 0.58, from = 1.6, long = 1.5 },
		{ id = THROAT, volume = 0.3, speed = 0.55, from = 0, long = 1.7 },
	},
	-- Ждёт бойца: негромко ворчит.
	idle = { { id = RUMBLE, volume = 0.3, speed = 0.85, from = 0.4, long = 3.4 } },
}
local FADE = 0.35 -- так долго стихает конец

-- at — часть, от которой слышно (издалека тише); без неё громкость одна для всех.
function KrakenVoice.play(name: string, power: number, at: BasePart?)
	for _, layer in CALLS[name] do
		local volume = layer.volume * power
		local sound: Sound = Ui.new("Sound", {
			Name = "KrakenVoice",
			SoundId = "rbxassetid://" .. layer.id,
			Volume = volume,
			PlaybackSpeed = layer.speed * (0.96 + math.random() * 0.08),
			TimePosition = layer.from,
			RollOffMode = Enum.RollOffMode.Linear,
			RollOffMinDistance = 24,
			RollOffMaxDistance = 190,
			Parent = at or SoundService,
		})
		Ui.new("EqualizerSoundEffect", {
			HighGain = -14,
			MidGain = -2,
			LowGain = 0,
			Parent = sound,
		})
		sound:Play()
		local ends = layer.long / sound.PlaybackSpeed
		task.delay(math.max(0, ends - FADE), function()
			for i = 1, 10 do
				sound.Volume = volume * (1 - i / 10)
				task.wait(FADE / 10)
			end
			sound:Destroy()
		end)
	end
end

-- Загрузить заранее, чтобы первый рёв не опоздал.
function KrakenVoice.warm()
	for _, id in { BEAST, THROAT, RUMBLE } do
		Ui.new("Sound", {
			Name = "KrakenVoiceWarm",
			SoundId = "rbxassetid://" .. id,
			Volume = 0,
			Parent = SoundService,
		})
	end
end

return KrakenVoice
