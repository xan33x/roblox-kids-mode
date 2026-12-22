"""Ember Guppy — Вулканический разлом, Common. Гуппи-уголёк: маленькая рыбка с огромным пламенем вместо хвоста.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/ember_guppy/build.py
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
kit = fishkit.Kit("ember_guppy", {"Main": "#FF6A3A", "Light": "#FFE9A8", "Iris": "#3FC8FF"}, OUT, 5000)
sh.trunk(kit, -0.86, 0.24, 0.13, 0.22, 0.45, 0.84, 0, 0.14)
sh.cheeks(kit, 0.16, -0.56, -0.08, 0.15)
for k, (z, L) in enumerate(((0.6, 0.72), (0.34, 0.9), (0.08, 1.0), (-0.2, 0.92), (-0.46, 0.74))):  # хвост-костёр
    pts = sh.spline([(0, 0.2, 0.1 * z), (0, 0.2 + L * 0.45, z * 0.7), (0, 0.2 + L * 0.8, z * 1.02 + 0.03), (0, 0.2 + L, z * 1.05 + 0.13)], 11)
    kit.fin([(q, 0.09 + 0.075 * math.sin(math.pi * min(1, i / 10 * 0.9 + 0.05)) - 0.075 * i / 10) for i, q in enumerate(pts)], 0.036, 0)
for k in range(3):
    kit.fin([((0, -0.24 + 0.13 * k + 0.16 * q, 0.26 + (0.32 - 0.07 * k) * q), 0.09 - 0.045 * q) for q in [j / 6 for j in range(7)]], 0.034, 0)
sh.pair(kit, (0.2, -0.32, -0.08), (0.42, -0.1, -0.14), 0.075, 0.06)
sh.fin(kit, (0, -0.06, -0.24), (0, 0.12, -0.42), 0.085, 0.04)
body = kit.fuse("Body", tris=4150, voxel=0.018)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.54, 0.09), {s: (s * 0.84, -0.54, 0.1) for s in (-1, 1)}, (0.14, 0.16, 0.062))
kit.smile(skin, sh.grin(0.1, -0.07, 1.6), 0.015)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.22)
    rel = z + noise(p * 5, 2) * 0.03
    color = sh.shade(color, rel, "#D82F2F", colors["Light"], (0.06, 0.26), (-0.05, -0.2))
    d = sh.scales(y, z, 0.085)
    flank = step(-0.42, -0.34, y) * step(0.2, 0.12, y)
    color = mix(color, rgb("#FFD86B"), step(0.24, 0.04, d) * flank * 0.8)
    height -= step(0.4, 0.52, d) * flank * 0.006
    tail = step(0.16, 0.28, y)
    r = np.clip((np.hypot(y - 0.15, z) - 0.1) / 0.95, 0, 1)
    lick = np.clip(r + 0.1 * np.sin(z * 26 + y * 9) + 0.05 * np.sin(z * 53), 0, 1)
    tone = mix(np.tile(rgb("#FFF9C8"), (len(p), 1)), rgb("#FFD23A"), step(0.1, 0.35, lick))
    tone = mix(tone, rgb("#FF8A1F"), step(0.35, 0.65, lick))
    tone = mix(tone, rgb("#E82F2F"), step(0.68, 0.98, lick))
    color = color * (1 - tail[:, None]) + tone * tail[:, None]
    height += tail * (0.5 + 0.5 * np.cos(np.arctan2(z, y - 0.1) * 44)) * 0.005
    fins = np.clip(step(0.28, 0.35, z) + step(-0.26, -0.32, z) + step(0.22, 0.28, np.abs(x)), 0, 1) * (1 - tail)
    color = mix(color, mix(np.tile(rgb("#FF8A1F"), (len(p), 1)), rgb("#FFE36B"), step(0.38, 0.55, np.abs(z))), fins)
    return pk.blush(color, p, (0.24, -0.62, -0.08), 0.085, 0.85, "#FF5F7F"), height, rough


kit.finish(sh.bones(-0.5, 0.1, 1.1), sh.bend(0.02, 0.6), paint, body)
