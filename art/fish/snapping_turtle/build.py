"""Snapping Turtle — Джунгли водорослей, Rare. Каймановая черепаха: шипастый панцирь-гора, клюв и дракончиков хвост.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/snapping_turtle/build.py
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
from mathutils import Vector  # noqa: E402

TAU = math.tau
kit = fishkit.Kit("snapping_turtle", {"Main": "#8F9A4A", "Light": "#FFE9B0", "Iris": "#FF5F3C"}, OUT, 5000)
kit.blob((0, 0.08, 0.02), (0.56, 0.6, 0.19))
kit.blob((0, 0.08, 0.14), (0.48, 0.52, 0.26))
for x in (-0.27, 0, 0.27):  # три ряда шипов
    for k in range(4):
        y = -0.24 + 0.21 * k
        h = 0.4 - 0.9 * x * x - 0.55 * (y - 0.08) ** 2
        kit.tube([((x, y, h - 0.1), 0.115), ((x * 1.12, y + 0.07, h + 0.13 - 0.12 * abs(x)), 0.024)])
kit.tube([((0, -0.44, 0.02), 0.19), ((0, -0.7, 0.12), 0.2)])
kit.blob((0, -0.86, 0.18), (0.28, 0.29, 0.25))
kit.tube([((0, -1.08, 0.18), 0.13), ((0, -1.2, 0.12), 0.07), ((0, -1.23, 0.05), 0.026)])
kit.blob((0, -1.02, 0.02), (0.18, 0.16, 0.06))
sh.cheeks(kit, 0.18, -0.92, 0.1, 0.13)
for s in (-1, 1):
    for y, f in ((-0.3, -0.12), (0.42, 0.1)):
        kit.tube([((s * 0.36, y, -0.06), 0.15), ((s * 0.58, y + f, -0.16), 0.125), ((s * 0.62, y + f * 1.3, -0.34), 0.115)])
        for k in (-1, 0, 1):
            kit.tube([((s * 0.62 + 0.08 * k, y + f * 1.3 - 0.08, -0.38), 0.05), ((s * 0.62 + 0.09 * k, y + f * 1.3 - 0.17, -0.4), 0.02)])
kit.tube([((0, 0.6, -0.02), 0.13), ((0.03, 0.88, -0.04), 0.085), ((-0.03, 1.12, 0.02), 0.03)])
for k in range(4):
    kit.tube([((0.01, 0.66 + 0.12 * k, 0.05 - 0.015 * k), 0.055), ((0.01, 0.71 + 0.12 * k, 0.17 - 0.025 * k), 0.018)])
body = kit.fuse("Body", tris=4150, voxel=0.021, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.82, 0.22), {s: (s * 0.76, -0.62, 0.16) for s in (-1, 1)}, (0.11, 0.12, 0.05))


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.5)
    oval = np.sqrt((x / 0.56) ** 2 + ((y - 0.08) / 0.6) ** 2)
    shell = step(1.05, 0.99, oval) * step(-0.02, 0.04, z)
    ridge = np.minimum(np.minimum(np.abs(x), np.abs(x - 0.29)), np.abs(x + 0.29))
    tone = mix(np.tile(rgb("#5A4A33"), (len(p), 1)), rgb("#8F7A4A"), step(0.1, 0.0, ridge))
    tone = mix(tone, rgb("#FFC25A"), step(0.44, 0.56, z + 0.9 * x * x + 0.55 * (y - 0.08) ** 2))
    tone = mix(tone, rgb("#5FA83F"), step(0.1, 0.5, noise(p * 5, 4)) * step(0.2, 0.6, n[:, 2]) * 0.8)
    color = color * (1 - shell[:, None]) + tone * shell[:, None]
    groove = pk.glowline(np.mod((y + 0.13) / 0.21, 1) - 0.5, 0.07) * shell + pk.glowline(np.abs(x) - 0.145, 0.014) * shell
    color = mix(color, rgb("#2F2418"), np.clip(groove, 0, 1) * 0.75)
    height -= np.clip(groove, 0, 1) * 0.012
    rim = step(0.9, 0.95, oval) * step(1.1, 1.05, oval) * step(-0.1, -0.05, z) * step(0.14, 0.08, z)
    color = mix(color, rgb("#D8B05A"), rim)
    skin_dots = pk.freckles(p, 0.085, 6, 0.65) * step(1.05, 1.12, oval)
    color = mix(color, rgb("#5F6B2E"), skin_dots * 0.85)
    height += skin_dots * 0.008
    color = mix(color, rgb(colors["Light"]), step(-0.3, -0.7, n[:, 2]))
    beak = step(-1.06, -1.12, y)
    color = mix(color, rgb("#3F3528"), beak)
    claws = step(-0.35, -0.37, z) * step(0.5, 0.54, np.abs(x)) * step(0.3, 0.6, -n[:, 1])
    color = mix(color, rgb("#FFF0C8"), claws)
    return pk.blush(color, p, (0.28, -0.96, 0.12), 0.08, 0.85), height, rough


kit.finish(sh.bones(-0.6, 0.55, 1.1), sh.bend(0.6, 1.0), paint, body)
