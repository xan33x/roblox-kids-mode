--!strict
-- Мировая таблица лидеров справа от пирса: место, фото, имя и сколько денег в секунду приносит
-- аквариум. Внизу — место самого игрока. Строки считает сервер (Systems/Leaderboard): атрибут
-- Leaderboard у workspace и TopPlace у игрока. Экран — деталь BoardScreen (Game/Waterfront).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Config = require(ReplicatedStorage.Shared.Config)
local Format = require(ReplicatedStorage.Shared.Format)
local Ui = require(script.Parent.Parent.Ui)

local Leaderboard = {}

local L = Config.Leaderboard
local SCALE = 50 -- точек на студ: экран 15,6 × 12 — это 780 × 600
local WIDE = 780
local TOP, STEP, HIGH = 56, 48, 44 -- где первая строка, шаг и высота строки

local function rgb(r: number, g: number, b: number): Color3
	return Color3.fromRGB(r, g, b)
end

local INK = rgb(8, 24, 54)
local DARK, LIGHT = rgb(20, 58, 108), rgb(27, 72, 128)
local MONEY = rgb(120, 255, 120)
local MEDALS = {
	{ row = rgb(196, 132, 22), disc = rgb(255, 208, 60) },
	{ row = rgb(104, 124, 150), disc = rgb(222, 232, 244) },
	{ row = rgb(146, 84, 46), disc = rgb(240, 160, 96) },
}

type Row = {
	frame: Frame,
	place: TextLabel,
	disc: Frame,
	face: ImageLabel,
	name: TextLabel,
	score: TextLabel,
	color: Color3,
	id: number,
	value: number,
}

local function buildRow(parent: Instance, y: number, color: Color3, disc: Color3): Row
	local frame: Frame = Ui.new("Frame", {
		Position = UDim2.fromOffset(12, y),
		Size = UDim2.fromOffset(WIDE - 24, HIGH),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		Parent = parent,
	})
	Ui.corner(frame, 10)
	local medal: Frame = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 7, 0.5, 0),
		Size = UDim2.fromOffset(50, 34),
		BackgroundColor3 = disc,
		BorderSizePixel = 0,
		Parent = frame,
	})
	Ui.corner(medal, 17)
	local place = Ui.label({
		Size = UDim2.fromScale(1, 1),
		Outline = 3,
		Parent = medal,
	})
	local face: ImageLabel = Ui.new("ImageLabel", {
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 66, 0.5, 0),
		Size = UDim2.fromOffset(40, 40),
		BackgroundColor3 = rgb(120, 206, 255),
		Parent = frame,
	})
	Ui.corner(face, 20)
	Ui.border(face, Ui.WHITE, 2)
	local name = Ui.label({
		AnchorPoint = Vector2.new(0, 0.5),
		Position = UDim2.new(0, 120, 0.5, 0),
		Size = UDim2.fromOffset(390, 32),
		TextXAlignment = Enum.TextXAlignment.Left,
		Outline = 3,
		Parent = frame,
	})
	local score = Ui.label({
		AnchorPoint = Vector2.new(1, 0.5),
		Position = UDim2.new(1, -14, 0.5, 0),
		Size = UDim2.fromOffset(216, 34),
		TextXAlignment = Enum.TextXAlignment.Right,
		TextColor3 = MONEY,
		Outline = 3,
		Parent = frame,
	})
	return {
		frame = frame,
		place = place,
		disc = medal,
		face = face,
		name = name,
		score = score,
		color = color,
		id = 0,
		value = 0,
	}
end

local function portrait(id: number): string
	return if id > 0 then "rbxthumb://type=AvatarHeadShot&id=" .. id .. "&w=150&h=150" else ""
end

-- Новый хозяин строки или доход вырос: строка коротко светлеет.
local function fill(row: Row, id: number, name: string, value: number)
	local changed = row.id ~= id or value > row.value
	if row.id ~= id then
		row.face.Image = portrait(id)
	end
	row.name.Text = name
	row.score.Text = "$" .. Format.big(value) .. "/s"
	if changed and row.id ~= 0 then
		row.frame.BackgroundColor3 = row.color:Lerp(Ui.WHITE, 0.55)
		TweenService:Create(row.frame, TweenInfo.new(0.8), { BackgroundColor3 = row.color }):Play()
	end
	row.id, row.value = id, value
