# Модели: из Blender в игру

Путь одной модели от скрипта до игры. Проверен на 102 рыбах и 213 моделях гавани.

| Папка | Что внутри |
| --- | --- |
| `fish/<вид>/` | `build.py` собирает рыбу, рядом её `.glb` и рендеры; общий набор — `fish/fishkit.py` |
| `harbor/` | пирс, аквариум, берег: [`harbor/README.md`](harbor/README.md) |
| `ui/` | значки, портреты рыб, фоны биомов, сияния: каждая картинка собирается своим скриптом |
| `tools/unpack_rbxm.py` | раскладывает модели из Studio по `src/shared` |

## 1. Собрать в Blender

```
blender --background --python-exit-code 1 --python art/fish/sardine/build.py
```

- Бюджет рыбы: Common–Rare до 5000 треугольников, Epic–Monster до 15 000. `fishkit` останавливает сборку, если рыба тяжелее.
- Текстуры 512–1024, вся модель на одной развёртке.
- Глаза — отдельная сетка `<Имя>Eyes`: мутация красит тело, а глаза остаются живыми.
- Скелет `Root → Body → Tail`: игра машет костями `Body` и `Tail`.

## 2. Загрузить в Roblox

Ассет остаётся на аккаунте владельца навсегда, поэтому перед каждой новой загрузкой нужно его согласие. В Studio заранее разрешить папку `art`: **Assistant → … → Local file access**.

Права на загрузку (`asset:read`, `asset:write`) у локального файла `.rbxl` не действуют: сначала открыть в Studio любую опубликованную игру со своего аккаунта.

Через Studio MCP, `open_cloud_invoke`:

1. `POST /assets/v1/assets` с `files: [{ name: "fileContent", path: "<полный путь>.glb" }]`, тип `Model`;
2. `GET /assets/v1/operations/{id}`, пока не появится `assetId`. Обычно это несколько секунд. Если вернулось `Unknown Error` без `assetId`, ассет не создан: повторить загрузку.

Обновить уже загруженную модель: `PATCH /assets/v1/assets/{id}` с `{"request":{"assetId":"…"}}` и файлом. ID остаётся прежним, новой копии на аккаунте не появляется.

## 3. Привести в порядок в Studio

`InsertService:LoadAsset(id)` в режиме Edit, затем:

- первым делом удалить `PackageLink`, иначе Studio покажет окно и остановит работу; ещё удалить `AnimationController` и `InitialPoses`;
- выпрямить: `model:PivotTo(CFrame.new())` — при импорте модель бывает повёрнута на случайный угол;
- закрепить детали, поставить `CollisionFidelity = Box`. Это работает, только пока модель стоит в самой игре (временная папка в `ServerStorage`), и перед сохранением нужно подождать 3 секунды. Иначе файл весит 10–33 КБ вместо 6;
- **гавань:** атрибут `Yaw = 180`. GLB приходит развёрнутым на 180° вокруг вертикали, `Skins` это исправляет;
- **рыбы:** разворот не нужен, они сразу смотрят в −Z. Невидимый `RootPart` приходит размером 2×2×1: ужать до 0,2, иначе он раздувает габарит и рыба в игре мельче, чем нужно. Его `CollisionFidelity` не трогать, это обычный `Part`. Для мутаций ничего готовить не надо: игра снимает с тела текстуру и красит саму деталь (`MutationSkin` в первых 24 моделях больше не используется).

Масштаб 1:1: метр в Blender равен студу. Карты цвета, нормалей, шероховатости и металла переносятся все.

## 4. Сохранить в репозиторий

В Studio собрать строки (до 95 тысяч знаков за раз, иначе вывод обрежется):

```lua
local bytes = game:GetService("SerializationService"):SerializeInstancesAsync({ model })
local text = buffer.tostring(game:GetService("EncodingService"):Base64Encode(bytes))
return `FILE {model.Name} {buffer.len(bytes)} {text}`
```

Если моделей много, быстрее взять их из журнала Studio: печатать куски по 800 знаков, `print("RBX имя байт i n кусок.")`, а потом `python art/tools/from_log.py RBX <файл>` соберёт строки `FILE …`.

Затем `python art/tools/unpack_rbxm.py <файл с выводом>`. Скрипт сверит длину и положит файл в `src/shared/FishModels/<id>.rbxm` или `src/shared/Models/<категория>/<имя>.rbxm`. Внутри только ссылки на ассеты, поэтому файл весит 5–10 КБ.

Студия режет ответ на 100 тысячах знаков. Много моделей разом выгодно сжать: склеить, `EncodingService:CompressBuffer` (Zstd), Base64. 107 рыб занимают 70 КБ, разжимает `zstandard` из Python, что идёт с Blender.

Больше ничего подключать не надо. Рыбу строит `src/shared/FishModel.luau` (аквариум, рыба в руках, карточка улова), гавань — `src/shared/Skins.luau`. Нет файла — остаётся шар или набросок.

## 5. Проверить

`scripts/check.sh`, сборка `rojo build`, запуск в Studio. Сразу после загрузки в консоли бывают строки `ContentId … No asset content representation found`: они относятся к сжатым наборам текстур (`TexturePack`) новых ассетов, картинка при этом правильная. У первых 17 моделей к следующему запуску, минут через десять, они пропали.

Частоту кадров меряй, когда окно Studio в фокусе: в фоне она сама падает до 6 кадров в секунду.

## Рыбы из кубиков

Решение владельца от 29.12.2026: все животные — из мелких кубиков, как яйцо («живые кубики», задача 81). Готовы все 117 видов.

```
blender --background --factory-startup --python-exit-code 1 --python art/voxel/build.py -- sardine crab …
```

`voxel/belly.py` снимает у всех рыб профиль брюха и пишет `src/shared/FishBelly.luau`: по нему ладони ложатся под рыбу, а не под рамку (`FishHold`). Добавил рыбу или поменял модель — запусти ещё раз, это полминуты.

