"""Raven Fish — The Underworld, Rare. Рыба-ворон: жёлтый клюв, плавники-перья с фиолетовым отливом, на шее ключик.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/raven_fish/build.py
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
kit = fishkit.Kit("raven_fish", {"Main": "#2A2350", "Gold": "#FFB52E", "Iris": "#FFC21F"}, OUT, 5000)
sh.trunk(kit, -0.7, 0.5, 0.16, 0.28, 0.6, 0.84, 0.04, 0.26, 0.8)
kit.blob((0, -0.46, 0.14), (0.34, 0.34, 0.35))
kit.tube([((0, -0.72, 0.1), 0.15), ((0, -0.94, 0.05), 0.1), ((0, -1.12, -0.05), 0.045)])  # клюв
kit.tube([((0, 0.42, 0.04), 0.13), ((0, 0.72, 0.06), 0.09)])
for k in range(5):  # хвост-веер из перьев
    a = (k / 4 - 0.5) * 1.5
    sh.fin(kit, (0, 0.72, 0.05), (0, 0.72 + 0.46 * math.cos(a), 0.05 + 0.46 * math.sin(a)), 0.05, 0.08, 0.045, 0, 6)
for s in (-1, 1):
    for k in range(5):  # крыло
        t = k / 4
        sh.fin(kit, (s * 0.28, -0.2 + 0.08 * t, 0.06), (s * (0.92 - 0.34 * t), 0.02 + 0.44 * t, 0.36 - 0.42 * t), 0.09, 0.075, 0.045, 2, 7)
for k in range(3):  # хохолок
    kit.tube([((0, -0.44 + 0.08 * k, 0.44), 0.07), ((0, -0.3 + 0.13 * k, 0.66 - 0.05 * k), 0.028)])
body = kit.fuse("Body", tris=3900, voxel=0.0195, smooth_iterations=2)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.46, 0.18), {s: (s * 0.76, -0.64, 0.1) for s in (-1, 1)}, (0.125, 0.145, 0.055))
KEY = [(0.075 * math.sin(a), -0.6, -0.36 + 0.075 * math.cos(a)) for a in [k / 10 * TAU for k in range(11)]]
kit.tube([(q, 0.028) for q in KEY], "Gold")
kit.tube([((0, -0.6, -0.42), 0.03), ((0, -0.6, -0.62), 0.03)], "Gold")
kit.tube([((0, -0.6, -0.6), 0.028), ((0.08, -0.6, -0.6), 0.028)], "Gold")
kit.tube([((0, -0.6, -0.52), 0.026), ((0.07, -0.6, -0.52), 0.026)], "Gold")
kit.tube([((0, -0.58, -0.2), 0.026), ((0, -0.6, -0.3), 0.026)], "Gold")
kit.rigid(kit.fuse("Gold", tris=420, voxel=0.017, smooth_iterations=1, group="Gold", mat="Gold"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    color = mix(color, rgb("#4A3A94"), step(0.4, 0.58, sh.scales(y, z, 0.13)) * step(-0.4, -0.3, y))
    color = mix(color, rgb("#8C7AD8"), step(-0.08, -0.24, z) * step(0.32, 0.28, ax) * step(0.5, 0.4, y))
    wing = np.clip(step(0.46, 0.6, ax) + step(0.86, 0.98, y), 0, 1)
    color = mix(color, rgb("#7A3FE0"), wing)
    tips = np.clip(step(0.74, 0.84, ax + 0.3 * np.clip(y, 0, 1)) + step(1.04, 1.12, y), 0, 1)
    color = mix(color, rgb("#D98BFF"), tips)
    beak = step(-0.74, -0.78, y)
    color = mix(color, rgb("#FFB52E"), beak)
    color = mix(color, rgb("#E07A14"), beak * step(0.02, -0.02, z + (y + 0.78) * -0.3))
    color = mix(color, rgb("#D98BFF"), step(0.54, 0.6, z))
    sh.tint(sh.flat(p, colors["Gold"]), which, "Gold", color, height, rough, 0.1)
    return pk.blush(color, p, (0.28, -0.64, 0.02), 0.08, 0.85, "#FF6FB0"), height, rough


kit.finish(sh.bones(-0.6, 0.2, 1.15), sh.bend(0.3, 0.9), paint, body)
