# Контекст проекта

Проект — игра для Roblox **Cast For Sea Monsters**: рыбалка на морских монстров в жанре симулятора быстрого прогресса. Аудитория — дети и подростки, которые смотрят TikTok и Reels. Над ней работают двое, каждый в своей сессии Claude Code; репозиторий — общий источник правды.

Прежний проект «Плюш-Похитители» закрыт 21.12.2026 (ветка `archive/plush-thieves`). Его не трогаем.

## Язык

Документы, ответы и коммит-сообщения — на русском, если участник не попросил иначе. Текст внутри игры — на английском: Roblox сам переводит интерфейс на другие языки.

## Где что лежит

- `ideas/cast-for-sea-monsters-gdd.md` — дизайн-документ: механики, числа, план MVP. Решения по открытым вопросам — раздел 11. Прочитай перед любой работой над игрой.
- `obsidian/Cast For Sea Monsters/` — схема игры для Obsidian. Источник правды — дизайн-документ; при изменении решений обновляй и схему.
- `research/progression_simulators_analysis.md` — исследование рынка, на котором держится дизайн. `research/training_references.md` — разбор заброса и прокачки в двух играх-образцах и варианты для нас.
- Код — в `src/`, на Luau, проект Rojo (`default.project.json`). Все файлы начинаются с `--!strict`. Серверные системы — модули в `src/server/Systems` (загрузчик вызывает `init()`, затем `start()`), их модули — в `src/server/Game`; клиентские контроллеры — в `src/client/Controllers`; настройки, типы и общие модули — в `src/shared`.
- День и ночь — `src/client/Controllers/DayNight.luau`, подводный мир погружения — `src/client/DiveScene.luau`. Катсцена заброса — `src/client/Controllers/Cast.luau`: стойки рыбака `CastPose`, удочка из-за спины, кубики из кармана и замедление до тапа `PocketDice`, сами кубики `DiceScene`, подъём сквозь биомы `ClimbScene`, подарки ×2 по пути вниз и вверх `GiftCatch` (модели `art/voxel/gift.py`), пирс и вылупление `HaulScene`, интрига перед раскрытием яйца `Suspense` (общая с яйцом Кракена), комета, хлыст и столб света `CastFx`. Сценка у яйца, и своего, и Кракена: движения рыбака `HatchAct` (отскок, разбег со своей камерой, прыжок), стойки и пружины `HatchPose`, хват рыбы двумя руками `src/shared/FishHold.luau` (профили брюха `FishBelly.luau` пишет `art/voxel/belly.py`), щепки, песок и трава из-под ног `GroundFx` (листы — `art/harbor/ground.py`). Полоса заброса `CastMeter`, эффекты шести её зон `BandFx`, вход в воду и погружение одним кадром `DiveRide` (ущелье заранее ставит `DiveScene.raise`), полоска прохождения биома `BiomeBar` (рисунки `art/ui/biomebar.py`), секции биомов `DiveMoods` и переходы между ними `DiveGate` (модели секций — `art/harbor/depths.py`). Первые два биома погружения: осьминог на скелете `DiveActors` (набор `SeaRig`, мимика `SeaFace`, модель `art/harbor/octopus.py`; остальные новые жители, `reeflife.py`, пока выключены), находки на уступах `DiveFinds` (`finds.py`), места с яйцом `nests.py`, стены и уступы `reefs.py`, их камень — варианты материалов из `searock.py`. Мягкие спрайты частиц `Sprites` (`art/ui/water.py`), мелочи экрана `ScreenBits`. Раскладки экрана для телефона, планшета, компьютера и консоли — `LAYOUTS` в `src/client/Ui.luau`. Скалы лагуны из моделей ставит `src/server/Game/Crags.luau` (там же гнездо), водопады — `src/server/Game/Falls.luau`, стволы пальм, сквозь которые не пройти, — `src/server/Game/Palms.luau`, прибой — `src/client/Controllers/Surf.luau`, крабы и их следы — `src/client/Controllers/Crab.luau`, удочка и гарпун за спиной — `src/client/BackGear.luau`. Море у пирса: дно `src/server/Game/Reef.luau`, провал «Голубая дыра» и течение — `src/client/Controllers/Depths.luau`, густота воды и камера у самого берега — `src/client/Controllers/SeaView.luau`, край моря с минами — `src/client/Controllers/SeaEdge.luau`, далёкий риф прячет `src/client/Controllers/ReefView.luau`.
- Кракен: под стеклом — `src/client/Controllers/Kraken.luau` (вода и закрытие люка `KrakenWater`, сам люк `src/server/Game/KrakenGate.luau`, его модели `art/harbor/rim.py`, тело `KrakenBody`, трещины `KrakenCracks`); бой — `src/server/Systems/Kraken.luau`, правила `src/shared/KrakenFight.luau`, экран `src/client/Controllers/KrakenFight.luau` (ружьё `Harpoon`, стойка с ним `GunPose`, атаки и увороты `KrakenActs`, искры, волны и взрывы `KrakenFx`, гроза `KrakenStorm`, голова с мимикой `KrakenHead`, разбитая земля и бугры `Rubble`, путь щупалец под землёй `KrakenSnare`, прыжок и удар `KrakenStrike`, яйцо и награда `KrakenPrize`, чужое яйцо для зрителей `KrakenGuest`, кнопка ATTACK и стрелка `KrakenCall`).
- Пять патронов ружья: модели и патронташ `src/client/KrakenShells.luau`, сцена заряжания `KrakenLoad`, удары `KrakenAmmo`, огненный взрыв `KrakenBlast` (листы кадров — `art/harbor/blast.py`), лёд `KrakenFrost`, луч со станции `KrakenOrbit`, звуки `KrakenSound`. Какой патрон выпал — `src/shared/KrakenFight.luau`. Модели — `art/harbor/shells.py` (ружьё и патроны), `orbit.py` (лёд, подпалина), `station.py` (станция SF-67), `sheets.py` (три общих листа её обшивки), `globe.py` (планета из снимков NASA).
- Спасательная станция с площадкой — `src/server/Game/HeliStation.luau`, полёт вертолёта — `src/client/Controllers/Helicopter.luau`; модели — `art/harbor/helistation.py`, `heli.py`, бугры от щупалец — `burrow.py`.
- Мировая таблица лидеров: счёт и связь серверов — `src/server/Systems/Leaderboard.luau`, экран — `src/client/Controllers/Leaderboard.luau`, стенд ставит `Waterfront.luau`, модель — `art/harbor/leaderboard.py`. Биомы, их части и глубины — `docs/biomes.md`.
- Небо над бухтой: самолёт с баннером игры и дирижабль пролетают по очереди раз в полторы минуты — `src/server/Game/SeaProps.luau` (путь, скорость, размер), двигает `src/client/Controllers/SeaProps.luau`. Модели — `art/harbor/aircraft.py`, баннер — `banner.py`, рисованные персонажи на нём — `duo2d.py`, фото с шести сторон — `sixviews.py`.
- Птицы: поведение, полёт и посадка — `src/client/Controllers/Gulls.luau`, скелет, взмах и позы — `src/client/Bird.luau`, препятствия (постройки, скалы, вертолёт, Кракен) — `src/client/BirdSky.luau`. Места посадки ставит сервер: `Kit.perch` в `src/server/Game`. Новая постройка — добавь на неё место там же. Модели — `art/harbor/birds.py`, позы — `bird_poses.py`.
- Голос Кракена — `src/client/KrakenVoice.luau`, гроза перед ним — `src/client/KrakenStorm.luau`. Щиты и мины на дне — `art/harbor/mines.py`.
- Свои звуки люка и заброса — `src/client/EpicSound.luau`: если запись игре не дали, берёт похожие из библиотеки Roblox.
- Рыбы из кубиков: сборка — `art/voxel`, шоу вокруг рыбы — `src/client/VoxFx.luau`, у какой рыбы какое — `src/client/VoxShows.luau`, тело и мутации — `src/shared/FishModel.luau`. Новой рыбе нужны модель, строка в `VoxShows`, портрет (`art/ui/portraits.py`) и профиль брюха (`art/voxel/belly.py`).
- Тренировка: правила и места — `src/server/Systems/Training.luau`, табло, кружок и табличка следующего места — `src/client/Controllers/TrainingUi.luau`, числа над водой — `TrainNumbers`, шкала уровня — `LevelBar`, удочка — `TrainRod`. Игрок видит мелкие уровни (`Fishing.rank`), в сохранении крупные.
- Числа баланса, зоны, редкости, рыбы и раскладка гавани — `src/shared/Config.luau`. Мир строит `src/server/Game/World.luau`, гавань и аквариумы игроков — `src/server/Systems/Harbor.luau`.
- `art/` — модели и рендеры. Рыбы: `art/fish/<вид>/` (скрипт Blender `build.py`, модель, рендеры), 142 вида, из них 15 — монстры Кракена. Гавань, вёдра, предметы и удочки — `art/harbor/`. Картинки интерфейса и портреты рыб — `art/ui/`.
- `docs/zadachi.md` — задачи между участниками и сессиями.
- `docs/plan-realizm.md` — план перехода гавани к реалистичной 3D-графике: правило подмены набросков моделями (`src/shared/Models`), бюджеты треугольников и текстур, порядок задач 26–33.
- Инструменты и их версии — в `rokit.toml`, проверки — `scripts/check.sh`, CI — `.github/workflows/ci.yml`.

