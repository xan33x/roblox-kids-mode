--!strict
-- «Подарко-шторм»: новогодняя версия Плюш-шторма (даты — Config.Event.GiftStorm).
-- Во время шторма в зонах, кроме диких плюшей, появляются коробки-подарки. Коробку
-- подбирают и несут как дикого плюша, из рук её не украсть, а на базе она сразу
-- открывается: монеты или плюш на свободную полку. Подарки достаются только за игру,
-- купить их нельзя, а шансы висят на табличке в лобби.
--
-- Модуль сам не меняет состояние игроков: это делает PlushGame через hooks.tryCarry
-- (поднять коробку) и через GiftStorm.roll (что внутри) при доставке.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Config = require(ReplicatedStorage.Shared.Config)
local Types = require(ReplicatedStorage.Shared.Types)
local World = require(script.Parent.World)

local create = World.create
local settings = Config.Event.GiftStorm

local BOX_SIZE = 2.2
local BOX_COLOR = Color3.fromRGB(230, 60, 70)
local RIBBON_COLOR = Color3.fromRGB(255, 215, 90)

export type Reward = {
	kind: string, -- "coins" | "plush"
	coins: number, -- для "coins"
	plushId: string?, -- для "plush"
	shelvesFull: boolean, -- выпал плюш, но полки заняты: вместо него монеты
}

export type Hooks = {
	folder: Folder,
	zones: { Types.ZoneInfo },
	isStormActive: () -> boolean,
	-- Игрок держит кнопку «Подобрать» у коробки. true — коробка теперь у него в руках.
	tryCarry: (player: Player, box: Part, zone: Types.ZoneInfo) -> boolean,
}

local GiftStorm = {}

-- Даты сезона ---------------------------------------------------------------

local function monthDay(text: string): number
	local month, day = string.match(text, "^(%d+)-(%d+)$")
	local m, d = tonumber(month), tonumber(day)
	assert(
		m and d,
		"Config.Event.GiftStorm: дата должна быть в виде ММ-ДД, а не "
			.. text
	)
	return m * 100 + d
end

local FROM = monthDay(settings.From)
local TO = monthDay(settings.To)

-- Идёт ли новогодний сезон. Окно может переходить через Новый год (20.12–10.01).
-- В Studio сезон включён всегда, чтобы Подарко-шторм можно было проверить.
function GiftStorm.isSeason(): boolean
	if RunService:IsStudio() and settings.StudioAlways then
		return true
	end
	local now = os.date("!*t")
	local today = now.month * 100 + now.day
	if FROM <= TO then
		return today >= FROM and today <= TO
	end
	return today >= FROM or today <= TO
end

-- Содержимое коробки -----------------------------------------------------------

local totalWeight = 0
for _, content in settings.Contents do
	totalWeight += content.weight
end

local function rollCoins(): number
	return math.random(settings.Coins.Min, settings.Coins.Max)
end