`voxel/build.py` берёт гладкую рыбу `fish/<вид>/<вид>.glb` и кладёт рыбу из кубиков в `voxel/out/` (в репозиторий не идёт, около 2 МБ на рыбу). Что светится и сильно ли рассыпается хвост — `voxel/looks.json`. Скелет остаётся прежним.

После `LoadAsset`, кроме шагов из раздела 3:

- всем деталям `Color` белый: цвет кубика лежит в вершинах, а белый его не меняет;
- `<Имя>` и `<Имя>Eyes` — `SmoothPlastic` и `TextureID` 125758234856844 (`voxel/tile.png`, рисунок граней, один на всех рыб). С картинкой `Color` детали не работает, поэтому мутанта красим без неё;
- `<Имя>Glow` — `Neon` без картинки: он показывает цвет вершин и светится;
- `<Имя>Clay` — `SmoothPlastic` без картинки: серое тело для мутаций, лишнее из двух тел убирает `FishModel`.

`SurfaceAppearance` на такие рыбы не ставить: она прячет цвет вершин.

| Рыба | ID | Рыба | ID | Рыба | ID |
| --- | --- | --- | --- | --- | --- |
| `abyss_angel` | 133872620774320 | `anchovy` | 75199062183799 | `angelfish` | 74881939676251 |
| `archerfish` | 99421245217745 | `arctic_char` | 78902266925190 | `ash_shrimp` | 80976786032432 |
| `aurora_whale` | 135573506267244 | `axolotl` | 70854130216111 | `baby_kraken` | 108980927421566 |
| `baby_shark` | 139545915847532 | `barracuda` | 136333002337598 | `beluga` | 112164051565517 |
| `blaze_barracuda` | 86501190951881 | `blobfish` | 97384041780384 | `blue_whale` | 88554777794267 |
| `bog_hydra` | 118894408008831 | `catfish` | 138337672882750 | `cinder_snail` | 73448931979437 |
| `cleaner_shrimp` | 126169800389855 | `clownfish` | 94403585660828 | `coal_urchin` | 140552225535176 |
| `coral_golem` | 130380896664485 | `crab` | 72231982047971 | `crayfish` | 101368247786635 |
| `crystal_octopus` | 116644439476143 | `crystal_seahorse` | 70970239702947 | `cuttlefish` | 98038395129789 |
| `cyclops_urchin` | 103750214390308 | `damselfish` | 88240403626253 | `demon_fish` | 131154701986457 |
| `dock_kraken` | 98016787153592 | `dolphin` | 128626909901980 | `electric_eel` | 96026563065072 |
| `ember_guppy` | 111262015681257 | `fire_angler` | 135665618017975 | `flounder` | 115800396754172 |
| `flying_fish` | 139546749272711 | `frost_shark` | 78592613564069 | `gator_gar` | 95094583363870 |
| `ghost_captain` | 106525068443842 | `ghost_shrimp` | 124531571972794 | `giant_frog` | 104938202410173 |
| `glacier_leviathan` | 97994405819149 | `golden_koi` | 79606606129456 | `gulper` | 76276619855880 |
| `hammerhead` | 131778806246320 | `hermit_crab` | 90691631298529 | `herring` | 110694997154634 |
| `ice_angler` | 103501502141148 | `ice_cod` | 103657186492085 | `ice_kraken` | 91589032916480 |
| `inferno_dragon` | 73489552648326 | `jellyfish` | 128455598999892 | `kissy_batfish` | 127955653319574 |
| `knight_isopod` | 130357804418215 | `kraken_queen` | 135639613634155 | `krill` | 114166160773637 |
| `lava_eel` | 99419061153338 | `lava_turtle` | 108220242339818 | `leviathan` | 73325553471902 |
| `lionfish` | 121480404438052 | `mackerel` | 105135408923407 | `magma_crab` | 135185112276690 |
| `mako_shark` | 91084067765292 | `mangrove_titan` | 126867094792792 | `manta_ray` | 78227044266795 |
| `mimic_chest` | 101718398133912 | `molten_megalodon` | 86039641313582 | `moray_eel` | 86858860061637 |
| `moss_crocodile` | 108974900937425 | `mudskipper` | 71208086334671 | `narwhal` | 112736504631333 |
| `nautilus` | 87874547110728 | `newt` | 140487295288183 | `obsidian_octopus` | 116401991309739 |
| `obsidian_ray` | 129675294979798 | `octopus` | 137505516380027 | `orca` | 78451253997433 |
| `parrotfish` | 135198998324256 | `penguin` | 101891581828561 | `perch` | 112836101979661 |
| `phoenix_fish` | 89747282574193 | `piranha` | 113599916801836 | `pufferfish` | 87058664575071 |
| `rainbow_eel` | 93543542410118 | `rattlebones` | 125842723660675 | `reef_dragon` | 86468369099354 |
| `rift_titan` | 126688575696927 | `salamander` | 76893497685473 | `sardine` | 110684467246889 |
| `sea_otter` | 89504311442541 | `sea_serpent` | 123160193200208 | `sea_slug` | 92678409820778 |
| `sea_snail` | 105447687964529 | `sea_turtle` | 128436606704988 | `seahorse` | 111932927646431 |
| `seal_pup` | 80149714018679 | `shipwreck_turtle` | 105047789629610 | `snapping_turtle` | 70374719787328 |
| `snow_crab` | 104338846549840 | `squid` | 79066185390546 | `starfish` | 133080180229060 |
| `stingray` | 116535937253156 | `storm_whale` | 92418492789787 | `sunfish` | 103056738046530 |
| `swamp_serpent` | 126882281940318 | `swordfish` | 93662979469879 | `tadpole` | 71560610201348 |
| `thunder_manta` | 78695185206228 | `treasure_clam` | 81210246606993 | `triggerfish` | 107611922690583 |
| `tuna` | 88605769422480 | `twin_shark` | 121411570998671 | `vampire_squid` | 104420048582701 |
| `volcano_kraken` | 113732774350342 | `walrus` | 80927516065458 | `yeti_crab` | 103599260876081 |
| `amphora_eel` | 75595682785228 | `bronze_turtle` | 127522883834989 | `clockwork_crab` | 106154972130334 |
| `coin_fish` | 93243431360020 | `column_crab` | 112233081250184 | `gladiator_crab` | 110867134967278 |
| `golden_dolphin` | 108831316121665 | `harp_fish` | 72937910341321 | `hippocampus` | 91497601425916 |
| `laurel_koi` | 119723544250949 | `marble_minnow` | 135105139500179 | `medusa_jelly` | 71782914249181 |
| `minotaur_shark` | 79065462189808 | `mosaic_guppy` | 93028602549163 | `mosaic_whale` | 81030708235770 |
| `oracle_octopus` | 79439280873977 | `pegasus_seahorse` | 89564051374438 | `poseidon_colossus` | 136104414671356 |
| `royal_hydra` | 73717507616259 | `scroll_ray` | 122737211062111 | `siren_fish` | 110948278160823 |
| `sphinx_ray` | 76293067849133 | `statue_seahorse` | 127568286450112 | `temple_shrimp` | 123510036914979 |
| `triton_guard` | 113619417273748 |  |  |  |  |

