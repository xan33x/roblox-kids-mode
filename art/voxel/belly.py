"""Профиль брюха рыб из кубиков: на какой высоте над низом рамки лежит ладонь.

blender --background --factory-startup --python-exit-code 1 --python art/voxel/belly.py

Лучом по модели в игре этого не узнать: у рыб вместо формы коробка. Пишет src/shared/FishBelly.luau.
17 точек вдоль рыбы, от -0.4 до 0.4 её длины; два знака на точку — доля высоты в сотых, «--» — пусто.
Оси Roblox: X = -x, Y = z, Z = y Блендера.
"""
import json
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.join(HERE, "..", "..")
sys.path.insert(0, HERE)
import bpy  # noqa: E402
import numpy as np  # noqa: E402
import voxkit as vk  # noqa: E402

LOOKS = json.load(open(os.path.join(HERE, "looks.json"), encoding="utf-8"))


def profile(fish):
    look = LOOKS.get(fish, {})
    src = vk.Source(os.path.join(HERE, "..", "fish", fish, fish + ".glb"))
    raw, eyes, _ = src.grid(look.get("size", 52))
    art, bits = vk.scatter(raw, eyes, look.get("scatter", 0))
    full = vk.filled(art)
    cells = np.argwhere(full)
    lo, hi = cells.min(0).astype(float), cells.max(0) + 1.0
    for at, _, size in bits:
        lo, hi = np.minimum(lo, at - size / 2), np.maximum(hi, at + size / 2)
    size = hi - lo
    long = size[1] > size[0] * 1.12  # длинная: держат поперёк себя
    axis, other = (1, 0) if long else (0, 1)
    middle = (lo[other] + hi[other]) / 2
    out = ""
    for k in range(17):
        t = (k / 16 - 0.5) * 0.8 * (1 if long else -1)
        i = int((lo[axis] + hi[axis]) / 2 + t * size[axis])
        near = []
        for a in range(i - 1, i + 2):
            for b in range(int(middle - 0.05 * size[other]), int(middle + 0.05 * size[other]) + 1):
                spot = [0, 0]
                spot[axis], spot[other] = a, b
                if 0 <= spot[0] < full.shape[0] and 0 <= spot[1] < full.shape[1]:
                    column = np.flatnonzero(full[spot[0], spot[1]])
                    if len(column):
                        near.append((column[0] - lo[2]) / size[2])
        out += f"{min(99, int(np.median(near) * 100)):02d}" if near else "--"
    return ("z" if long else "x") + out


lines = []
for fish in sorted(os.listdir(os.path.join(HERE, "..", "fish"))):
    if os.path.exists(os.path.join(HERE, "..", "fish", fish, fish + ".glb")):
        bpy.ops.wm.read_factory_settings(use_empty=True)
        lines.append(f'\t{fish} = "{profile(fish)}",')
        print("BELLY", len(lines), fish, flush=True)
with open(os.path.join(ROOT, "src", "shared", "FishBelly.luau"), "w", encoding="utf-8") as f:
    f.write(
        "--!strict\n"
        "-- Профиль брюха рыб для FishHold. Собирает art/voxel/belly.py, руками не правим.\n"
        "-- Ось, вдоль которой рыбу держат, и 17 точек от -0.4 до 0.4 её длины: высота брюха над низом\n"
        "-- рамки в сотых долях, «--» — там пусто.\n\n"
        "local FishBelly: { [string]: string } = {\n" + "\n".join(lines) + "\n}\n\nreturn FishBelly\n"
    )
