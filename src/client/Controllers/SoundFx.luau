--!strict
-- Звуки игры на клиенте. Сервер присылает имя события (Remotes.Sfx), здесь играется
-- звук из Config.Sounds.Events и, если пришёл id плюша, его голос из Config.Sounds.Voices.
-- Звуки с id = 0 ещё не подобраны: тогда тишина, без ошибок.
-- Другие контроллеры могут играть звук напрямую: SoundFx.play("barrier").

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Config = require(ReplicatedStorage.Shared.Config)

local SoundFx = {}

local cache: { [number]: Sound } = {}

local function soundFor(id: number, volume: number): Sound?
	if id <= 0 then
		return nil
	end
	local sound = cache[id]
	if not sound then
		local created = Instance.new("Sound")
		created.Name = "Sfx" .. id
		created.SoundId = "rbxassetid://" .. id
		created.Parent = SoundService
		cache[id] = created
		sound = created
	end
	sound.Volume = volume
	return sound
end

function SoundFx.play(name: string, plushId: string?)
	local event = Config.Sounds.Events[name]
	if event then
		local sound = soundFor(event.id, event.volume)
		if sound then
			SoundService:PlayLocalSound(sound)
		end
	end
	if plushId then
		local voiceId = Config.Sounds.Voices[plushId]
		local voice = if voiceId then soundFor(voiceId, 0.7) else nil
		if voice then
			-- Голос чуть позже звука события, чтобы они не слились.
			task.delay(0.25, function()
				SoundService:PlayLocalSound(voice)
			end)
		end
	end
end

function SoundFx.start()
	local remotes = ReplicatedStorage:WaitForChild("Remotes")
	local remote = remotes:WaitForChild("Sfx") :: RemoteEvent
	remote.OnClientEvent:Connect(function(name: any, plushId: any)
		if typeof(name) == "string" then
			SoundFx.play(name, if typeof(plushId) == "string" then plushId else nil)
		end
	end)
end

return SoundFx