Косяки в море (`Controllers/ReefFish`, семь десятков рыб) берут лёгкие копии, `FishModel.light`: 22 кубика в длину, 700–1700 треугольников, без серого тела. Собирает их тот же скрипт: `-- sardine:shoal`. ID: `sardine_shoal` 115861965154315, `clownfish_shoal` 139566803535800, `damselfish_shoal` 92496857244649, `angelfish_shoal` 86379642482485, `parrotfish_shoal` 77171339123547, `anchovy_shoal` 75306939358534, `seahorse_shoal` 86816962595337.

Портреты в окнах FISHES и INDEX рендерятся с тех же моделей: сначала собери рыбу, потом `ui/portraits.py`, порядок листов — `client/FishArt`.

Подарки ×2 (`voxel/gift.py`, `client/GiftCatch`): `gift_luck` 93467216645099, `gift_cash` 73530314161922, золотые ×3 — `gift_luck_3` 116393297232236, `gift_cash_3` 121906995181482. Светящаяся сетка — `<Имя>Glow`, шаги те же, что у рыб.

Крутящийся кубик для частиц — 108752145675009 (`voxel/cube_sheet.png`, 4 × 4 кадра).

## Загруженные ассеты

Модели лежат на двух аккаунтах: 12 пляжных (от `beach_ball` до `swim_ring`) и 15 монстров Кракена (от `blobfish` до `kraken_queen`, общий вид — `fish/kraken.jpg`), 5 частей самого Кракена (`kraken_titan`, `kraken_tentacle`, `kraken_eye`, `kraken_lid`, `kraken_head`), его яйцо `kraken_egg` и осьминоги (`octopus`, `crystal_octopus`, `obsidian_octopus`, `dock_kraken`), скалы лагуны (`lagoon_*`), люк и камни Кракена (`den_*`), гнездо, краб по частям (`crab_*`), ружьё с патронами, лёд и подпалина (`harpoon_*`, `shell_*`, `tracker_claw`, `*_ice`, `scorch`), станция с планетой (`station_*`, `planet`, `planet_air`; текстуры планеты — из снимков NASA, общественное достояние, источники в `harbor/globe.py`), новые `parasol` и `night_sky` и картинки камня и прибоя — у Vladyslav, остальные — у xan33x. В Creator Store они не выложены.

Меши и текстуры по умолчанию создаются с доступом Open Use: их может использовать любой, кто знает ID, и вернуть Restricted потом нельзя. Чтобы новые были закрытыми, нужно до загрузки включить Asset Privacy (Creator Dashboard → Settings → Advanced). Но тогда игре второго участника придётся отдельно выдать доступ к каждому ассету.

