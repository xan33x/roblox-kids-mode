"""Переносит размеры моделей из models/manifest.json в src/shared/ModelInfo.luau.

По ним игра ставит модель на место, даже если при импорте в Roblox сбились масштаб или центр.
Запуск после сборки моделей: python3 art/harbor/sync.py
"""

import json
import os

HERE = os.path.dirname(os.path.abspath(__file__))
data = json.load(open(os.path.join(HERE, "models", "manifest.json")))
lines = [
    "--!strict",
    "-- Создано скриптом art/harbor/sync.py, руками не править.",
    "-- Размер и центр каждой модели гавани в студах относительно её нулевой точки.",
    "",
    "export type Info = { category: string, size: Vector3, center: Vector3 }",
    "",
    "local ModelInfo: { [string]: Info } = {",
]
for name, info in data.items():
    size = ", ".join(f"{v:g}" for v in info["size"])
    center = ", ".join(f"{v:g}" for v in info["center"])
    lines += [
        f"\t{name} = {{",
        f'\t\tcategory = "{info["category"]}",',
        f"\t\tsize = Vector3.new({size}),",
        f"\t\tcenter = Vector3.new({center}),",
        "\t},",
    ]
lines += ["}", "", "return ModelInfo", ""]
with open(os.path.join(HERE, "..", "..", "src", "shared", "ModelInfo.luau"), "w", encoding="utf-8", newline="\n") as f:
    f.write("\n".join(lines))
print("моделей:", len(data))
