# Cast For Sea Monsters

Игра для Roblox: закинь удочку как можно дальше и глубже, поймай морского монстра, а раз в 15 минут весь сервер вместе бьётся с Кракеном. Рассчитана на детей и подростков, которые смотрят TikTok и Reels. Жанр — симулятор быстрого прогресса.

## Что лежит в репозитории

| Путь | Что это |
| --- | --- |
| `ideas/cast-for-sea-monsters-gdd.md` | Дизайн-документ игры; решения по открытым вопросам — в разделе 11 |
| `obsidian/Cast For Sea Monsters/` | Схема игры для Obsidian: заметки по разделам и холст «Схема игры». Открывать как отдельное хранилище |
| `research/` | Исследования рынка: симуляторы прогресса, тренды детей в TikTok и Roblox |
| `src/` | Код игры на Luau (Rojo): `shared` — настройки и типы, `server` — системы, `client` — контроллеры |
| `art/` | Модели и рендеры (рыбы собираются скриптами Blender) |
| `docs/zadachi.md` | Задачи между участниками и их сессиями Claude |
| `CLAUDE.md` | Контекст проекта для Claude Code |

Прежний проект «Плюш-Похитители» закрыт 21.12.2026, он сохранён в ветке `archive/plush-thieves`.

## Как работать вдвоём с Claude

Каждый работает в своей сессии Claude Code, общий результат живёт здесь. Перед работой Claude подтягивает свежую версию (`git pull`), после — коммитит и пушит в `main`. Задачи друг другу — в `docs/zadachi.md`.

## Разработка

Код синхронизируется с Roblox Studio через [Rojo](https://rojo.space). Версии инструментов закреплены в `rokit.toml`.

1. Установите [Rokit](https://github.com/rojo-rbx/rokit) и выполните в папке репозитория `rokit install`. Поставятся Rojo, Wally, Selene, StyLua и luau-lsp.
2. Запустите `rojo serve`.
3. В Roblox Studio установите плагин Rojo и нажмите **Connect**. Код из `src/` появится в игре:
   - `src/shared` → `ReplicatedStorage/Shared`
   - `src/server` → `ServerScriptService/Server`
   - `src/client` → `StarterPlayer/StarterPlayerScripts/Client`

Новые серверные системы кладутся модулями в `src/server/Systems`, клиентские — в `src/client/Controllers`. У модуля могут быть функции `init()` и `start()`: точки входа сначала вызывают `init()` у всех модулей, потом `start()`.

### Проверки

Перед пушем запускайте `scripts/check.sh`. Скрипт проверяет формат (StyLua), прогоняет линтер (Selene), собирает проект Rojo и делает строгую проверку типов (luau-lsp). Те же проверки выполняет GitHub Actions на каждый пуш в `main`. Исправить формат автоматически: `stylua src`.
