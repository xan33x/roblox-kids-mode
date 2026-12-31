# Модели гавани

175 моделей для пирса, аквариума, берега, холмов и моря. Каждая — одна сетка с одной развёрткой: цвет, нормали, шероховатость, металл. Скрипты собирают их с нуля в Blender 5.2.

| Скрипт | Модели |
| --- | --- |
| `pier.py` | `pier_deck` (настил 12×10), `pier_pile` (свая), `pier_rail` (перила 10), `pier_lamp` (фонарь), `bollard` (кнехт с канатом) |
| `aquarium.py` | `aquarium_base`, `aquarium_column`, `aquarium_rim`, `aquarium_door`, `coral_branch`, `coral_brain`, `coral_tube`, `rock`, `kelp` |
| `scenery.py` | `palm`, `buoy`, `fence` (секция 8) |
| `dive.py` | подводный мир погружения: `dive_*`, категория `dive`; ставит `client/DiveScene.luau`. Вид без игры — `dive_preview.py` |
| `searock.py`, `reefkit.py`, `reefs.py` | первые два биома: листы камня и дна (сшиты, 2048 точек на 20 студов), набор мелочи, стены и уступы `dive_cliff/shelf/spur/perch_pier/reef`. Сетки `Rock`, `Turf`, `Sand` своей картинки не имеют: при загрузке им ставят `Material = Rock` и вариант `SeaRockPier`, `SeaTurfPier`, `SeaRockReef`, `SeaTurfReef`, `SeaSand` (`default.project.json`) |
| `nests.py` | шесть мест с яйцом для первых двух биомов: замок, цветок, золотой сундук, актиния, коралловая роза, неоновый моллюск |
| `finds.py` | находки на уступах `find_*`: телефон, рюкзак с крабиком, робот и другие; двигает `client/DiveFinds.luau` |
| `critter.py`, `octopus.py`, `reeflife.py` | жители первых двух биомов на скелете `sea_*`; позы и пути — `client/DiveActors.luau`, мимика — `client/SeaFace.luau`. Глаз из деталей на костях (`live_eye`): радужка, зрачок, блики, два века, бровь. В игре пока только осьминог |
| `night.py` | фонарики ночи: `night_*`, категория `night`; ставит `client/Controllers/DayNight.luau` |
| `nature.py` | растения, камни, водопад, облака, дорожки, обод люка Кракена, бортик пирса: `nature_*`, категория `nature`; расставляет `Game/Nature.luau` |
| `creatures.py` | чайка и пеликан: тело, крыло из двух частей, сидящая птица; вертолёт, гидроплан с флажками, дирижабль-рыба |
| `boats.py` | яхта, пиратский корабль, гидроцикл, плот |
| `kraken.py` | щупальце со скелетом `Arm1…Arm12`, голова под стеклом, глаз, веко; общая кожа `kraken_skin` |
| `kraken_titan.py` | голова Кракена для боя на 43 костях: лицо (текстура 4096), тело и детали (по 2048). `LOOK=папка` — быстрый предпросмотр кожи без запекания |
| `aquarium_decor.py` | замок, корабль, водолазный колокол, сундук, амфоры, моллюск, актинии, вода со скелетом `Wave1…35`, песок, картинки `textures/` |
| `training_spots.py` | пруды `pond_1…4` и разломы `rift_1…4` для тренировки, без текстур |
| `waterfront.py` | `pier_arch` (арка с щупальцем), `rod_barrel`, `kiosk`, `merchant` (торговец) |
| `beach.py` | `spawn_plaza` (площадка появления), `sand_castle`, `sand_bucket`, `beach_crab`, `starfish`, `parasol`, `lounger`, `swim_ring`, `donut_ring`, `flamingo`, `beach_ball`, `dog_kayak` |
| `ships.py` | дальнее море, категория `sea`: `yacht`, `container_ship`, `pirate_ship`, `jet_ski`, `life_raft`, `oil_rig`, `aircraft_carrier`, `sunken_plane`, `helicopter`, `helicopter_rotor`, `airplane` |
| `aircraft.py` | дирижабль `airship_hull`, `airship_cabin`, `airship_prop` и гидросамолёт `plane_body`, `plane_prop` |
| `banner.py`, `duo2d.py` | баннер за самолётом `plane_banner`; персонажей для него рисует `python3 duo2d.py` (SVG → PNG через Chrome), потом собирать баннер |
| `sixviews.py` | лист «модель с шести сторон» для показа владельцу до загрузки |
| `buckets.py` | вёдра тренировки, категория `training`: `bucket_wooden`, `bucket_tin`, `bucket_copper`, `bucket_golden`, `bucket_diamond`; вода — отдельная деталь игры |
| `items.py` | 29 предметов тренировки, категория `items`, имена `item_<имя>`; в списке команды имя без `item_` |
| `dice.py` | кубики удачи, категория `dice`: `die_gray`, `die_gold`, `die_rainbow`; `-- icons` рисует `art/ui/dice.png`. Модели собирает `client/DiceScene.luau` |
| `leaderboard.py` | стенд таблицы лидеров `leaderboard`, категория `social` |
| `social.py` | доска заказов `order_board`, стойка с сердцем `like_stand`, корона `crown`, категория `social` |
| `lures.py` | поплавки 12 удочек и коготь, одна модель `lures` (категория `social`), собирает `client/Lure.luau` |
| `rod_parts.py` | подробные накладки на 12 удилищ, одна модель `rod_parts` (категория `social`), расставляет `RodModel.luau` |
| `rods.py` | рукояти 12 удочек с катушками, категория `rods`; гнущееся удилище остаётся деталями в `RodModel.luau` |

