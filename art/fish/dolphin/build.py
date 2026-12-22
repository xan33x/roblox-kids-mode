"""Dolphin — Глубокая синева, Rare. Дельфин-проказник: улыбчивый клюв, выгнутая спинка и голубые волны на боках.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/dolphin/build.py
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
kit = fishkit.Kit("dolphin", {"Main": "#5FA8E8", "Light": "#FFFFFF", "Iris": "#2F4FD0"}, OUT, 5000)
AXIS = sh.spline([(0, -0.62, 0.02), (0, -0.3, 0.1), (0, 0.06, 0.12), (0, 0.42, 0.04), (0, 0.76, -0.14)], 17)
for i, q in enumerate(AXIS):
    t = i / 16
    r = 0.25 + 0.07 * math.sin(math.pi * min(1, t * 1.5)) - 0.2 * t**1.5
    kit.blob(q, (r * 0.96, 0.13, r))
kit.blob((0, -0.62, 0.06), (0.28, 0.27, 0.27))
kit.tube([((0, -0.8, -0.05), 0.14), ((0, -1.0, -0.07), 0.095), ((0, -1.12, -0.06), 0.06)])
sh.cheeks(kit, 0.17, -0.66, -0.07, 0.14)
sh.fin(kit, (0, 0.02, 0.36), (0, 0.26, 0.68), 0.15, 0.045, 0.042)
sh.pair(kit, (0.24, -0.26, -0.08), (0.52, 0.0, -0.28), 0.115, 0.045, 0.042)
for s in (-1, 1):
    kit.fin([((s * 0.42 * t, 0.76 + 0.24 * t - 0.06 * t * t, -0.16 + 0.0 * t), 0.115 - 0.055 * t) for t in [k / 7 for k in range(8)]], 0.042, 2)
body = kit.fuse("Body", tris=4100, voxel=0.0185)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.58, 0.09), {s: (s * 0.84, -0.54, 0.06) for s in (-1, 1)}, (0.115, 0.13, 0.052))
kit.smile(skin, sh.grin(0.17, -0.09, 1.6), 0.015)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.1)
    base = np.interp(y, [q.y for q in AXIS], [q.z for q in AXIS])
    rel = z - base
    color = mix(color, rgb("#2F5FC0"), step(0.08, 0.28, rel) * 0.9)
    color = mix(color, rgb(colors["Light"]), step(-0.06, -0.14, rel + 0.02 * np.sin(y * 9)) * step(0.36, 0.3, np.abs(x)))
    curl = pk.glowline(rel - 0.02 - 0.07 * np.sin(y * 10 + 0.8), 0.022) * step(-0.46, -0.34, y) * step(0.72, 0.6, y)
    color = mix(color, rgb("#C8F4FF"), curl * 0.95)
    drops = pk.freckles(p, 0.075, 4, 0.35) * step(0.04, 0.1, rel) * step(-0.4, -0.3, y)
    color = mix(color, rgb("#C8F4FF"), drops * 0.75)
    beak = step(-0.86, -0.94, y)
    color = mix(color, rgb("#8FC8F8"), beak * step(-0.08, -0.03, z) * 0.7)
    color = mix(color, rgb("#1F3F9A"), pk.glowline(np.hypot(y - 0.0 + 0.2, x) - 0.0, 0.03) * step(0.3, 0.36, rel))
    tips = np.clip(step(0.48, 0.64, z) + step(0.38, 0.52, np.abs(x)) * step(0.3, 0.1, y) + step(0.24, 0.4, np.abs(x)) * step(0.76, 0.84, y), 0, 1)
    color = mix(color, rgb("#1F3F9A"), tips * 0.85)
    return pk.blush(color, p, (0.25, -0.76, -0.05), 0.08, 0.85), height, rough


kit.finish(sh.bones(-0.5, 0.2, 1.0), sh.bend(0.2, 0.8), paint, body)
