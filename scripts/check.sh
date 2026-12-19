#!/usr/bin/env bash
# Проверки кода перед пушем: формат, линтер, сборка Rojo и строгая проверка типов.
# Запуск: scripts/check.sh   (SKIP_SELENE=1 — пропустить Selene, если ему недоступна сеть)
set -euo pipefail
cd "$(dirname "$0")/.."

echo "== StyLua (формат)"
stylua --check src

if [ "${SKIP_SELENE:-0}" != "1" ]; then
	echo "== Selene (линтер)"
	selene src
else
	echo "== Selene пропущен (SKIP_SELENE=1)"
fi

echo "== Rojo (сборка и sourcemap)"
rojo sourcemap default.project.json -o sourcemap.json

echo "== luau-lsp (строгая проверка типов)"
if [ ! -f globalTypes.d.luau ]; then
	curl -fsSL -o globalTypes.d.luau \
		https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/main/scripts/globalTypes.d.luau
fi
luau-lsp analyze --definitions=globalTypes.d.luau --sourcemap=sourcemap.json src

echo "Все проверки пройдены"
