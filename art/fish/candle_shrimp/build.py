"""Candle Shrimp — The Underworld, Common. Креветка-свечка: восковые капли, на носу и хвосте горят фиолетовые огоньки.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/candle_shrimp/build.py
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

TAU = math.tau
kit = fishkit.Kit("candle_shrimp", {"Main": "#FFF0CF", "Fire": "#C062FF", "Core": "#FFE46B", "Iris": "#FFB52E"}, OUT, 5000)
AXIS = sh.spline([(0, -0.62, 0.1), (0, -0.2, 0.24), (0, 0.26, 0.2), (0, 0.6, -0.06), (0, 0.72, -0.38)], 16)
kit.tube([(q, 0.31 - 0.17 * (i / 15) ** 1.2) for i, q in enumerate(AXIS)])
kit.blob((0, -0.62, 0.08), (0.31, 0.3, 0.31))
for k in range(9):  # капли воска
    a = k / 9 * TAU
    kit.tube([((math.cos(a) * 0.24, -0.5 + math.sin(a) * 0.24, 0.32), 0.075), ((math.cos(a) * 0.31, -0.5 + math.sin(a) * 0.3, 0.16 - 0.09 * (k % 3)), 0.06)])
kit.blob((0, -0.5, 0.38), (0.25, 0.25, 0.07))
for s in (-1, 1):
    for j in range(4):
        y = -0.4 + j * 0.2
        kit.tube([((s * 0.14, y, 0.0), 0.05), ((s * 0.22, y - 0.05, -0.24), 0.042), ((s * 0.16, y - 0.12, -0.4), 0.032)])
    sh.fin(kit, (s * 0.04, 0.72, -0.4), (s * 0.22, 0.84, -0.7), 0.08, 0.12, 0.05, 1, 5)
body = kit.fuse("Body", tris=3900, voxel=0.0195, smooth_iterations=2)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.62, 0.1), {s: (s * 0.75, -0.7, 0.12) for s in (-1, 1)}, (0.12, 0.14, 0.055))
kit.smile(skin, sh.grin(0.08, -0.04, 2.4), 0.018)
kit.tube([((0, -0.5, 0.52), 0.12), ((0, -0.49, 0.68), 0.1), ((0.03, -0.46, 0.86), 0.03)], "Fire")
kit.rigid(kit.fuse("Fire", tris=280, voxel=0.024, smooth_iterations=2, group="Fire", mat="Fire"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.35)
    seg = step(0.35, 0.8, np.cos((y + z * 0.4) * 26)) * step(-0.24, -0.16, y)
    color = mix(color, rgb("#F2B45C"), seg * 0.8)
    color = mix(color, rgb("#B06CE8"), step(0.48, 0.72, y))
    legs = step(0.0, -0.1, z) * step(0.5, 0.4, y)
    color = mix(color, rgb("#D98A4A"), legs)
    color = mix(color, rgb("#FFFFFF"), step(0.28, 0.36, z) * step(-0.2, -0.3, y))
    color = mix(color, rgb("#D07CFF"), step(-0.5, -0.62, z) * step(0.6, 0.7, y))
    color = pk.blush(color, p, (0.24, -0.76, 0.0), 0.075, 0.9, "#FF7F8F")
    fire = mix(sh.flat(p, colors["Fire"]), rgb(colors["Core"]), step(0.68, 0.54, z))
    sh.tint(fire, which, "Fire", color, height, rough, 0.1)
    return color, height, rough


kit.finish(sh.bones(-0.6, 0.2, 0.8), sh.bend(0.15, 0.7), paint, body)
