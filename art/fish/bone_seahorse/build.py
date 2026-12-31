"""Bone Seahorse — The Underworld, Rare. Конёк-скелетик: рёбрышки, корона из косточек и бирюзовое сердце внутри.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/bone_seahorse/build.py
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

kit = fishkit.Kit("bone_seahorse", {"Main": "#F6EBD2", "Heart": "#4CF5D8", "Iris": "#B45CFF"}, OUT, 5000)
AXIS = sh.spline([(0, -0.3, 0.62), (0, -0.02, 0.36), (0, 0.02, 0.0), (0, -0.04, -0.36), (0, 0.08, -0.72), (0, 0.32, -0.8), (0, 0.38, -0.6), (0, 0.24, -0.52)], 30)
kit.tube([(q, 0.115 - 0.065 * (i / 29)) for i, q in enumerate(AXIS)])
kit.blob((0, -0.34, 0.68), (0.27, 0.3, 0.27))
kit.tube([((0, -0.56, 0.6), 0.14), ((0, -0.88, 0.5), 0.11), ((0, -0.95, 0.49), 0.13)])
for k, (z, r) in enumerate(((0.3, 0.24), (0.12, 0.28), (-0.06, 0.26), (-0.24, 0.2))):  # рёбра
    for s in (-1, 1):
        kit.tube([((s * math.sin(q) * r, -0.1 - (1 - math.cos(q)) * r * 0.72 + 0.1, z - 0.06 * q), 0.042) for q in [j / 9 * 2.75 for j in range(10)]])
for i in range(5):  # корона
    a = (i / 4 - 0.5) * 2.0
    kit.tube([((math.sin(a) * 0.16, -0.28 + 0.05 * abs(a), 0.86), 0.055), ((math.sin(a) * 0.27, -0.24, 1.08 - 0.05 * abs(a)), 0.05)])
    kit.blob((math.sin(a) * 0.28, -0.24, 1.11 - 0.05 * abs(a)), (0.07, 0.06, 0.06))
for k in range(4):  # плавничок из косточек
    kit.tube([((0, 0.06, 0.24 - 0.12 * k), 0.045), ((0, 0.4 - 0.05 * k, 0.36 - 0.17 * k), 0.036)])
for i in range(8, 26, 3):
    kit.blob(AXIS[i], (0.13 - i * 0.0025,) * 3)
body = kit.fuse("Body", tris=4000, voxel=0.0185, smooth_iterations=2)
skin = fishkit.bvh(body)
kit.many_eyes(skin, {s: ((0, -0.36, 0.7), (s * 0.85, -0.55, 0.08)) for s in (-1, 1)}, (0.115, 0.13, 0.05))
kit.tube([((-0.05, -0.12, 0.13), 0.085), ((0, -0.13, 0.03), 0.06), ((0.05, -0.12, 0.13), 0.085)], "Heart")
kit.rigid(kit.fuse("Heart", tris=220, voxel=0.024, smooth_iterations=1, group="Heart", mat="Heart"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.55)
    color = mix(color, rgb("#C9A978"), step(0.1, 0.5, noise(p * 5, 3)) * 0.6)
    color = mix(color, rgb("#8E5CE0"), step(-0.4, -0.75, z))
    color = mix(color, rgb("#FFC23A"), step(0.98, 1.03, z))
    color = mix(color, rgb("#8E5CE0"), step(0.18, 0.34, y) * step(-0.4, -0.3, z))
    color = pk.blush(color, p, (0.2, -0.54, 0.56), 0.075, 0.9, "#FF7FB8")
    sh.tint(sh.flat(p, colors["Heart"]), which, "Heart", color, height, rough, 0.1)
    return color, height, rough


def weights(co):
    k = fishkit.smooth(-0.2, -0.6, co.z)
    return {"Body": 1 - k, "Tail": k}


kit.finish({"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, 0, -0.2), (0, -0.1, 0.8)), "Tail": ("Body", (0, 0, -0.2), (0, 0.2, -0.8))}, weights, paint, body)