## Как Claude работает со Studio

- Участники дают идеи, а Claude сам пишет код, запускает проверки и игру, тестирует и пушит. От участника просим только то, что может сделать лишь он: войти в аккаунт, нажать «Разрешить», оценить, весело ли.
- `.mcp.json` подключает встроенный MCP-сервер Roblox Studio (`Roblox_Studio`; путь указан для macOS, на Windows — `cmd.exe /c %LOCALAPPDATA%\Roblox\mcp.bat`). В Studio его нужно один раз включить: **Assistant → … → Manage MCP Servers → Enable Studio as MCP server**.
- Порядок работы с изменением: запустить Rojo (`rojo serve`) и подключить к нему Studio; затем `scripts/check.sh`; затем через MCP `start_stop_play` → `get_console_output` / `screen_capture` / `character_navigation` проверить, что фича работает в игре; затем остановить игру, закоммитить и запушить.
- Через MCP код в Studio не правим: источник правды — файлы в `src/`, Rojo переносит их в Studio. MCP используем для запуска, проверки, скриншотов и расстановки объектов на карте.

## Скилы и коннекторы

Подключены у владельца проекта. У партнёра набор может отличаться: если нужного нет, работаем без него.

- **Новая механика или большая переделка** — `superpowers:brainstorming` (договориться о дизайне), затем `superpowers:writing-plans`. Перед словом «готово» — `superpowers:verification-before-completion`; ошибки разбираем через `superpowers:systematic-debugging`.
- **Проверка кода** — `engineering:code-review`, план тестов — `engineering:testing-strategy`.
- **3D-модели рыб и предметов** — Blender на компьютере участника (скрипты в `art/`); скилы Meshy для черновых моделей, если нужно быстро.
- **Схема игры и заметки** — скилы Obsidian (`obsidian:obsidian-markdown`, `obsidian:json-canvas`); хранилище в `obsidian/`.
- **Интерфейс игры** — скил `stud-ui-clean-roblox`, лежит в проекте: `.claude/skills/stud-ui-clean-roblox/`. Это главный ориентир для любого экрана, кнопки, окна и значка: сначала прочитай `SKILL.md`, возьми ближайший пример из `examples/`, в конце пройди `references/checklist.md`. Решение владельца от 23.12.2026. Где скил расходится с правилами проекта, важнее правила:
  - шаблоны ящиков и наборов со случайным содержимым за Robux не берём;
  - берём стиль и детали, а не чужой бренд: рыбы, портреты и названия только наши;
  - на телефоне текст не мельче 12 пикселей, кнопки крупные, мигание не чаще трёх раз в секунду.
