"""Statue Seahorse — Затонувший город, Uncommon. Ожившая статуя: мраморный морской конёк на постаменте, грива из золотых завитков.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/statue_seahorse/build.py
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
kit = fishkit.Kit("statue_seahorse", {"Main": "#FFE4CC", "Light": "#FFFFFF", "Iris": "#12B8A6", "Mane": "#FFA41F", "Stand": "#FFE4CC"}, OUT, 5000)
SPINE = [((0, -0.05, 0.8), 0.26), ((0, 0.12, 0.56), 0.21), ((0, 0.15, 0.36), 0.23), ((0, 0.04, 0.08), 0.31), ((0, 0.0, -0.18), 0.3),
         ((0, 0.07, -0.44), 0.21), ((0, 0.13, -0.64), 0.155), ((0, 0.1, -0.8), 0.125)]
kit.tube(SPINE)
curl, c = [], Vector((0, -0.12, -0.8))
for i in range(13):  # хвост улёгся на постамент завитком
    t = i / 12
    a = -0.1 - t * TAU * 1.05
    r = 0.22 * (1 - 0.7 * t)
    curl.append((c + Vector((0, math.cos(a) * r, math.sin(a) * r)), 0.115 - 0.05 * t))
kit.tube(curl)
kit.blob((0, -0.12, 0.84), (0.28, 0.31, 0.28))
sh.cheeks(kit, 0.14, -0.25, 0.76, 0.14)
kit.tube([((0, -0.34, 0.76), 0.14), ((0, -0.56, 0.7), 0.1), ((0, -0.7, 0.68), 0.12)])
body = kit.fuse("Body", tris=2250, voxel=0.0205, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.16, 0.88), {s: (s * 0.85, -0.62, 0.08) for s in (-1, 1)}, (0.14, 0.16, 0.06))
# Грива: чёлка-гребень и пряди с завитками до середины спины.
BACK = sh.spline([(0, -0.24, 1.06), (0, 0.02, 1.1), (0, 0.22, 0.92), (0, 0.32, 0.66), (0, 0.36, 0.38), (0, 0.32, 0.1)], 8)
for k, q in enumerate(BACK):
    out = (q - Vector((0, -0.06, 0.6 if k < 5 else 0.35))).normalized()
    size = 0.2 + 0.1 * math.sin(math.pi * min(1, (k + 1) / 7))
    pts = sh.spline([q - out * 0.08, q + out * size * 0.7, q + out * size + Vector((0, 0.1, -0.02)), q + out * size * 0.95 + Vector((0, 0.16, -0.12))], 7)
    kit.tube([(at, 0.095 - 0.05 * i / 6) for i, at in enumerate(pts)], "Mane")
    kit.blob(q, (0.1, 0.12, 0.12), None, "Mane")
for s in (-1, 1):  # ушки-плавнички
    kit.fin([((s * (0.2 + 0.2 * t), 0.02 + 0.14 * t, 0.86 + 0.08 * t), 0.07 + 0.045 * t) for t in [q / 4 for q in range(5)]], 0.045, 1, "Mane")
kit.rigid(kit.fuse("Mane", tris=1250, voxel=0.019, smooth_iterations=2, group="Mane", mat="Mane"), "Body")
for z, w, h in ((-1.13, 0.4, 0.05), (-1.07, 0.35, 0.05), (-1.0, 0.29, 0.1)):
    sh.box(kit, (0, -0.02, z), (w, w, h), None, "Stand")
kit.rigid(kit.fuse("Stand", tris=420, voxel=0.021, smooth_iterations=1, group="Stand", mat="Stand"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.16)
    trunk = step(0.6, 0.52, z)
    ring = 0.5 + 0.5 * np.cos(z * 42)
    height += ring**2 * trunk * step(-0.78, -0.7, z) * 0.016
    wind = z * 1.75 + np.arctan2(x, -y) / TAU + noise(p * 2.6, 5) * 0.32  # прожилки вьются вокруг тела
    vein = np.maximum(pk.glowline(np.mod(wind, 1) - 0.5, 0.1), pk.glowline(np.mod(wind * 0.5 - np.arctan2(x, -y) / TAU * 1.5, 1) - 0.5, 0.05)) * step(-0.36, -0.28, y)
    color = mix(color, rgb("#8FE6D6"), step(0.1, 0.35, vein) * 0.7)
    color = mix(color, rgb("#10B5A4"), step(0.35, 0.75, vein))
    height -= vein * 0.008
    color = mix(color, rgb("#FFA41F"), step(-0.62, -0.67, y) * step(0.5, 0.56, z))
    color = pk.blush(color, p, (0.23, -0.34, 0.73), 0.085, 0.9, "#FF8F8A")
    gold = mix(np.tile(rgb("#FFA41F"), (len(p), 1)), rgb("#FFBE3C"), step(0.1, 0.6, np.sin(np.arctan2(z - 0.5, y) * 20)) * 0.8)
    sh.tint(gold, which, "Mane", color, height, rough, 0.1)
    tone = np.tile(rgb("#FFE4CC"), (len(p), 1))
    tone = mix(tone, rgb("#FFA41F"), step(-1.11, -1.09, z) * step(-1.03, -1.05, z))
    plate = step(0.18, 0.15, np.abs(np.where(np.abs(n[:, 0]) > 0.5, y + 0.02, x))) * step(-1.03, -1.01, z) * step(-0.9, -0.93, z) * step(0.6, 0.4, np.abs(n[:, 2]))
    tone = mix(tone, rgb("#12B0A0"), plate)
    sh.tint(tone, which, "Stand", color, height, rough, 0.3)
    return color, height, rough


kit.finish(sh.stand(-0.9, 0.8), sh.still, paint, body)
