"""Tadpole — Джунгли водорослей, Common. Головастик: круглая голова, хвостик-ленточка и две крошечные лапки.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/tadpole/build.py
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
kit = fishkit.Kit("tadpole", {"Main": "#5FB84A", "Light": "#F2FFC8", "Iris": "#FF8F2E"}, OUT, 5000)
kit.blob((0, -0.3, 0.02), (0.48, 0.5, 0.42))
kit.blob((0, -0.56, -0.06), (0.36, 0.26, 0.26))
kit.blob((0, 0.12, 0.02), (0.26, 0.32, 0.28))
sh.cheeks(kit, 0.27, -0.56, -0.1, 0.17)
for k in range(13):  # хвост-лента
    t = k / 12
    x = 0.13 * math.sin(t * 5.2)
    h = 0.24 * math.sin(math.pi * min(1, 0.32 + 0.66 * t))
    kit.blob((x, 0.28 + 0.92 * t, 0.03), (0.1 * (1 - t) + 0.026, 0.09, h + 0.03))
for s in (-1, 1):
    kit.tube([((s * 0.22, 0.12, -0.24), 0.1), ((s * 0.36, 0.2, -0.4), 0.075), ((s * 0.36, 0.06, -0.5), 0.06)])
    for k in (-1, 0, 1):
        kit.blob((s * 0.36 + 0.065 * k, -0.03, -0.51), (0.04, 0.075, 0.035))
body = kit.fuse("Body", tris=4100, voxel=0.0195)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.3, 0.14), {s: (s * 0.64, -0.74, 0.2) for s in (-1, 1)}, (0.165, 0.18, 0.07))
kit.smile(skin, sh.grin(0.17, -0.1, 1.0), 0.018)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.18)
    rel = z + noise(p * 4, 2) * 0.05
    color = sh.shade(color, rel, "#2F7A3A", colors["Light"], (0.08, 0.4), (-0.12, -0.3))
    dots = pk.freckles(p, 0.13, 5, 0.65) * step(0.02, 0.12, rel) * step(0.35, 0.2, y)
    color = mix(color, rgb("#B8F05A"), dots * 0.85)
    tail = step(0.26, 0.42, y)
    color = mix(color, rgb("#8FE86B"), tail)
    core = pk.glowline(z - 0.03, 0.06) * tail
    color = mix(color, rgb("#3F8F3F"), core * 0.8)
    ray = 0.5 + 0.5 * np.cos((y - np.abs(z)) * 60)
    color = mix(color, rgb("#E8FFB0"), tail * (1 - core) * ray * 0.5)
    height += tail * ray * 0.004
    return pk.blush(color, p, (0.38, -0.66, -0.1), 0.1, 0.85), height, rough


kit.finish(sh.bones(-0.5, 0.15, 1.2), sh.bend(0.1, 0.6), paint, body)
