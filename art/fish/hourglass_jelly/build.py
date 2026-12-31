"""Hourglass Jelly — The Underworld, Rare. Медуза в песочных часах: фиолетовый песок сыплется, время не кончается.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/hourglass_jelly/build.py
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
kit = fishkit.Kit("hourglass_jelly", {"Main": "#FFB536", "Glass": "#D9CCFF", "Sand": "#C24DFF", "Iris": "#4CF5D8"}, OUT, 5000)
for z in (0.82, -0.36):  # крышки часов
    kit.blob((0, 0, z), (0.52, 0.52, 0.085))
    kit.blob((0, 0, z + (0.08 if z > 0 else -0.08)), (0.4, 0.4, 0.08))
for k in range(3):  # стойки: лицо между ними
    a = k / 3 * TAU + math.pi / 2
    c, d = math.cos(a) * 0.43, math.sin(a) * 0.43
    kit.tube([((c, d, 0.8), 0.052), ((c, d, 0.23), 0.045), ((c, d, -0.34), 0.052)])
    kit.blob((c, d, 0.23), (0.075, 0.075, 0.075))
for k in range(7):  # щупальца
    a = k / 7 * TAU
    c, d = math.cos(a), math.sin(a)
    kit.tube([((c * 0.28, d * 0.28, -0.42), 0.075), ((c * 0.38, d * 0.38, -0.72), 0.06), ((c * 0.27, d * 0.27, -0.98), 0.05), ((c * 0.38, d * 0.38, -1.2), 0.032)])
body = kit.fuse("Body", tris=2900, voxel=0.021, smooth_iterations=2)
for z, r in ((0.56, 0.36), (-0.1, 0.36), (0.42, 0.26), (0.04, 0.26), (0.32, 0.16), (0.14, 0.16)):
    kit.blob((0, 0, z), (r, r, 0.2 if r > 0.3 else 0.12), None, "Glass")
glass = kit.fuse("Glass", tris=1150, voxel=0.027, smooth_iterations=2, group="Glass", mat="Glass")
skin = fishkit.bvh(glass)
kit.eyes(skin, (0, 0, 0.55), {s: (s * 0.5, -0.86, 0.0) for s in (-1, 1)}, (0.11, 0.13, 0.05))
kit.smile(skin, sh.grin(0.07, 0.42, 2.6), 0.017)
kit.rigid(glass, "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    r, a = np.hypot(x, y), np.arctan2(y, x)
    color, height, rough = pk.base(p, colors["Main"], 0.12)
    color = mix(color, rgb("#D97A16"), step(0.3, 0.8, np.cos(a * 16)) * step(0.44, 0.48, r) * 0.8)
    arms = step(-0.48, -0.58, z)
    color = mix(color, rgb("#6A2FC8"), arms)
    color = mix(color, rgb("#D65CFF"), arms * step(-0.9, -1.05, z))
    glass = sh.flat(p, colors["Glass"])
    sand = np.maximum(step(-0.02, -0.06, z + r * 0.3), np.maximum(step(0.08, 0.05, r) * step(0.4, 0.3, z), step(0.36, 0.33, z - r * 0.25) * step(0.12, 0.16, z)))
    glass = mix(glass, rgb(colors["Sand"]), sand)
    glass = mix(glass, rgb("#FFFFFF"), step(0.4, 0.6, pk.near(p, (-0.24, -0.24, 0.66), (0.08, 0.12, 0.06))))
    glass = pk.blush(glass, p, (0.24, -0.26, 0.44), 0.07, 0.9, "#FF6FB8")
    sh.tint(glass, which, "Glass", color, height, rough, 0.06)
    return color, height, rough


def weights(co):
    k = fishkit.smooth(-0.45, -1.0, co.z) * 0.8
    return {"Body": 1 - k, "Tail": k}


kit.finish(sh.octo_bones(), weights, paint, body)