| Модель | ID | Модель | ID |
| --- | --- | --- | --- |
| `sardine` | 128955685628961 | `coral_tube` | 116505463194575 |
| `pier_lamp` | 92193150154791 | `fence` | 105499086327182 |
| `aquarium_base` | 116121504393571 | `kelp` | 80241096973275 |
| `aquarium_column` | 78796624633438 | `palm` | 107105568435659 |
| `aquarium_door` | 134486105025067 | `pier_deck` | 137573595957161 |
| `aquarium_rim` | 135766582097247 | `pier_pile` | 107860087243774 |
| `aquarium_rim_long` | 126959080692199 | `egg` | 75660219347094 |
| `die_gray` | 122457146305379 | `die_gold` | 80455037876944 |
| `die_rainbow` | 80405107515792 | `order_board` | 103035774106378 |
| `like_stand` | 136833926284003 | `crown` | 132044145098835 |
| `leaderboard` | 122017179818942 | | |
| `lures` | 78627554163065 | `rod_parts` | 95515796503249 |
| `pond_1` | 124144251212329 | `pond_2` | 132799804037069 |
| `pond_3` | 122934138994766 | `pond_4` | 104333164341871 |
| `rift_1` | 116255316227741 | `rift_2` | 82967660313990 |
| `rift_3` | 99764039296610 | `rift_4` | 93058615744512 |
| `aquarium_ramp` | 98706513527967 | `aquarium_sill` | 137050939501732 |
| `aquarium_sand` | 102852568883940 | `aquarium_water` | 99868894314080 |
| `tank_castle` | 101853291935506 | `tank_wreck` | 105113100490806 |
| `tank_bell` | 134973875705726 | `tank_chest` | 91346647796007 |
| `tank_amphora` | 76758628139124 | `tank_clam` | 119731229122967 |
| `tank_driftwood` | 131305260114833 | `tank_shells` | 77756200812353 |
| `tank_pebbles` | 103037301510460 | `anemone` | 88396195328629 |
| `sea_fan` | 136338254736794 | `nature_palm_lean` | 76918747760833 |
| `nature_palm_fan` | 133816401453609 | `nature_palm_far` | 79462465687105 |
| `nature_pine` | 80117357728143 | `nature_pine_far` | 108898719297655 |
| `nature_tree` | 75615397804661 | `nature_tree_far` | 129564807882219 |
| `nature_bush` | 132854139853652 | `nature_bush_flower` | 120299195341294 |
| `nature_bush_far` | 100406720991122 | `nature_bigleaf` | 74398711466464 |
| `nature_fern` | 106935949049495 | `nature_tuft` | 85594246009041 |
| `nature_reed` | 96935338558930 | `nature_flowers` | 97898981086879 |
| `nature_driftwood` | 107980789167039 | `nature_boulder_a` | 73402388119941 |
| `nature_boulder_b` | 104422246882396 | `nature_boulder_c` | 127605079092810 |
| `nature_pebbles` | 96553678664831 | `nature_vines` | 115034422853096 |
| `nature_waterfall` | 123913821623807 | `nature_rim` | 79572126329281 |
| `nature_collar` | 113576453449216 | `nature_ramp_side` | 77005391780565 |
| `nature_path` | 103105082318847 | `nature_path_b` | 86091731876850 |
| `nature_cloud_a` | 136509097856660 | `nature_cloud_b` | 98391774872036 |
| `nature_cloud_c` | 139318649157367 | `kraken_tentacle` | 131951452445191 |
| `kraken_head` | 140600572930699 | `kraken_eye` | 133624346223968 |
| `kraken_lid` | 118427597706943 | `gull_wing_tip` | 116413033382724 |
| `gull_sit` | 129594834970073 | `pelican_body` | 128012351360394 |
| `pelican_wing` | 137453258012983 | `pelican_wing_tip` | 127113818794596 |
| `pelican_sit` | 135761591506930 | `helicopter_tail_rotor` | 100648436668525 |
| `airplane` | 133256807365028 | `airplane_prop` | 74403163361816 |
| `airplane_banner` | 100139241645671 | `fish_blimp` | 125332366281589 |
| `blimp_prop` | 81462679558346 | `rowing_boat` | 76244671083159 |
| `mooring_posts` | 79708608801333 | `lobster_pots` | 74334534024690 |
| `sea_crates` | 114665873595392 | `weed_mat` | 80226215436520 |
| `bollard` | 105902059355742 | `pier_rail` | 139653175419559 |
| `buoy` | 115204850466533 | `rock` | 75449032314595 |
| `coral_brain` | 90853373687504 | `coral_branch` | 101401972790985 |
| `pier_arch` | 124958668876322 | `rod_barrel` | 116907356023989 |
| `kiosk` | 108285942775409 | `merchant` | 81891558477096 |
| `gull_body` | 104423407714195 | `gull_wing` | 111769986482713 |
| `beach_ball` | 103513363601190 | `beach_crab` | 131299625205224 |
| `dog_kayak` | 114805220616419 | `donut_ring` | 110785037891213 |
| `flamingo` | 109108950397462 | `lounger` | 130792952776036 |
| `parasol` | 138440602816108 | `sand_bucket` | 118911969037683 |
| `sand_castle` | 98814125490694 | `spawn_plaza` | 102550351259142 |
| `starfish` | 81210047580964 | `swim_ring` | 107710253802899 |
| `helicopter_rotor` | 122504331561685 | `yacht` | 136728879305697 |
| `pirate_ship` | 101101296296037 | `container_ship` | 97056025442581 |
| `jet_ski` | 107378766594389 | `life_raft` | 125370302860168 |
| `sunken_plane` | 129965557675064 | `helicopter` | 86903313527007 |
| `crab` | 77205072249293 | `pufferfish` | 119146295246538 |
| `seahorse` | 88287652556362 | `jellyfish` | 127341685533238 |
| `baby_shark` | 121984430375057 | `ghost_shrimp` | 108702203210190 |
| `dock_kraken` | 138544778500218 | `clownfish` | 82513145993940 |
| `starfish` (рыба) | 100948392597335 | `sea_turtle` | 116182790905732 |
| `lionfish` | 81374778217217 | `manta_ray` | 135111916607827 |
| `reef_dragon` | 120156256786335 | `rainbow_eel` | 135657367925865 |
| `coral_golem` | 105651479311317 | `mudskipper` | 80999738855154 |
| `catfish` | 136975637561204 | `piranha` | 98796339855448 |
| `electric_eel` | 87678142659167 | `gator_gar` | 101178469655425 |
| `swamp_serpent` | 79665699240701 | `bog_hydra` | 75507785674667 |
| `mangrove_titan` | 119005609511050 | `tuna` | 102361698029752 |
| `flying_fish` | 81600155474974 | `swordfish` | 107052534974741 |
| `hammerhead` | 115393798299619 | `orca` | 99275921291501 |
| `sea_serpent` | 119216061040370 | `storm_whale` | 100458396366791 |
| `leviathan` | 101474524797921 | `ice_cod` | 93179254206522 |
| `penguin` | 130848725445853 | `walrus` | 124119037648569 |
| `narwhal` | 117400253957842 | `frost_shark` | 86400965517897 |
| `ice_kraken` | 107672345481849 | `aurora_whale` | 98663204412316 |
| `glacier_leviathan` | 87714824146669 | `lava_eel` | 122649987664978 |
| `magma_crab` | 133216000763678 | `obsidian_ray` | 81773726981389 |
| `fire_angler` | 73241520532845 | `phoenix_fish` | 80886032284263 |
| `molten_megalodon` | 90978312678976 | `volcano_kraken` | 99648799233187 |
| `rift_titan` | 122105151162119 | `anchovy` | 104523566436757 |
| `hermit_crab` | 113843630319451 | `flounder` | 132396319712807 |
| `sea_snail` | 70488470443982 | `octopus` | 117998943452726 |
| `stingray` | 109157175149841 | `parrotfish` | 93764608010065 |
| `golden_koi` | 104144996281317 | `treasure_clam` | 127785389273865 |
| `damselfish` | 99015408510044 | `cleaner_shrimp` | 138768988432092 |
| `angelfish` | 139579907944996 | `sea_slug` | 83310663649731 |
| `moray_eel` | 103294408520084 | `triggerfish` | 117859618700024 |
| `cuttlefish` | 96804095601851 | `nautilus` | 83699215616748 |
| `crystal_octopus` | 111686895068025 | `tadpole` | 77003207135744 |
| `perch` | 78002051489903 | `newt` | 99593837028799 |
| `crayfish` | 139136182091861 | `axolotl` | 132780644377406 |
| `snapping_turtle` | 113797440598442 | `archerfish` | 71645694199635 |
| `giant_frog` | 131641055010294 | `moss_crocodile` | 137014605203858 |
| `herring` | 131940468268735 | `mackerel` | 119289525293657 |
| `squid` | 92981815024933 | `barracuda` | 101597249029159 |
| `sunfish` | 125763408116085 | `dolphin` | 94028458623244 |
| `mako_shark` | 140697797236505 | `blue_whale` | 81889583572330 |
| `thunder_manta` | 96207220008942 | `krill` | 104989152991807 |
| `arctic_char` | 71633252746919 | `snow_crab` | 131670219085917 |
| `seal_pup` | 126454754661605 | `beluga` | 104609575893139 |
| `sea_otter` | 75887497222441 | `ice_angler` | 84070070601827 |
| `crystal_seahorse` | 104377993349087 | `yeti_crab` | 121013721446505 |
| `ember_guppy` | 75288224263539 | `ash_shrimp` | 96098316511996 |
| `coal_urchin` | 137503128268521 | `cinder_snail` | 130561693739993 |
| `lava_turtle` | 118597117327517 | `salamander` | 134263963216990 |
| `blaze_barracuda` | 92527396876227 | `obsidian_octopus` | 73663633668053 |
| `inferno_dragon` | 92539445096145 |  |  |
| `bucket_wooden` | 79035146215329 | `bucket_tin` | 99249009476312 |
| `bucket_copper` | 92353226983820 | `bucket_golden` | 137399665972223 |
| `bucket_diamond` | 131541339416371 | `rod_bamboo` | 84176834855857 |
| `rod_driftwood` | 137845091588740 | `rod_copper` | 117459474927081 |
| `rod_coral` | 101448468293923 | `rod_tide` | 101180623575909 |
| `rod_storm` | 84528868276063 | `rod_frost` | 92886488394018 |
| `rod_magma` | 82974061406661 | `rod_phantom` | 85421270031259 |
| `rod_abyss` | 70720931517627 | `rod_kraken` | 140351035977896 |
| `heli_body` | 132891547744949 | `heli_hub` | 140591894603378 |
| `heli_blade` | 87203337564105 | `heli_tail` | 126396908634118 |
| `heli_disc` | 80377650255600 | `helistation` | 94886754261354 |
| `burrow_ridge` | 80323705204179 | `burrow_hole` | 130103122759111 |
| `bird_gull` | 88546630463915 | `bird_pelican` | 125011146853694 |
| `airship_hull` | 78826564524249 | `airship_cabin` | 90183027027183 |
| `airship_prop` | 99755099924493 | `plane_body` | 87889275437220 |
| `plane_prop` | 105467427627992 | `plane_banner` | 126360856362460 |
| `rod_poseidon` | 139209828615380 | `item_banana_peel` | 83659689208226 |
| `item_barrel` | 81517224233456 | `item_broken_sunglasses` | 90308656786354 |
| `item_captain_hat` | 99000154013700 | `item_car_tire` | 105144096578464 |
| `item_diving_helmet` | 136518604381566 | `item_fish_bone` | 103811104037240 |
| `item_flip_flop` | 79080648333875 | `item_message_in_a_bottle` | 107351293904673 |
| `item_money_bag` | 119022804345524 | `item_old_bike` | 75397420169127 |
| `item_old_boot` | 109349513540000 | `item_old_compass` | 100179171705592 |
| `item_old_phone` | 121710743181983 | `item_pearl_clam` | 138696211670871 |
| `item_rubber_duck` | 80766942470938 | `item_rusty_anchor` | 131524531573529 |
| `item_rusty_teapot` | 103289237836190 | `item_seaweed_clump` | 89679674658744 |
| `item_ship_cannon` | 81247222065950 | `item_ship_wheel` | 138742991520254 |
| `item_soda_bottle` | 89252067874660 | `item_sunken_statue` | 79413920043122 |
| `item_tin_can` | 101597405438809 | `item_torn_suitcase` | 73178991602002 |
| `item_toy_sailboat` | 105103161946999 | `item_traffic_cone` | 92141103767683 |
| `item_treasure_chest` | 97063659870654 | `item_worn_sneaker` | 87402470704239 |
| `night_lotus` | 124612572837871 | `night_sky` | 102124680272385 |
| `dive_nest_reef` | 92400592610559 | `dive_nest_pier` | 73855825349375 |
| `dive_nest_ocean` | 129514346472110 | `dive_nest_mangrove` | 112479193259814 |
| `dive_nest_frozen` | 86619283724279 | `dive_nest_volcanic` | 116332910719163 |
| `dive_cliff_reef_a` | 119558669033824 | `dive_cliff_reef_b` | 108757866177530 |
| `dive_cliff_pier_a` | 75014981826289 | `dive_cliff_pier_b` | 126998022813374 |
| `dive_cliff_mangrove_a` | 103812351165670 | `dive_cliff_mangrove_b` | 117923923995877 |
| `dive_cliff_ocean_a` | 135966540993372 | `dive_cliff_ocean_b` | 107665218245852 |
| `dive_cliff_frozen_a` | 94719653314147 | `dive_cliff_frozen_b` | 91006366056995 |
| `dive_cliff_volcanic_a` | 112543241528320 | `dive_cliff_volcanic_b` | 131748692475888 |
| `dive_shelf_reef_a` | 82320486777282 | `dive_shelf_reef_b` | 114551910438800 |
| `dive_shelf_pier_a` | 85946916272476 | `dive_shelf_pier_b` | 100139122363627 |
| `dive_shelf_mangrove_a` | 119857342828947 | `dive_shelf_mangrove_b` | 102148789938613 |
| `dive_shelf_ocean_a` | 118388505486517 | `dive_shelf_ocean_b` | 104556064576577 |
| `dive_shelf_frozen_a` | 124139536774542 | `dive_shelf_frozen_b` | 139091860378015 |
| `dive_shelf_volcanic_a` | 87888243354369 | `dive_shelf_volcanic_b` | 102580957057242 |
| `dive_land_reef` | 82144124891981 | `dive_land_pier` | 109245497166894 |
| `dive_land_mangrove` | 83390851464940 | `dive_land_ocean` | 103241045385980 |
| `dive_land_frozen` | 84076771658679 | `dive_land_volcanic` | 90886527073937 |
| `blobfish` | 92601106627715 | `kissy_batfish` | 89852345873878 |
| `knight_isopod` | 89857678050737 | `gulper` | 98123439754241 |
| `rattlebones` | 76780801108732 | `mimic_chest` | 115493692675532 |
| `vampire_squid` | 97490076345601 | `demon_fish` | 83681038898219 |
| `ghost_captain` | 70867709103432 | `twin_shark` | 135439861280285 |
| `cyclops_urchin` | 98025567903403 | `baby_kraken` | 94908390151185 |
| `shipwreck_turtle` | 84320681450489 | `abyss_angel` | 97329670973035 |
| `kraken_queen` | 132966339021099 | `kraken_titan` | 140158974107874 |
| `mine_sign` | 111560762921957 | `sea_mine` | 108480012265497 |
| `kraken_egg` | 97927044702450 | `bird_nest` | 101350570136255 |
| `lagoon_cliff_a` | 79224280589767 | `lagoon_cliff_b` | 72405815839029 |
| `lagoon_falls` | 100058882836789 | `lagoon_stack` | 94900762842370 |
| `lagoon_rocks` | 96088992441650 | `crab_body` | 119828033714323 |
| `crab_claw` | 108559828125221 | `crab_pincer` | 124719141257402 |
| `crab_leg` | 131416388500944 | `lagoon_arch_a` | 88134918423244 |
| `lagoon_arch_b` | 81597987271229 | `den_rim` | 134750036652302 |
| `den_collar` | 110523221059069 | `den_petal` | 76965326985984 |
| `den_lock` | 116213286146412 | | |
| `harpoon_gun` | 75910983130787 | `harpoon_bolt` | 71957573328949 |
| `harpoon_spear` | 96766156592347 | `shell_plasma` | 77608383341139 |
| `shell_fire` | 122038457506399 | `shell_volt` | 135698619788045 |
| `shell_ice` | 104644079739374 | `shell_tracker` | 134818540686718 |
| `tracker_claw` | 101854829627958 | `gun_ice` | 114679955176078 |
| `arm_ice` | 137557603576873 | `kraken_ice` | 133572650916722 |
| `scorch` | 75693445537818 | `planet` | 101323887182983 |
| `planet_air` | 81296325841140 | | |
| `station_core` | 112113222058625 | `station_drum` | 88087325025551 |
| `station_nose` | 78478307896941 | `station_aft` | 83961913954569 |
| `station_ring` | 126643378338670 | `station_wing` | 120537378297172 |
| `station_gun` | 107002221990519 | `station_sheets` | 113065660750128 |
| `dive_land_mangrove_1` | 139934537690514 | `dive_land_mangrove_3` | 78761415351220 |
| `dive_land_ocean_1` | 113295124005595 | `dive_land_ocean_3` | 114172016521962 |
| `dive_land_pier_1` | 115377461643296 | `dive_land_pier_3` | 83301937379809 |
| `dive_land_reef_1` | 136131974022053 | `dive_land_reef_3` | 132862618821237 |
| `dive_nest_mangrove_1` | 122054046759264 | `dive_nest_mangrove_3` | 83396356870895 |
| `dive_nest_ocean_1` | 89713309604631 | `dive_nest_ocean_3` | 135428715389670 |
| `dive_nest_pier_1` | 110317237158584 | `dive_nest_pier_3` | 91378370090406 |
| `dive_nest_reef_1` | 81503611935210 | `dive_nest_reef_3` | 119306896098198 |
| `dive_spur_mangrove_1` | 118526055142544 | `dive_spur_mangrove_2` | 129110331757412 |
| `dive_spur_mangrove_3` | 74658286578786 | `dive_spur_ocean_1` | 94957455130497 |
| `dive_spur_ocean_2` | 108913008361448 | `dive_spur_ocean_3` | 102687009584993 |
| `dive_spur_pier_1` | 121036514897410 | `dive_spur_pier_2` | 93041903514372 |
| `dive_spur_pier_3` | 106350798733560 | `dive_spur_reef_1` | 138043288227008 |
| `dive_spur_reef_2` | 83495410661761 | `dive_spur_reef_3` | 73293396595756 |
| `dive_land_frozen_1` | 89912846336758 | `dive_land_frozen_3` | 119926132008350 |
| `sea_octopus` | 79443508972882 | `sea_clown` | 89087170330102 |
| `sea_angel` | 130899287376545 | `sea_damsel` | 120728538315169 |
| `sea_sardine` | 73135186304368 | `sea_anthias` | 127450356736050 |
| `sea_pup` | 134543150959640 | `dive_sheets_1` | 98933451679390 |
| `dive_sheets_2` | 119945311225305 | `find_phone` | 130016303447186 |
| `find_backpack` | 121628351996201 | `find_crab` | 134328969767157 |
| `find_bottle` | 133117089382517 | `find_helmet` | 72630920772830 |
| `find_sneaker` | 134120426679145 | `find_clock` | 123877550448377 |
| `find_submarine` | 98020757328048 | `find_teapot` | 112798946414897 |
| `find_board` | 102433062750031 | `find_camera` | 104067188223382 |
| `find_robot` | 76418782582072 | `find_ukulele` | 119498520515460 |
| `find_anchor` | 79297047343631 | `dive_shelf_pier_c` | 89676933177334 |
| `dive_shelf_pier_d` | 87538365356855 | `dive_perch_pier` | 96800082154841 |
| `dive_shelf_reef_c` | 94778480155805 | `dive_shelf_reef_d` | 133581503672594 |
| `dive_perch_reef` | 95081137301780 | | |
| `dive_land_volcanic_1` | 98329234332861 | `dive_land_volcanic_3` | 112704631120113 |
| `dive_nest_frozen_1` | 127737901254102 | `dive_nest_frozen_3` | 140535637302439 |
| `dive_nest_volcanic_1` | 139230025329678 | `dive_nest_volcanic_3` | 114690571892351 |
| `dive_spur_frozen_1` | 100869293728501 | `dive_spur_frozen_2` | 87815537208103 |
| `dive_spur_frozen_3` | 116950459716251 | `dive_spur_volcanic_1` | 86713698864696 |
| `dive_spur_volcanic_2` | 138668589270245 | `dive_spur_volcanic_3` | 79148725508902 |
| `die_royal` | 130939445776934 | `dive_cliff_atlantis_a` | 95833932158342 |
| `dive_cliff_atlantis_b` | 71070198223148 | `dive_land_atlantis` | 129957049640075 |
| `dive_land_atlantis_1` | 136889764354699 | `dive_land_atlantis_3` | 100910308277075 |
| `dive_nest_atlantis` | 88512206006843 | `dive_nest_atlantis_1` | 122972756161646 |
| `dive_nest_atlantis_3` | 108273869183332 | `dive_shelf_atlantis_a` | 122227124999096 |
| `dive_shelf_atlantis_b` | 113827747768221 | `dive_spur_atlantis_1` | 71033537630251 |
| `dive_spur_atlantis_2` | 123470800643794 | `dive_spur_atlantis_3` | 82635794878714 |
| `fountain_1` | 127824016184770 | `fountain_2` | 83088591304725 |
| `fountain_3` | 80047742730269 | `fountain_4` | 91630151503670 |
| `item_ancient_gear` | 104937757209087 | `item_bronze_shield` | 83819893586282 |
| `item_golden_amphora` | 107302092292361 | `item_king_crown` | 91029281155633 |
| `item_marble_bust` | 109889976240756 | `rod_atlantis` | 121637902302731 |
| `rod_relic` | 139755286417286 |  |  |

