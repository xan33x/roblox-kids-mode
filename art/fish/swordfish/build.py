"""Swordfish — Глубокая синева, Rare. Рыба-меч: золотой витой клинок, парус-гребень, рыцарский характер.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/swordfish/build.py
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
kit = fishkit.Kit("swordfish", {"Main": "#4A63C8", "Light": "#EAF4FF", "Iris": "#FFB52E"}, OUT, 5000)
sh.trunk(kit, -0.72, 0.8, 0.13, 0.27, 0.5, 0.85, 0, 0.12)
kit.blob((0, -0.5, 0.0), (0.29, 0.28, 0.28))
kit.tube([((0, -0.66, 0.04), 0.12), ((0, -0.9, 0.06), 0.07), ((0, -1.24, 0.08), 0.046), ((0, -1.42, 0.09), 0.018)])
kit.blob((0, -0.71, -0.12), (0.12, 0.1, 0.07))
for s in (-1, 1):
    kit.blob((s * 0.18, -0.5, -0.09), (0.15, 0.17, 0.15))
sh.pair(kit, (0.22, -0.26, -0.12), (0.5, 0.06, -0.3), 0.09, 0.035)
for k in range(9):  # парус
    t = k / 8
    top = 0.32 + 0.34 * math.sin(math.pi * (0.3 + 0.62 * t)) ** 1.2
    kit.fin([((0, -0.3 + 0.5 * t + 0.1 * q, 0.24 + (top - 0.24) * q), 0.07) for q in (0, 0.33, 0.66, 1)], 0.032, 0)
sh.fin(kit, (0, 0.3, -0.22), (0, 0.5, -0.42), 0.09, 0.035)
for z in (1, -1):
    kit.fin([((0, 0.78 + 0.34 * t**1.5, z * 0.48 * t), 0.135 - 0.07 * t) for t in [k / 8 for k in range(9)]], 0.036, 0)
body = kit.fuse("Body", tris=4150, voxel=0.0185)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.46, 0.1), {s: (s * 0.84, -0.52, 0.12) for s in (-1, 1)}, (0.125, 0.145, 0.055))
kit.smile(skin, sh.grin(0.1, -0.13, 1.6), 0.015)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    rel = z + noise(p * 4, 2) * 0.03
    color = sh.shade(color, rel, "#232E7A", colors["Light"], (0.04, 0.22), (-0.04, -0.16))
    bars = step(0.2, 0.7, np.sin(y * 24)) * step(-0.14, 0.0, rel) * step(-0.24, -0.14, y) * step(0.75, 0.65, y)
    color = mix(color, rgb("#7FA8FF"), bars * 0.55)
    sail = step(0.29, 0.35, z) * step(-0.42, -0.34, y) * step(0.7, 0.6, y)
    color = mix(color, rgb("#7A3FD0"), sail)
    color = mix(color, rgb("#FF6FA0"), sail * step(0.42, 0.62, z))
    spine = pk.glowline(np.sin((y - 0.3 * z) * 50), 0.3) * sail
    color = mix(color, rgb("#FFD98A"), spine * 0.6)
    height += spine * 0.006
    sword = step(-0.74, -0.82, y) * step(-0.05, 0.0, z)
    twist = 0.5 + 0.5 * np.cos(np.arctan2(z - 0.07, x) * 2 + y * 60)
    color = mix(color, rgb("#FFC83A"), sword)
    color = mix(color, rgb("#FFF3B0"), sword * twist * 0.8)
    height += sword * twist * 0.008
    rough = np.where(sword > 0.5, 0.12, rough)
    fins = np.clip(step(0.84, 0.92, y) + step(0.26, 0.32, np.abs(x)) * step(-0.3, -0.2, y) + step(-0.26, -0.32, z), 0, 1)
    color = sh.stripes(color, height, fins, (y + z) * 50, "#3A45A8", "#8FA8FF")
    return pk.blush(color, p, (0.25, -0.58, -0.09), 0.08, 0.8), height, rough


kit.finish(sh.bones(-0.5, 0.2, 1.1), sh.bend(0.15, 0.75), paint, body)