Общие материалы и фигуры последних трёх — `props.py`.

- `models/<имя>.glb` — готовая модель, текстуры внутри. `models/manifest.json` — размер, центр и число треугольников.
- `renders/<имя>.jpg` — вид каждой модели, `renders/preview_*.jpg` — собранные сцены на координатах игры (`preview.py`).
- `harborkit.py` — общий набор: детали, процедурные материалы, запекание, экспорт.

## Сборка

`python pier.py pier_lamp` собирает одну модель, без имени — все из файла. Около минуты на модель. Blender ставится как модуль (`pip install bpy==5.2.6`, Python 3.13) или запускается с компьютера: `blender -b -P pier.py -- pier_lamp`. После сборки — `python3 sync.py`: он переносит размеры в `src/shared/ModelInfo.luau`.

## Как модель попадает в игру

1. Импортировать `models/<имя>.glb` в Studio (File → Import 3D или загрузка через Studio MCP).
2. Сохранить результат как `src/shared/Models/<категория>/<имя>.rbxm`; категория — в `manifest.json` (`harbor`, `aquarium`, `beach`, `sea`, `training`, `items`, `rods`, `dice` или `social`), имя — как у файла.
3. Всё: `src/shared/Skins.luau` сам ставит модель вместо наброска, `World.luau` менять не надо. Масштаб и центр он выправляет по `ModelInfo`. Если модель пришла повёрнутой, задать на ней атрибут `Yaw` (градусы вокруг вертикали).

Модели включаются по одной: нет файла — остаётся набросок. Столкновения всегда считает невидимый набросок, модели их не имеют. Исключение — `coral_branch`: с его появлением убираются все прежние шары и палки со дна аквариума, поэтому остальной декор дна загружайте вместе с ним.

Оси: в скриптах координаты Roblox (Y вверх, перед модели смотрит в −Z).

## Модели из многих деталей

`lures` и `rod_parts` — это сотни мелких сеток. Studio кладёт в `.rbxm` физику каждой, и файл весит больше мегабайта. Поэтому из Studio берут только таблицу сеток, а лёгкий `.rbxmx` собирает `python art/tools/mesh_model.py <файл с выводом>`. Строка таблицы: `MESH|модель|деталь|номер сетки|MeshSize|Size|Position|true|`.

Общие фигуры для моделей без текстур (`dice.py` — свои, `social.py`, `lures.py`, `rod_parts.py`) — в `toykit.py`.

`listing.py` пишет размеры в `manifest.json` с замком: модели можно собирать параллельно. В Git Bash путь для рендера давайте полный (`C:/…`), иначе Blender создаст папку в корне диска.
