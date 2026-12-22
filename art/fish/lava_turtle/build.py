"""Lava Turtle — Вулканический разлом, Rare. Лавовая черепаха: базальтовые плиты плывут по раскалённому панцирю.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/lava_turtle/build.py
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
kit = fishkit.Kit("lava_turtle", {"Main": "#8F4A3F", "Light": "#FFC06B", "Iris": "#FFE04A"}, OUT, 5000)
kit.blob((0, 0.08, 0.06), (0.56, 0.58, 0.2))
for x, y, r, h in ((0, 0.08, 0.27, 0.42), (0, -0.3, 0.2, 0.3), (0, 0.46, 0.2, 0.3), (0.34, -0.12, 0.2, 0.27), (-0.34, -0.12, 0.2, 0.27), (0.34, 0.3, 0.2, 0.27), (-0.34, 0.3, 0.2, 0.27)):
    kit.blob((x, y, h - 0.06), (r, r, 0.17))
kit.tube([((0, -0.44, 0.02), 0.18), ((0, -0.7, 0.14), 0.2)])
kit.blob((0, -0.84, 0.2), (0.3, 0.3, 0.28))
sh.cheeks(kit, 0.18, -0.96, 0.1, 0.14)
kit.tube([((0, -0.72, 0.44), 0.08), ((0, -0.64, 0.6), 0.028)])
for s in (-1, 1):
    kit.tube([((s * 0.15, -0.68, 0.42), 0.075), ((s * 0.2, -0.56, 0.56), 0.026)])
    for y, f in ((-0.28, -0.1), (0.42, 0.08)):
        kit.tube([((s * 0.34, y, -0.02), 0.16), ((s * 0.5, y + f, -0.18), 0.15), ((s * 0.52, y + f, -0.36), 0.15)])
        kit.blob((s * 0.52, y + f - 0.03, -0.42), (0.16, 0.18, 0.07))
kit.tube([((0, 0.6, 0.02), 0.13), ((0, 0.84, 0.06), 0.09), ((0, 1.02, 0.18), 0.05)])
for d in ((0.0, 0.12, 0.2), (0.09, 0.1, 0.12), (-0.09, 0.1, 0.12)):
    kit.tube([((0, 1.0, 0.17), 0.075), ((d[0], 1.0 + d[1], 0.17 + d[2]), 0.022)])
body = kit.fuse("Body", tris=4150, voxel=0.021, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.82, 0.22), {s: (s * 0.74, -0.66, 0.12) for s in (-1, 1)}, (0.125, 0.14, 0.055))
kit.smile(skin, sh.grin(0.13, 0.08, 1.4), 0.016)
PLATES = np.array([(0, 0.08), (0, -0.3), (0, 0.46), (0.34, -0.12), (-0.34, -0.12), (0.34, 0.3), (-0.34, 0.3)], np.float32)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.5)
    color = mix(color, rgb("#5F2A2A"), step(-0.05, 0.5, noise(p * 6, 3)) * 0.65)
    oval = np.sqrt((x / 0.58) ** 2 + ((y - 0.08) / 0.62) ** 2)
    shell = step(1.06, 0.98, oval) * step(0.02, 0.08, z)
    d = np.sort(np.linalg.norm(p[:, None, :2] - PLATES[None], axis=2), axis=1)
    gap = np.clip(1 - (d[:, 1] - d[:, 0]) / 0.09, 0, 1)
    gap = np.maximum(gap, step(0.2, 0.3, d[:, 0]))
    plate = mix(np.tile(rgb("#3A2C34"), (len(p), 1)), rgb("#5F4A54"), step(-0.1, 0.5, noise(p * 9, 5)))
    hot = np.maximum(gap, pk.glowline(noise(p * 5, 8), 0.035) * 0.7)
    plate = mix(plate, rgb("#E03A1F"), step(0.12, 0.4, hot))
    plate = mix(plate, rgb("#FF9A2E"), step(0.4, 0.72, hot))
    plate = mix(plate, rgb("#FFF08A"), step(0.8, 1.0, hot))
    color = color * (1 - shell[:, None]) + plate * shell[:, None]
    height -= gap * shell * 0.016
    rim = step(0.92, 0.98, oval) * step(1.12, 1.06, oval) * step(-0.08, -0.03, z) * step(0.16, 0.1, z)
    color = mix(color, rgb("#FFB03C"), rim)
    color = mix(color, rgb(colors["Light"]), step(-0.3, -0.7, n[:, 2]))
    dots = pk.freckles(p, 0.1, 6, 0.6) * step(1.06, 1.14, oval) * step(-0.36, -0.3, z)
    color = mix(color, rgb("#FFA03C"), dots * 0.8)
    horns = step(0.44, 0.5, z) * step(-0.5, -0.56, y) + step(-0.38, -0.42, z) + step(1.0, 1.06, y)
    color = mix(color, rgb("#FFC22E"), np.clip(horns, 0, 1))
    return pk.blush(color, p, (0.27, -1.0, 0.12), 0.085, 0.85, "#FF6F6F"), height, rough


kit.finish(sh.bones(-0.6, 0.5, 1.1), sh.bend(0.6, 0.95), paint, body)
