"""Golden Dolphin — Затонувший город, Epic. Золотой дельфин в прыжке: улыбка до щёк, бирюзовые камни в бронзовой оправе.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/golden_dolphin/build.py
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
from mathutils import Vector  # noqa: E402

TAU = math.tau
kit = fishkit.Kit("golden_dolphin", {"Main": "#FFA41C", "Light": "#FFF6DC", "Iris": "#12A89A", "Gem": "#22E6CC", "Rim": "#A8401E"}, OUT, 15000)
AXIS = sh.spline([(0, -0.66, 0.02), (0, -0.34, 0.14), (0, 0.04, 0.18), (0, 0.42, 0.06), (0, 0.74, -0.2)], 17)
for i, q in enumerate(AXIS):
    t = i / 16
    r = 0.27 + 0.08 * math.sin(math.pi * min(1, t * 1.5)) - 0.21 * t**1.5
    kit.blob(q, (r * 0.96, 0.13, r))
kit.blob((0, -0.66, 0.07), (0.31, 0.29, 0.3))
kit.tube([((0, -0.86, -0.07), 0.155), ((0, -1.06, -0.09), 0.11), ((0, -1.18, -0.07), 0.075)])
sh.cheeks(kit, 0.19, -0.7, -0.08, 0.155)
sh.fin(kit, (0, 0.0, 0.42), (0, 0.34, 0.74), 0.22, 0.075, 0.055)
sh.pair(kit, (0.26, -0.26, -0.08), (0.6, 0.06, -0.32), 0.17, 0.08, 0.05)
for s in (-1, 1):
    kit.fin([((s * 0.54 * t, 0.76 + 0.32 * t - 0.12 * t * t, -0.24 - 0.02 * t), 0.17 - 0.08 * t) for t in [k / 7 for k in range(8)]], 0.05, 2)
body = kit.fuse("Body", tris=5200, voxel=0.0195)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.62, 0.11), {s: (s * 0.84, -0.54, 0.06) for s in (-1, 1)}, (0.13, 0.15, 0.056))
kit.smile(skin, sh.grin(0.2, -0.1, 1.7), 0.018)


def jewel(center, d, r, tall=1.0, deep=0.05):
    """Камень на коже: бронзовая оправа и бирюзовая капля. d — откуда смотрим."""
    d = Vector(d).normalized()
    at = skin.ray_cast(Vector(center) + d * 2, -d)[0]
    rot = fishkit.basis(d, fishkit.Z if abs(d.z) < 0.9 else Vector((0, 1, 0)))
    rims.append(kit.ellipsoid("_r", at, (r * 1.5, r * 1.5 * tall, deep), "Rim", rot, 18, 8))
    gems.append(kit.ellipsoid("_g", at + d * deep * 0.75, (r, r * tall, deep), "Gem", rot, 14, 7))


rims, gems = [], []
jewel((0, -0.62, 0.1), (0, -0.62, 0.8), 0.085, 1.3)
for i in range(9):  # ожерелье
    a = -0.35 * math.pi + i / 8 * 1.7 * math.pi
    jewel((0, -0.36, 0.13), (math.cos(a), -0.12, math.sin(a)), 0.05)
for s in (-1, 1):
    for y, z, r in ((-0.02, 0.2, 0.085), (0.24, 0.14, 0.07), (0.46, 0.04, 0.055)):
        jewel((0, y, z), (s, 0, 0.35), r)
kit.rigid(kit.join(rims, "Rim"), "Body")
kit.rigid(kit.join(gems, "Gem"), "Body")
WEIGHTS = sh.bend(0.2, 0.8)
for name in ("Rim", "Gem"):  # камни у хвоста гнутся вместе с ним
    o, _ = kit.extra_parts.pop(next(i for i, (o, _) in enumerate(kit.extra_parts) if o.name == name))
    sh.follow(kit, o, WEIGHTS)


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.1)
    rel = z - np.interp(y, [q.y for q in AXIS], [q.z for q in AXIS])
    color = mix(color, rgb("#FFCC3A"), step(0.1, 0.24, rel))
    color = mix(color, rgb(colors["Light"]), step(-0.07, -0.15, rel + 0.02 * np.sin(y * 9)) * step(0.36, 0.3, ax) * step(0.7, 0.55, y))
    wave = pk.glowline(rel - 0.02 - 0.05 * np.sin(y * 12 + 0.8), 0.03) * step(-0.3, -0.22, y) * step(0.72, 0.6, y) * step(0.05, 0.12, ax)
    color = mix(color, rgb("#FFF6C8"), wave * 0.95)
    tips = np.clip(step(0.6, 0.72, z) + step(0.4, 0.56, ax) * step(0.3, 0.1, y) + step(0.24, 0.42, ax) * step(0.72, 0.8, y), 0, 1)
    color = mix(color, rgb("#D8501A"), tips)
    beak = step(-0.94, -1.0, y) * step(-0.08, -0.04, z)
    color = mix(color, rgb("#FFD870"), beak * 0.8)
    color = pk.blush(color, p, (0.27, -0.82, -0.05), 0.085, 0.9, "#FF6F6F")
    sh.tint(sh.flat(p, colors["Rim"]), which, "Rim", color, height, rough, 0.2)
    sh.tint(mix(sh.flat(p, colors["Gem"]), rgb("#B8FFF2"), step(0.5, 0.95, n[:, 2])), which, "Gem", color, height, rough, 0.04)
    return color, height, rough


kit.finish(sh.bones(-0.5, 0.2, 1.0), WEIGHTS, paint, body)