Картинки интерфейса (тип `Image`), исходники — `art/ui`, скрипты лежат рядом:

| Файл | ID | Где используется |
| --- | --- | --- |
| `icons.png` | 119303969434934 | значки, `client/Ui` |
| `icons_small.png` | 98993914161260 | те же значки, клетки по 96: чёткие размеры 48 и 24 |
| `fx.png` | 78942174966084 | свечение, лучи, искры, узоры |
| `biomes.png`, `biomes_2.png` | 108127337446619, 132328061178789 | фоны карточек, по шесть биомов на лист (`SHEET=2` — второй) |
| `studs.png` | 135004689565062 | плитка со штырьками для кнопок и окон, `client/Ui` |
| `stickers.png` | 90496710740794 | удочка, рыба, якорь, гантель с толстой обводкой |
| `dice.png` | 83498981505706 | значки кубиков удачи (`art/harbor/dice.py -- icons`), `client/Ui` |
| `meter_calm.png`, `_leaves`, `_surf`, `_volt`, `_flame`, `_rainbow` | 135846084666853, 93596508043620, 129370942213889, 91676628676823, 103399320855307, 107982439547954 | шесть зон шкалы броска (`meter.py`), `client/BandFx` |
| `ui/biomebar/*.png` (`biomebar.py`): полоска биома, `client/BiomeBar` | pier fill 139977498975887, dim 78019651126203, frame 127420273282953; reef fill 115018426079446, dim 114272802029902, frame 71694931677270; mangrove fill 129471593201547, dim 86272028365593, frame 77063084584883; ocean fill 89960694158996, dim 70535275196139, frame 121147640726259; frozen fill 121635451916135, dim 102248465914221, frame 133285719274436; volcanic fill 75561199032345, dim 110443463423416, frame 75911550039356; atlantis fill 95640859306632, dim 94298960409787, frame 122764205288162; mark 113461980778163, glow 131936894251270, edge 125716212291339 | наряд у каждого биома и общие метка рекорда, сияние, кромка |
| `water/*.png` (`water.py`) | bubble 83165672442454, mote 122182709227085, streak 72930877298467, ring 90816327501428, glint 117337786995489, flake 92659735199896, ember 116312999070856, leaf 94338766523029, petal 74906877118541, coin 75855450170972, shard 86896242520076, caustic 129994486272421, ribbon 130856689053344, godray 119905305495381, halo 126155017562510, bolt 99604302285605, note 114801527602813, heart 101578153299945 | частицы: `client/Sprites` |
| `harbor/textures/ground_*.png` (`harbor/ground.py`), кусочки из-под ног, 4 × 4, пыль 8 × 8 | ground_wood 127543105516312, ground_stone 80914300622617, ground_sand 88431514493306, ground_grass 100611393059810, ground_water 139742060766202, ground_dust 134662386509412 |
| `fish_1` … `fish_10` | 109819498487236, 117130416463021, 93414390935627, 124288670035321, 120239229680421, 77412023865569, 107974087138363, 74125137364200, 136242989189580, 89435643664542 | портреты рыб, `client/FishArt` |
| `clay_1` … `clay_10` | 122760583542557, 73508047496460, 121942070809485, 73772143839609, 100866348260221, 85059811368101, 95815728473810, 98336512721372, 90478625074424, 134438615625569 | тело для мутаций |