end

function Leaderboard.start()
	local player = Players.LocalPlayer
	local model =
		workspace:WaitForChild("Harbor"):WaitForChild("Waterfront"):WaitForChild("Leaderboard", 60)
	local screen = if model then model:WaitForChild("BoardScreen", 60) else nil
	if not screen then
		return
	end
	local gui = Ui.new("SurfaceGui", {
		Name = "LeaderboardScreen",
		Adornee = screen,
		Face = Enum.NormalId.Front,
		SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud,
		PixelsPerStud = SCALE,
		LightInfluence = 0,
		Brightness = 1,
		MaxDistance = 260,
		ResetOnSpawn = false,
		Parent = player:WaitForChild("PlayerGui"),
	})
	local back: Frame = Ui.new("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundColor3 = Ui.WHITE,
		BorderSizePixel = 0,
		Parent = gui,
	})
	Ui.new("UIGradient", {
		Rotation = 90,
		Color = ColorSequence.new(rgb(16, 56, 112), INK),
		Parent = back,
	})
	Ui.label({
		Position = UDim2.fromOffset(20, 10),
		Size = UDim2.fromOffset(560, 36),
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = "TOP AQUARIUMS IN THE WORLD",
		TextColor3 = Ui.ACCENT,
		Outline = 3,
		Parent = back,
	})
	local dot: Frame = Ui.new("Frame", {
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromOffset(676, 28),
		Size = UDim2.fromOffset(16, 16),
		BackgroundColor3 = rgb(255, 60, 60),
		BorderSizePixel = 0,
		Parent = back,
	})
	Ui.corner(dot, 8)
	Ui.label({
		Position = UDim2.fromOffset(692, 13),
		Size = UDim2.fromOffset(72, 30),
		Text = "LIVE",
		Outline = 3,
		Parent = back,
	})
	TweenService:Create(
		dot,
		TweenInfo.new(0.9, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut, -1, true),
		{ BackgroundTransparency = 0.75 }
	):Play()

	local rows: { Row } = {}
	for i = 1, L.Rows do
		local medal = MEDALS[i]
		local color = if medal then medal.row elseif i % 2 == 0 then DARK else LIGHT
		local row = buildRow(
			back,
			TOP + (i - 1) * STEP,
			color,
			if medal then medal.disc else rgb(70, 120, 180)
		)
		row.place.Text = tostring(i)
		row.frame.Visible = false
		rows[i] = row
	end
	local empty = Ui.label({
		AnchorPoint = Vector2.new(0.5, 0.5),
		Position = UDim2.fromScale(0.5, 0.5),
		Size = UDim2.fromOffset(640, 44),
		Text = "PUT A FISH IN YOUR AQUARIUM!",
		Outline = 4,
		Parent = back,
	})
	-- Свой результат виден всегда, даже если до первой десятки далеко.
	local mine = buildRow(back, TOP + L.Rows * STEP + 6, rgb(28, 132, 70), rgb(90, 220, 130))
	mine.name.Text = "YOU"
	mine.face.Image = portrait(player.UserId)

	local function refresh()
		local raw = workspace:GetAttribute("Leaderboard")
		local ok, list = pcall(function()
			return HttpService:JSONDecode(if typeof(raw) == "string" then raw else "[]")
		end)
		if not ok or typeof(list) ~= "table" then
			return
		end
		for i, row in rows do
			local one = (list :: any)[i]
			row.frame.Visible = one ~= nil
			if one then
				fill(row, one.id, one.name, one.value)
			else
				row.id = 0
			end
		end
		empty.Visible = #(list :: any) == 0
	end
	local function own()
		local place, income = player:GetAttribute("TopPlace"), player:GetAttribute("Income")
		mine.place.Text = if typeof(place) == "number" and place > 0
			then tostring(place)
			else L.Depth .. "+"
		mine.score.Text = "$"
			.. Format.big(if typeof(income) == "number" then income else 0)
			.. "/s"
	end
	workspace:GetAttributeChangedSignal("Leaderboard"):Connect(refresh)
	player:GetAttributeChangedSignal("TopPlace"):Connect(own)
	player:GetAttributeChangedSignal("Income"):Connect(own)
	refresh()
	own()
end

return Leaderboard
