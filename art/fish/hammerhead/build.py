"""Hammerhead — Глубокая синева, Epic. Рыба-молот: глаза на концах «молота», бирюзовый узор-волна.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/hammerhead/build.py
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
kit = fishkit.Kit("hammerhead", {"Main": "#5C86A8", "Light": "#FFF8F0", "Iris": "#FF7A3C"}, OUT, 15000)
sh.trunk(kit, -0.78, 0.8, 0.15, 0.27, 0.5, 0.95, 0, 0.14)
for k in range(13):  # молот
    u = -1 + 2 * k / 12
    kit.blob((0.66 * u, -0.8 + 0.12 * u * u, 0.03), (0.12, 0.2 - 0.03 * abs(u), 0.115 + 0.035 * abs(u) ** 3))
for s in (-1, 1):
    kit.blob((s * 0.7, -0.68, 0.04), (0.15, 0.18, 0.165))
    kit.blob((s * 0.2, -0.62, -0.08), (0.17, 0.2, 0.15))
sh.pair(kit, (0.28, -0.24, -0.1), (0.68, 0.12, -0.24), 0.14, 0.05, 0.042)
sh.pair(kit, (0.14, 0.4, -0.16), (0.27, 0.56, -0.24), 0.075, 0.04)
sh.fin(kit, (0, -0.16, 0.32), (0, 0.16, 0.76), 0.18, 0.05, 0.044, 0, 9)
sh.fin(kit, (0, 0.5, 0.17), (0, 0.64, 0.28), 0.07, 0.035)
sh.fin(kit, (0, 0.8, 0.03), (0, 1.2, 0.5), 0.16, 0.06, 0.042, 0, 9)
sh.fin(kit, (0, 0.8, -0.03), (0, 1.04, -0.32), 0.13, 0.055, 0.042)
body = kit.fuse("Body", tris=7000, voxel=0.019)
skin = fishkit.bvh(body)
kit.many_eyes(skin, {s: ((s * 0.68, -0.7, 0.05), (s * 0.62, -0.75, 0.12)) for s in (-1, 1)}, (0.125, 0.14, 0.055), far=0.8)
kit.smile(skin, sh.grin(0.19, -0.1, 0.9), 0.018)


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.28)
    rel = z + noise(p * 3, 5) * 0.04
    color = sh.shade(color, rel, "#2D4A73", colors["Light"], (0.03, 0.25), (-0.03, -0.14))
    wavy = pk.glowline(np.sin(y * 13 + np.sin(x * 9 + z * 6) * 1.2), 0.28) * step(0.03, 0.1, rel) * step(1.1, 0.95, y)
    color = mix(color, rgb("#4FF0DC"), np.clip(wavy * 1.1, 0, 1) * 0.85)
    dots = pk.freckles(p, 0.1, 6, 0.5) * step(-0.62, -0.68, y) * step(0.0, 0.05, z)
    color = mix(color, rgb("#8CFFF0"), dots * 0.9)
    tips = np.clip(step(0.6, 0.74, z) + step(0.52, 0.66, ax) * step(-0.3, -0.2, y) + step(0.32, 0.46, np.abs(z)) * step(0.95, 1.08, y), 0, 1)
    color = mix(color, rgb("#1F2F55"), tips)
    for k in range(4):
        gill = pk.glowline(y + 0.36 - k * 0.07 - z * 0.2, 0.012) * step(0.2, 0.13, np.abs(z)) * step(0.14, 0.24, ax)
        color = mix(color, rgb("#1F3355"), gill * 0.8)
        height -= gill * 0.008
    return pk.blush(color, p, (0.3, -0.84, -0.03), 0.085, 0.75), height, rough


kit.finish(sh.bones(-0.6, 0.2, 1.2), sh.bend(0.1, 0.8), paint, body)