Портреты — клетка 256×192. Старые, больше не нужные: первые значки 83206306602035 и 14 листов портретов с клеткой 256×256, их номера — в истории этого файла.

## Картинки

| Картинка | ID | Где |
| --- | --- | --- |
| `ui/icons3d_a.png` | 102290259647555 | значки: удочка, рыба, книга, свиток, якорь, гантель, рюкзак, молния, стрелка, сердце, корона, кубок, замок, сумка, монета, палец |
| `ui/icons3d_b.png` | 72595682159397 | кристалл, клевер, огонь, яйцо, звезда, галочка, метка, «!», секундомер, обмен, подарок, сила |
| `harbor/textures/aquarium_glass.png` | 80474074265291 | разводы и пузырьки на стекле аквариума |
| `harbor/textures/caustics.png` | 71250478770099 | блики на песке |
| `harbor/textures/foam_line.png` | 121894995637580 | пена у стенок |
| `harbor/textures/bubble.png` | 94665391104274 | пузырёк |
| `harbor/textures/cliff_*.png` | 114274774623746 (color), 83121469635971 (normal), 87990488167529 (rough) | камень скал, `SeaCliff` в `default.project.json` |
| `harbor/textures/cliff_wall.png` | 86784848737661 | стены и берега, `SeaWall` |
| `harbor/textures/wetrock_wall.png` | 118829965193041 | мокрый низ стен, `SeaWetWall` |
| `harbor/textures/wetrock_*.png` | 126137132135240, 109038870332008, 88327100099808 | мокрый камень; в игре его заменил `wetrock_wall` |
| `harbor/textures/surf_a…c.png` | 110423420062330, 112454009653838, 120045266765360 | волны на песке, `Controllers/Surf` |
| `harbor/textures/wet_sand.png` | 138499288663595 | мокрый песок |
| `harbor/textures/crab_track.png` | 79106077282953 | следы краба |
| `harbor/textures/white.png` | 90908749637972 | маска свечения фонарика: вся бумага светится |