-- Что лежит в коробке. hasFreeSlot = false — полки заняты, и плюш заменяется монетами.
function GiftStorm.roll(hasFreeSlot: boolean): Reward
	local roll = math.random() * totalWeight
	local chosen = settings.Contents[#settings.Contents]
	for _, content in settings.Contents do
		roll -= content.weight
		if roll <= 0 then
			chosen = content
			break
		end
	end
	local rarity = chosen.rarity
	if chosen.kind == "plush" and rarity then
		if not hasFreeSlot then
			return { kind = "coins", coins = rollCoins(), plushId = nil, shelvesFull = true }
		end
		local list = Config.PlushesByRarity[rarity]
		return {
			kind = "plush",
			coins = 0,
			plushId = list[math.random(#list)].id,
			shelvesFull = false,
		}
	end
	return { kind = "coins", coins = rollCoins(), plushId = nil, shelvesFull = false }
end

-- Шансы в процентах для таблички: {{text, percent}} в порядке из Config.
function GiftStorm.odds(): { { text: string, percent: number } }
	local list = {}
	for _, content in settings.Contents do
		local rarity = content.rarity
		local text = if content.kind == "plush" and rarity
			then string.lower(Config.Rarities[rarity].name) .. " плюш"
			else string.format("%d–%d монет", settings.Coins.Min, settings.Coins.Max)
		table.insert(list, { text = text, percent = content.weight / totalWeight * 100 })
	end
	return list
end

-- Поза турнира «Замри-Повтори»: во время Подарко-шторма «Подарок» выпадает чаще.
function GiftStorm.pickFreezePose(): string
	local total = 0
	for _, pose in Config.Poses do
		total += if pose.id == "gift" then settings.GiftPoseWeight else 1
	end
	local roll = math.random() * total
	for _, pose in Config.Poses do
		roll -= if pose.id == "gift" then settings.GiftPoseWeight else 1
		if roll <= 0 then
			return pose.id
		end
	end
	return Config.Poses[#Config.Poses].id
end

-- Коробки в зонах ----------------------------------------------------------------

local function makeBox(): Part
	local box: Part = create("Part", {
		Name = "GiftBox",
		Size = Vector3.new(BOX_SIZE, BOX_SIZE, BOX_SIZE),
		Color = BOX_COLOR,
		Material = Enum.Material.SmoothPlastic,
		Anchored = true,
		CanCollide = false,
		Massless = true,
	})
	-- Две ленты крест-накрест. Weld с явным C0, а не WeldConstraint: коробку ставят
	-- в зону уже после создания лент и вне Workspace, и WeldConstraint запомнил бы
	-- смещение от начала координат — ленты остались бы висеть там.
	for _, size in
		{
			Vector3.new(BOX_SIZE + 0.08, BOX_SIZE + 0.08, 0.4),
			Vector3.new(0.4, BOX_SIZE + 0.08, BOX_SIZE + 0.08),
		}
	do
		local ribbon: Part = create("Part", {
			Name = "Ribbon",
			Size = size,
			Color = RIBBON_COLOR,
			Material = Enum.Material.SmoothPlastic,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
			Massless = true,
			CFrame = box.CFrame,
			Parent = box,
		})
		create("Weld", { Part0 = box, Part1 = ribbon, C0 = CFrame.identity, Parent = ribbon })
	end
	World.label(box, "🎁 Подарок", 2.6, RIBBON_COLOR)
	return box
end

local boxCount: { [number]: number } = {}

local function spawnBox(zone: Types.ZoneInfo, hooks: Hooks)
	local box = makeBox()
	local half = zone.size / 2
	local position = Vector3.new(
		zone.center.X + (math.random() * 2 - 1) * (half.X - 4),
		zone.center.Y + half.Y + BOX_SIZE / 2,
		zone.center.Z + (math.random() * 2 - 1) * (half.Z - 4)
	)
	box.CFrame = CFrame.new(position) * CFrame.Angles(0, math.random() * 2 * math.pi, 0)
	local prompt: ProximityPrompt = create("ProximityPrompt", {
		ActionText = "Подобрать",
		ObjectText = "Подарок",
		HoldDuration = Config.Prompts.PickupHoldSeconds,
		MaxActivationDistance = 8,
		RequiresLineOfSight = false,
		Parent = box,
	})
	box.Parent = hooks.folder
	boxCount[zone.index] += 1

	-- Коробка уходит из зоны один раз: её подобрали или она простояла слишком долго.
	local gone = false
	local function leaveZone(): boolean
		if gone then
			return false
		end
		gone = true
		boxCount[zone.index] -= 1
		return true
	end

	prompt.Triggered:Connect(function(player: Player)
		if gone then
			return
		end
		if hooks.tryCarry(player, box, zone) then
			leaveZone()
			prompt:Destroy()
		end
	end)
	task.delay(settings.BoxLifetimeSeconds, function()
		if leaveZone() then
			box:Destroy()
		end
	end)
end

-- Табличка с шансами в лобби --------------------------------------------------------

local function dateText(text: string): string
	local month, day = string.match(text, "^(%d+)-(%d+)$")
	return string.format("%s.%s", day or "?", month or "?")
end

local function buildSign(): Part
	local board: Part = create("Part", {
		Name = "GiftOddsSign",
		Anchored = true,
		Size = Vector3.new(12, 7.5, 0.5),
		-- За точкой появления: игрок видит табличку, когда идёт к базам.
		CFrame = CFrame.new(0, 4.25, -37),
		Color = Color3.fromRGB(60, 35, 90),
		Material = Enum.Material.SmoothPlastic,
		TopSurface = Enum.SurfaceType.Smooth,
		BottomSurface = Enum.SurfaceType.Smooth,
	})
	local gui = create("SurfaceGui", {
		Face = Enum.NormalId.Back, -- сторона, повёрнутая к базам и к точке появления
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = 40,
		Parent = board,
	})
	local lines = {
		"🎁 ПОДАРКО-ШТОРМ",
		string.format(
			"%s – %s, во время шторма",
			dateText(settings.From),
			dateText(settings.To)
		),
		"Неси подарок на базу. Что внутри:",
	}
	for _, item in GiftStorm.odds() do
		table.insert(lines, string.format("%d%% — %s", math.floor(item.percent + 0.5), item.text))
	end
	table.insert(lines, "Полки заняты — вместо плюша монеты")
	table.insert(lines, "Подарки только за игру, их нельзя купить")
	create("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = table.concat(lines, "\n"),
		TextScaled = true,
		Font = Enum.Font.GothamBold,
		TextColor3 = Color3.new(1, 1, 1),
		Parent = gui,
	})
	return board
end

-- Запуск --------------------------------------------------------------------------

function GiftStorm.start(hooks: Hooks)
	for _, zone in hooks.zones do
		boxCount[zone.index] = 0
	end
	local sign = buildSign()
	while true do
		local season = GiftStorm.isSeason()
		-- Табличка висит только в сезон, чтобы вне его не обещать подарков.
		sign.Parent = if season then hooks.folder else nil
		if season and hooks.isStormActive() then
			for _, zone in hooks.zones do
				if boxCount[zone.index] < settings.MaxBoxesPerZone then
					spawnBox(zone, hooks)
				end
			end
		end
		task.wait(settings.BoxSpawnInterval)
	end
end

return GiftStorm
