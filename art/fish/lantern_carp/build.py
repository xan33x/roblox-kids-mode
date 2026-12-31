"""Lantern Carp — The Underworld, Uncommon. Карп-фонарь: в животе за решёткой горит бирюзовый огонёк души.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/lantern_carp/build.py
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

kit = fishkit.Kit("lantern_carp", {"Main": "#4A2A8C", "Glass": "#6BFFE4", "Iron": "#2A1748", "Iris": "#FFC21F"}, OUT, 5000)
sh.trunk(kit, -0.8, 0.56, 0.16, 0.3, 0.7, 0.8, 0.02, 0.24, 0.8)
kit.blob((0, -0.48, 0.08), (0.34, 0.34, 0.36))
sh.cheeks(kit, 0.17, -0.7, -0.06, 0.14)
kit.tube([((0, 0.44, 0.02), 0.13), ((0, 0.78, 0.04), 0.08)])
sh.fan(kit, 0.76, 0.36, 0.34, 0.1, 0.13, 0.04, 0.05)
sh.fin(kit, (0, -0.3, 0.36), (0, 0.3, 0.52), 0.12, 0.1, 0.05, 0, 8, 0.05)
sh.pair(kit, (0.28, -0.4, -0.12), (0.6, -0.16, -0.24), 0.1, 0.12, 0.05, 2, 6)
for s in (-1, 1):
    kit.tube([((s * 0.12, -0.9, -0.08), 0.045), ((s * 0.24, -1.02, -0.22), 0.035)])  # усы
body = kit.fuse("Body", tris=2900, voxel=0.0205, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.52, 0.12), {s: (s * 0.68, -0.73, 0.1) for s in (-1, 1)}, (0.125, 0.145, 0.055))
kit.smile(skin, sh.grin(0.085, -0.11, 2.2), 0.019)
kit.blob((0, 0.08, -0.16), (0.47, 0.36, 0.4), None, "Glass")
kit.rigid(kit.fuse("Glass", tris=400, voxel=0.03, smooth_iterations=2, group="Glass", mat="Glass"), "Body")
for k in range(6):  # решётка фонаря
    a = k / 6 * math.pi
    kit.tube([((math.sin(q) * math.cos(a) * 0.5, 0.08 + math.sin(q) * math.sin(a) * 0.39, -0.16 - math.cos(q) * 0.43), 0.034) for q in [(j / 14 - 0.5) * math.pi for j in range(15)]], "Iron")
kit.blob((0, 0.08, -0.6), (0.17, 0.17, 0.07), None, "Iron")
kit.tube([((0, 0.08, -0.64), 0.05), ((0, 0.08, -0.76), 0.035)], "Iron")
kit.rigid(kit.fuse("Iron", tris=950, voxel=0.021, smooth_iterations=1, group="Iron", mat="Iron"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.25)
    net = step(0.44, 0.56, sh.scales(y + 0.3, z, 0.17)) * step(-0.36, -0.28, y) * step(0.6, 0.5, y)
    color = mix(color, rgb("#8A55E8"), net)
    color = mix(color, rgb("#D9A6FF"), step(-0.12, -0.24, z) * step(-0.3, -0.4, y))
    fins = np.clip(step(0.78, 0.84, y) + step(0.4, 0.45, z) * step(-0.44, -0.38, y) + step(0.36, 0.42, ax) * step(-0.05, -0.1, z), 0, 1)
    color = sh.stripes(color, height, fins, (y * 14 + z * 30), "#FF8A2E", "#FFD866")
    glass = mix(sh.flat(p, colors["Glass"]), rgb("#FFF7B0"), pk.near(p, (0, 0.08, -0.18), (0.8, 0.13, 0.15)))
    sh.tint(glass, which, "Glass", color, height, rough, 0.05)
    sh.tint(sh.flat(p, "#FFB02A"), which, "Iron", color, height, rough, 0.15)
    return pk.blush(color, p, (0.24, -0.76, -0.04), 0.085, 0.9, "#FF6FB0"), height, rough


kit.finish(sh.bones(-0.6, 0.2, 1.15), sh.bend(0.3, 0.9), paint, body)