Скалы лагуны (`harbor/lagoon.py`) без своей текстуры: в Studio им ставят `Material = Rock` и `MaterialVariant = "SeaCliff"`, а тени в щелях, мох и мокрый низ лежат в цветах вершин. Столкновения у них — `PreciseConvexDecomposition`, у валунов — `Hull`; у пальм твёрдый только ствол, его ставит код. У `night_sky` в Studio задан `EmissiveMaskContent`: из скрипта его менять нельзя. Пляжные детали — `harbor/details.py`, картинки прибоя — `harbor/shore.py`. Арка собрана из двух половин.

Камни вокруг люка, у места появления, лепестки и замок люка — `harbor/rim.py` (`den_*`): каждый камень с трещинами, мхом и надутым песком, цвет песка снят с пляжа. Модели `nature_rim` и `nature_collar` они заменили.

Ружьё, патроны и лёд на ружье — `harbor/shells.py`; лёд на Кракене и подпалина — `harbor/orbit.py`; орбитальная станция и планета — `harbor/station.py`. Станция собрана из семи моделей в общих осях, громадной её делает камера, которая проходит вплотную (`client/KrakenOrbit`).

Картинки у станции общие: три листа 2048×2048 на все семь частей (`harbor/sheets.py`: обшивка, техника, накладки с надписью SF-67). Своих картинок у частей нет: семь наборов по 2048 не помещались в память видеокарты, и половина станции в полёте была серой. Порядок пересборки:

