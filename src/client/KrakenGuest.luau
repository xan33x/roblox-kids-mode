--!strict
-- Чужая награда за Кракена: пока победитель смотрит свою сцену, все вокруг видят, как его яйцо вылетает
-- из люка, падает ему в руки, трескается и из него вылупляется монстр. Та же сцена client/KrakenPrize,
-- только без камеры, звука и надписей: иксы и деньги у каждого свои, их видит он один. Что внутри и
-- чья это очередь, решил сервер (Systems/Kraken, событие KrakenEgg).

local RunService = game:GetService("RunService")

local Kraken = require(script.Parent.Controllers.Kraken)
local KrakenPrize = require(script.Parent.KrakenPrize)
local Poses = require(script.Parent.Controllers.Poses)
local Types = require(game:GetService("ReplicatedStorage").Shared.Types)

local KrakenGuest = {}

-- Столько же победитель смотрит на побеждённого Кракена до яйца (Controllers/KrakenFight, finale).
KrakenGuest.Before = 0.7 + 2.4
local LINGER = 3 -- монстр ждёт, пока победитель досмотрит и возьмёт его в руки

local function nothing() end

-- alive — победитель ещё смотрит награду: досмотрел — монстр уже у него в руках (Systems/Carry).
function KrakenGuest.show(
	character: Model,
	owner: Player?,
	prize: Types.KrakenPrize,
	alive: () -> boolean
)
	local root, head =
		character:FindFirstChild("HumanoidRootPart"), character:FindFirstChild("Head")
	if not (root and root:IsA("BasePart") and head and head:IsA("BasePart")) then
		return
	end
	local props: { Instance } = {}
	local view: ((number) -> ())? = nil
	local frames = RunService.RenderStepped:Connect(function(dt: number)
		local frame = view
		if frame and root.Parent and head.Parent then
			frame(dt)
		end
	end)
	local function here(): boolean
		return alive() and root.Parent ~= nil and head.Parent ~= nil
	end
	KrakenPrize.play({
		guest = true,
		root = root,
		head = head,
		prize = prize,
		level = 1,
		count = { add = nothing, combo = nothing, final = nothing, gift = nothing, hide = nothing },
		card = {
			bottom = Instance.new("TextLabel"),
			show = nothing,
			hide = nothing,
			room = nothing :: any,
		},
		alive = here,
		out = function()
			return Kraken.out
		end,
		look = nothing,
		view = function(frame)
			view = frame
		end,
		skip = nothing,
		keep = function(inst)
			table.insert(props, inst)
		end,
		splash = function(at, scale)
			Kraken.splash(at, scale)
		end,
		pose = function(name)
			if owner then
				Poses.acts[owner] = name
			end
		end,
		play = nothing,
	})
	local from = os.clock()
	while here() and os.clock() - from < LINGER do
		task.wait()
	end
	frames:Disconnect()
	if owner then
		Poses.acts[owner] = nil
	end
	for _, inst in props do
		inst:Destroy()
	end
end

return KrakenGuest
