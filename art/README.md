# Модели: из Blender в игру

Путь одной модели от скрипта до игры. Проверен 22.12.2026 на сардине и 17 моделях гавани.

| Папка | Что внутри |
| --- | --- |
| `fish/<вид>/` | `build.py` собирает рыбу, рядом её `.glb` и рендеры; общий набор — `fish/fishkit.py` |
| `harbor/` | пирс, аквариум, берег: [`harbor/README.md`](harbor/README.md) |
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

Через Studio MCP, `open_cloud_invoke`:

1. `POST /assets/v1/assets` с `files: [{ name: "fileContent", path: "<полный путь>.glb" }]`, тип `Model`;
2. `GET /assets/v1/operations/{id}`, пока не появится `assetId`. Обычно это несколько секунд.

## 3. Привести в порядок в Studio

`InsertService:LoadAsset(id)` в режиме Edit, затем:

- первым делом удалить `PackageLink`, иначе Studio покажет окно и остановит работу; ещё удалить `AnimationController` и `InitialPoses`;
- выпрямить: `model:PivotTo(CFrame.new())` — при импорте модель бывает повёрнута на случайный угол;
- закрепить детали, поставить `CollisionFidelity = Box`;
- **гавань:** атрибут `Yaw = 180`. GLB приходит развёрнутым на 180° вокруг вертикали, `Skins` это исправляет;
- **рыбы:** разворот не нужен, они сразу смотрят в −Z. В корень модели положить `SurfaceAppearance` с именем `MutationSkin`, в котором только `NormalMap` тела. Карты текстур из игры менять нельзя, а поверх синего рисунка золото получается болотным.

Масштаб 1:1: метр в Blender равен студу. Карты цвета, нормалей, шероховатости и металла переносятся все.

## 4. Сохранить в репозиторий

В Studio собрать строки (до 95 тысяч знаков за раз, иначе вывод обрежется):

```lua
local bytes = game:GetService("SerializationService"):SerializeInstancesAsync({ model })
local text = buffer.tostring(game:GetService("EncodingService"):Base64Encode(bytes))
return `FILE {model.Name} {buffer.len(bytes)} {text}`
```

Затем `python art/tools/unpack_rbxm.py <файл с выводом>`. Скрипт сверит длину и положит файл в `src/shared/FishModels/<id>.rbxm` или `src/shared/Models/<категория>/<имя>.rbxm`. Внутри только ссылки на ассеты, поэтому файл весит 5–10 КБ.

Больше ничего подключать не надо. Рыбу строит `src/shared/FishModel.luau` (аквариум, рыба в руках, карточка улова), гавань — `src/shared/Skins.luau`. Нет файла — остаётся шар или набросок.

## 5. Проверить

`scripts/check.sh`, сборка `rojo build`, запуск в Studio. Сразу после загрузки в консоли бывают строки `ContentId … No asset content representation found`: они относятся к сжатым наборам текстур (`TexturePack`) новых ассетов, картинка при этом правильная. У первых 17 моделей к следующему запуску, минут через десять, они пропали.

Частоту кадров меряй, когда окно Studio в фокусе: в фоне она сама падает до 6 кадров в секунду.

## Загруженные ассеты

Все на аккаунте владельца, доступ закрытый.

| Модель | ID | Модель | ID |
| --- | --- | --- | --- |
| `sardine` | 128955685628961 | `coral_tube` | 131628567969754 |
| `pier_lamp` | 92193150154791 | `fence` | 75723684600429 |
| `aquarium_base` | 140643368629871 | `kelp` | 127221485476866 |
| `aquarium_column` | 127582929239590 | `palm` | 94402016971552 |
| `aquarium_door` | 134486105025067 | `pier_deck` | 96818144524597 |
| `aquarium_rim` | 77209700387553 | `pier_pile` | 111857021885229 |
| `bollard` | 105902059355742 | `pier_rail` | 139653175419559 |
| `buoy` | 115204850466533 | `rock` | 122298070131074 |
| `coral_brain` | 130147727513472 | `coral_branch` | 103237133348619 |

Ещё не загружены: `gull_body`, `gull_wing`, `kiosk`, `merchant`, `pier_arch`, `rod_barrel`.