1. `blender -b -P art/harbor/sheets.py` — листы (папка `harbor/sheets/` в git не лежит) и карточка `station_sheets.glb` с тремя `SurfaceAppearance`. Нужно, только если менялся рисунок.
2. `blender -b -P art/harbor/station.py -- station_drum …` — части; `-- look <папка> side low front close core aft` рисует виды.
3. После загрузки в Studio каждой детали `…Hull`, `…Tech`, `…Trim` копируем `SurfaceAppearance` с карточки. Сетка больше 20 тысяч треугольников сама делится на `Trim`, `Trim2`.

Огни `LampRed`, `LampGreen`, `LampAmber`, `LampWhite` мигают из `KrakenOrbit` (`BLINKS`), не чаще трёх раз в секунду.

Свои звуки: шаги по песку — `sounds/steps.py`, 71241544939198; люк Кракена и заброс — `sounds/epic.py`, 111128777744778. Они открыты играм Vladyslav и закрытой игре (27.12.2026): в любой другой `Footsteps` и `client/EpicSound` сами берут похожие из бесплатной библиотеки.

Место каждого значка на листе — `ui/icons3d.json`, в игре — `ICONS` в `src/client/Ui.luau`. Имя модели `weed_mat` фильтр Roblox скрыл решётками: на сайте оно не видно, на игру это не влияет.

Кадры огненного взрыва (`art/harbor/blast.py`, картинки, для `src/client/KrakenBlast.luau`): `blast_1` 127210276757658, `blast_2` 95029434914495, `blast_3` 131175598313137, `blast_4` 108673065821211, `blast_small` 136597374882237. Лист больше 1024² Roblox ужимает сам, поэтому крупный взрыв разложен на четыре.

Старые чайки и пеликаны (`gull_*`, `pelican_*`) с 29.12.2026 в игре не стоят, их заменили `bird_gull` и `bird_pelican` (`harbor/birds.py`: одна модель с костями на каждое перо, шею, клюв и лапы). Листы поз рисует `POSES=1`, углы поз — `harbor/bird_poses.py`.

Старые самолёт с флагами и дирижабль-рыба (`airplane*`, `fish_blimp`, `blimp_prop`) с 30.12.2026 в игре не стоят, их заменили `plane_*` и `airship_*`.

Старый вертолёт (`helicopter`, `helicopter_rotor`, `helicopter_tail_rotor`) с 29.12.2026 в игре не стоит, его заменил `heli_*`. Исходники и рендеры остались в `art/harbor`.