- **Удобство интерфейса и тексты для детей** — `design:design-critique`, `design:ux-copy`, `design:accessibility-review` (контраст, размер кнопок, читаемость с 7 лет).
- **Макеты интерфейса** — коннектор Figma (`figma:figma-use`, `figma:figma-generate-design`).
- **Промо для TikTok и Reels**: короткие ролики, обложки, превью игры — `codesign:launch-video`, `codesign:create`, `codesign:video-thumbnail-template` или коннектор Canva.
- **Звуки и озвучка** — коннектор ElevenLabs, если включён в чате: только оригинальные звуки, без чужих треков и голосов.
- **Документация Roblox API** — коннектор Context7, перед кодом с незнакомым API.
- **Исследования трендов** — `deep-research`.

## Правила проекта

- Перед работой делай `git pull`, после — коммит и пуш в `main`, чтобы второй участник видел изменения.
- После каждого `git pull` открой `docs/zadachi.md`: открытые задачи бери в работу, сделанные переноси в «Сделано» с итогом и хешем коммита. Номер новой задачи — следующий после самого большого в файле.
- Перед пушем кода запусти `scripts/check.sh` и пушь только при успешных проверках. В облачной сессии Claude Selene не может скачать описание API Roblox (сертификат прокси), поэтому там запускай `SKIP_SELENE=1 scripts/check.sh`; Selene всё равно проверит GitHub Actions. Если Rokit там не ставит инструменты, скачай бинарники версий из `rokit.toml` со страниц релизов на github.com.
- Сервер решает всё: клиент шлёт только «нажал / отпустил» и момент тапа. Дальность, рыба, деньги, удача и награды считаются и проверяются только на сервере.
- Звуки берём из бесплатной библиотеки Roblox: они работают и в «Тест ПП», и в закрытой игре. Загрузил свой — сразу открой к нему доступ второй игре и запиши номер в `art/README.md` (задача 72).
- Не продаём за Robux ничего, что выдаёт случайную вещь (лутбоксы, сундуки). Бусты удачи — только с показом шансов до покупки (раздел 11 дизайн-документа).
- Только оригинальные персонажи, рыбы, звуки и танцы. Не используй чужие мемные IP и не делай похожих имён и силуэтов.
- Механики не должны зависеть от текстового чата: у детей до 9 лет он выключен. Подсказки — стрелками, значками и звуками.
- Телефон в приоритете: крупные кнопки, игра проходима одним пальцем, следим за частотой кадров.
- Цифры и факты о рынке датированы декабрём 2026 года; перед важными решениями проверяй, что они ещё актуальны.
