"""Mosaic Guppy — Затонувший город, Common. Гуппи из цветной мозаики: каждая чешуйка — плитка, хвост — веер с узором дугами.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/mosaic_guppy/build.py
Остальное — в art/fish/fishkit.py, shapes.py и paintkit.py.
"""

import math
import os
import sys

OUT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(OUT, ".."))
import fishkit  # noqa: E402
import numpy as np  # noqa: E402
import paintkit as pk  # noqa: E402
import shapes as sh  # noqa: E402
from fishkit import mix, rgb, step  # noqa: E402
kit = fishkit.Kit("mosaic_guppy", {"Main": "#FFF0E0", "Light": "#FFFFFF", "Iris": "#FF7A2E"}, OUT, 5000)
sh.trunk(kit, -0.92, 0.36, 0.14, 0.25, 0.42, 0.84, 0, 0.16)
kit.blob((0, -0.62, 0.0), (0.29, 0.28, 0.28))
sh.cheeks(kit, 0.17, -0.72, -0.08, 0.14)
for k in range(9):  # хвост-веер почти на полкруга
    a = -1.12 + 2.24 * k / 8
    sh.fin(kit, (0, 0.34, 0.05 * a), (0, 0.42 + 0.66 * math.cos(a * 0.8), 0.74 * math.sin(a)), 0.08, 0.12, 0.045, 0, 8)
for t in (0.0, 0.25, 0.5, 0.75, 1.0):  # парус на спине
    sh.fin(kit, (0, -0.24 + 0.36 * t, 0.2), (0, -0.1 + 0.44 * t, 0.56 - 0.1 * t), 0.08, 0.08, 0.045, 0, 6)
sh.pair(kit, (0.2, -0.38, -0.1), (0.48, -0.16, -0.2), 0.07, 0.1, 0.042, 2, 6)
sh.fin(kit, (0, 0.0, -0.22), (0, 0.18, -0.42), 0.08, 0.08, 0.042, 0, 5)
body = kit.fuse("Body", tris=4150, voxel=0.019, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.6, 0.08), {s: (s * 0.84, -0.56, 0.1) for s in (-1, 1)}, (0.135, 0.15, 0.06))
kit.smile(skin, sh.grin(0.11, -0.11, 1.7), 0.021)

TILES = ["#0FB9AA", "#2563E8", "#FFA41F", "#FF5140", "#2FCB6B"]


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.14)
    grout = color.copy()

    def tiles(u, v, size, pick):
        """Плитки size в координатах (u, v): цвет от pick(строка, столбец), шов остаётся светлым."""
        row, col = np.floor(v / size), np.floor(u / size + 0.5 * (np.floor(v / size) % 2))
        fu, fv = np.mod(u / size + 0.5 * (row % 2), 1) - 0.5, np.mod(v / size, 1) - 0.5
        inside = step(0.4, 0.37, np.maximum(np.abs(fu), np.abs(fv)))
        tone = np.array([rgb(c) for c in TILES], np.float32)[pick(row, col).astype(int) % len(TILES)]
        return tone, inside

    # Тело: ряды по кругу, цвет сменяется по диагонали — узор, а не каша.
    around = np.arctan2(np.abs(x) * 1.15, z) * 0.29
    tone, inside = tiles(y, around, 0.205, lambda r, c: np.where((r + c) % 3 == 0, 2 + (c % 2), np.where(r < 1, 1, np.where(r < 3, 0, 4))))
    # Хвост: дуги от стебля.
    far, angle = np.hypot(y - 0.2, z), np.arctan2(z, y - 0.2)
    arc = np.floor((far - 0.16) / 0.215)
    wide = 1.6 + arc * 1.35
    slot = np.floor(angle * wide)
    fr, fa = np.mod((far - 0.16) / 0.215, 1) - 0.5, np.mod(angle * wide, 1) - 0.5
    fan_in = step(0.42, 0.39, np.abs(fr)) * step(0.42, 0.39, np.abs(fa))
    order = np.array([1, 0, 2, 3, 1, 0, 2], int)
    fan_tone = np.array([rgb(c) for c in TILES], np.float32)[order[np.clip(arc, 0, 6).astype(int)]]
    other = np.array([rgb(c) for c in TILES], np.float32)[order[np.clip(arc + 1, 0, 6).astype(int)]]
    fan_tone = np.where((slot % 2 == 0)[:, None], fan_tone, other)
    tail = step(0.34, 0.38, y)
    color = grout + (tone - grout) * inside[:, None]
    fan = grout + (fan_tone - grout) * fan_in[:, None]
    color = color * (1 - tail[:, None]) + fan * tail[:, None]
    height += (inside * (1 - tail) + fan_in * tail) * 0.012
    # Плавники: крупные плитки кораллом и золотом.
    fins = np.clip(step(0.26, 0.31, z) * step(-0.34, -0.3, y) + step(0.27, 0.32, np.abs(x)) * step(-0.44, -0.38, y) + step(-0.24, -0.28, z) * step(-0.08, -0.02, y), 0, 1) * (1 - tail)
    tone, inside = tiles(y + 0.3 * z, np.where(z > 0.2, z, np.abs(x)), 0.19, lambda r, c: 2 + ((r + c) % 2))
    fin = grout + (tone - grout) * inside[:, None]
    color = color * (1 - fins[:, None]) + fin * fins[:, None]
    face = step(-0.72, -0.8, y)  # мордочка гладкая
    color = mix(color, rgb("#FFE4CC"), face)
    return pk.blush(color, p, (0.24, -0.78, -0.1), 0.08, 0.95, "#FF7F8A"), height, rough


kit.finish(sh.bones(-0.6, 0.1, 1.1), sh.bend(0.05, 0.7), paint, body)
