--!strict
-- Звуки патронов для Кракена: заряжание, удары, орбитальный луч. Записи из бесплатной библиотеки
-- Roblox (ProSoundEffects): работают в любой игре. Слышит их только свой боец.

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")

local Ui = require(script.Parent.Ui)

local KrakenSound = {}

-- long — сколько секунд звучит, потом затихает; from — с какой секунды записи.
type Take = { id: number, loud: number, speed: number, long: number, from: number? }
local TAKES: { [string]: Take } = {
	latch = { id = 9116729170, loud = 0.5, speed = 1.2, long = 0.8 },
	bolt = { id = 9116357621, loud = 0.6, speed = 1.15, long = 1.2 },
	spin = { id = 9114446852, loud = 0.25, speed = 1.7, long = 0.7 },
	plasma = { id = 9118792735, loud = 0.5, speed = 0.8, long = 1.6 },
	explode = { id = 9114554766, loud = 0.55, speed = 1.05, long = 2.6 },
	burn = { id = 9114439216, loud = 0.35, speed = 0.95, long = 2.4 },
	zap = { id = 9116279339, loud = 0.5, speed = 0.9, long = 1 },
	arcs = { id = 9114236059, loud = 0.4, speed = 1.1, long = 2 },
	steam = { id = 9118882814, loud = 0.3, speed = 0.85, long = 1.6 },
	freeze = { id = 9125611419, loud = 0.5, speed = 1.2, long = 1.8 },
	crack = { id = 9114858583, loud = 0.6, speed = 1.25, long = 0.7 },
	shatter = { id = 9114857473, loud = 0.7, speed = 0.9, long = 2 },
	shards = { id = 9125610574, loud = 0.45, speed = 1, long = 2.4 },
	servo = { id = 9118354013, loud = 0.45, speed = 1.3, long = 0.9 },
	bite = { id = 9125689237, loud = 0.6, speed = 1.4, long = 0.4 },
	beep = { id = 9114285303, loud = 0.35, speed = 1.2, long = 0.16 },
	charge = { id = 9118784956, loud = 0.5, speed = 0.7, long = 1.7 },
	beam = { id = 9118803959, loud = 0.6, speed = 0.8, long = 1.8 },
	flyby = { id = 1837832038, loud = 0.75, speed = 1.35, long = 1.9, from = 2.6 },
	hull = { id = 9119810856, loud = 1.4, speed = 1.3, long = 1.9, from = 6.9 },
	pass = { id = 9114342834, loud = 2, speed = 1.25, long = 0.9, from = 4.75 },
	thunder = { id = 9126099928, loud = 0.6, speed = 1.1, long = 2.2 },
}

local probes: { Sound } = {}

-- Подгрузить заранее: первый удар не должен быть немым.
function KrakenSound.warm()
	if #probes > 0 then
		return
	end
	for name, take in TAKES do
		local probe = Ui.new("Sound", {
			Name = "Ammo" .. name,
			SoundId = "rbxassetid://" .. take.id,
			Parent = SoundService,
		})
		table.insert(probes, probe)
	end
end

function KrakenSound.play(name: string, power: number?, speed: number?)
	local take = TAKES[name]
	local rate = take.speed * (speed or 1) * (0.97 + math.random() * 0.06)
	local sound: Sound = Ui.new("Sound", {
		SoundId = "rbxassetid://" .. take.id,
		Volume = take.loud * (power or 1),
		PlaybackSpeed = rate,
		TimePosition = take.from or 0,
		Parent = SoundService,
	})
	sound:Play()
	local fade = math.min(0.25, take.long * 0.3)
	task.delay(take.long - fade, function()
		TweenService:Create(sound, TweenInfo.new(fade), { Volume = 0 }):Play()
		task.wait(fade + 0.05)
		sound:Destroy()
	end)
end

return KrakenSound
