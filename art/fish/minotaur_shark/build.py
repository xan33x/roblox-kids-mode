"""Minotaur Shark — Затонувший город, Mythic. Акула-минотавр: золотые рога, кольцо в носу, на боках светится лабиринт.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/minotaur_shark/build.py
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
from fishkit import mix, noise, rgb, step  # noqa: E402

TAU = math.tau
kit = fishkit.Kit("minotaur_shark", {"Main": "#7A2440", "Light": "#FFE3C0", "Iris": "#FFC21F", "Horn": "#FFAE22", "Fur": "#3A1430"}, OUT, 15000)
sh.trunk(kit, -0.98, 0.66, 0.16, 0.34, 0.75, 0.98, 0.04, 0.24, 0.8)
kit.blob((0, -0.5, 0.12), (0.46, 0.4, 0.42))  # бычий загривок
kit.blob((0, -0.78, 0.04), (0.38, 0.32, 0.34))
kit.blob((0, -0.98, -0.08), (0.28, 0.2, 0.19))
sh.cheeks(kit, 0.24, -0.82, -0.1, 0.18)
kit.tube([((0, 0.5, 0.0), 0.19), ((0, 0.84, 0.04), 0.12)])
for s in (-1, 1):
    kit.fin([((s * (0.34 + 0.5 * t), -0.3 + 0.36 * t, -0.2 - 0.18 * t), 0.19 - 0.09 * t) for t in [k / 7 for k in range(8)]], 0.055, 2)
    kit.fin([((s * (0.36 + 0.24 * t), -0.6 + 0.03 * t, 0.24 - 0.04 * t), 0.085 - 0.02 * t) for t in [k / 4 for k in range(5)]], 0.05, 1)  # бычьи уши
kit.fin([((0, -0.16 + 0.34 * t, 0.42 + 0.42 * t), 0.24 - 0.15 * t) for t in [k / 7 for k in range(8)]], 0.055, 0)
kit.fin([((0, 0.8 + 0.4 * t, 0.06 + 0.52 * t), 0.16 - 0.06 * t) for t in [k / 7 for k in range(8)]], 0.052, 0)
kit.fin([((0, 0.8 + 0.26 * t, 0.02 - 0.34 * t), 0.14 - 0.06 * t) for t in [k / 6 for k in range(7)]], 0.052, 0)
body = kit.fuse("Body", tris=6000, voxel=0.0215)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.72, 0.12), {s: (s * 0.72, -0.68, 0.1) for s in (-1, 1)}, (0.13, 0.14, 0.056))
kit.smile(skin, sh.grin(0.25, -0.2, 0.9), 0.02)
sh.teeth(kit, skin, [(-0.17, -0.215), (0.17, -0.215)], (0.035, 0.03, 0.055))
for s in (-1, 1):  # рога: в стороны, вперёд и вверх
    pts = sh.spline([(s * 0.2, -0.56, 0.42), (s * 0.5, -0.58, 0.52), (s * 0.74, -0.72, 0.66), (s * 0.76, -0.84, 0.92), (s * 0.62, -0.88, 1.1)], 14)
    kit.tube([(q, 0.13 * (1 - i / 13) ** 0.7 + 0.03) for i, q in enumerate(pts)], "Horn")
ring = [(0.17 * math.sin(a), -1.23 - 0.05 * math.cos(a), -0.24 + 0.17 * math.cos(a)) for a in [k / 16 * TAU for k in range(17)]]
kit.tube([(q, 0.042) for q in ring], "Horn")  # кольцо в носу
kit.rigid(kit.fuse("Horn", tris=2000, voxel=0.0185, smooth_iterations=2, group="Horn", mat="Horn"), "Body")
for x, y, z, r in ((0, -0.6, 0.54, 0.15), (-0.13, -0.68, 0.47, 0.12), (0.13, -0.68, 0.47, 0.12), (0, -0.82, 0.42, 0.11), (0, -0.4, 0.55, 0.14)):  # чуб
    kit.blob((x, y, z), (r, r, r), None, "Fur")
kit.rigid(kit.fuse("Fur", tris=600, voxel=0.022, smooth_iterations=2, group="Fur", mat="Fur"), "Body")
MAZE = """
###############
#...#.....#...#
#.#.#.###.#.#.#
#.#...#.#...#.#
#.#####.#####.#
#.............#
###############
""".split()
GRID = np.array([[c == "#" for c in row] for row in MAZE], np.float32)


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    color = mix(color, rgb("#4A1838"), step(0.1, 0.34, z + noise(p * 3, 4) * 0.06))
    belly = step(-0.13, -0.19, z - 0.1 * np.clip(-y - 0.5, 0, 1)) * step(0.62, 0.5, y) * step(0.44, 0.38, ax)
    color = mix(color, rgb(colors["Light"]), belly)
    cell = 0.0735  # клетка лабиринта — чуть больше кубика
    i = np.floor((0.3 - z) / cell).astype(int)
    j = np.floor((y + 0.46) / cell).astype(int)
    on = (i >= 0) & (i < GRID.shape[0]) & (j >= 0) & (j < GRID.shape[1]) & (ax > 0.1) & (ax < 0.47)
    wall = np.where(on, GRID[np.clip(i, 0, GRID.shape[0] - 1), np.clip(j, 0, GRID.shape[1] - 1)], 0)
    color = np.where(on[:, None], mix(color, rgb("#2A1030"), 1.0), color)
    color = mix(color, rgb("#22E6CC"), wall)
    height -= wall * 0.012
    tips = np.clip(step(0.7, 0.78, z) + step(0.66, 0.74, ax) + step(0.98, 1.06, y), 0, 1)
    color = mix(color, rgb("#FFAE22"), tips * step(-0.55, -0.45, y))
    ear = step(0.42, 0.47, ax) * step(-0.62, -0.66, y) * step(0.1, 0.14, z)
    color = mix(color, rgb("#FF8FA0"), ear)
    snout = step(-1.0, -1.06, y) * step(-0.12, -0.08, z)
    color = mix(color, rgb("#FFB49A"), snout)
    color = pk.blush(color, p, (0.33, -0.93, -0.1), 0.085, 0.85, "#FF5F6F")
    t = step(0.3, 0.7, 0.5 + 0.5 * np.sin(np.hypot(ax, z - 0.3) * 40)) * step(0.36, 0.42, ax) * step(0.78, 0.7, z)
    horn = mix(sh.flat(p, colors["Horn"]), rgb("#D8641A"), t * 0.8)
    horn = mix(horn, rgb("#FFF3B8"), step(0.92, 1.02, z))
    sh.tint(horn, which, "Horn", color, height, rough, 0.1)
    sh.tint(sh.flat(p, "#2A0F2C"), which, "Fur", color, height, rough, 0.6)
    sh.white(which, "Teeth", color, height)
    return color, height, rough


kit.finish(sh.bones(-0.6, 0.15, 1.15), sh.bend(0.1, 0.85), paint, body)
