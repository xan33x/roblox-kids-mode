"""Blue Whale — Глубокая синева, Legendary. Синий кит: самый большой и добрый, с фонтаном и картой звёзд-пятен.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/blue_whale/build.py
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
kit = fishkit.Kit("blue_whale", {"Main": "#3F7FD8", "Light": "#EAF6FF", "Iris": "#1F4FA8", "Water": "#8FE4FF"}, OUT, 15000)
for k in range(24):
    t = k / 23
    r = 0.24 + 0.14 * math.sin(math.pi * min(1, t * 1.25 + 0.06)) - 0.25 * max(0, t - 0.45) ** 1.1
    kit.blob((0, -1.1 + 2.1 * t, 0.02 - 0.03 * math.sin(t * 3)), (max(0.06, r * 1.08), 0.16, max(0.055, r * 0.9)))
kit.blob((0, -1.0, 0.0), (0.36, 0.34, 0.26))
kit.blob((0, -0.94, -0.16), (0.36, 0.42, 0.18))
sh.cheeks(kit, 0.27, -0.78, -0.12, 0.17)
sh.pair(kit, (0.34, -0.36, -0.18), (0.72, 0.02, -0.34), 0.12, 0.055, 0.046, 2, 9)
sh.fin(kit, (0, 0.5, 0.16), (0, 0.64, 0.3), 0.09, 0.04)
for s in (-1, 1):
    kit.fin([((s * 0.62 * t, 1.0 + 0.24 * t - 0.12 * t * t, 0.0 + 0.1 * t), 0.15 - 0.07 * t) for t in [k / 9 for k in range(10)]], 0.046, 2)
body = kit.fuse("Body", tris=7000, voxel=0.0205)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.76, 0.0), {s: (s * 0.9, -0.42, 0.0) for s in (-1, 1)}, (0.1, 0.112, 0.048))
kit.smile(skin, sh.grin(0.27, -0.1, 0.7), 0.018)
top = skin.ray_cast(Vector((0, -0.6, 3)), Vector((0, 0, -1)))[0]
kit.tube([(top - Vector((0, 0, 0.03)), 0.055), (top + Vector((0, 0, 0.3)), 0.075)], "Water")
for k in range(7):  # фонтан
    a = k / 7 * TAU
    pts = sh.spline([top + Vector((0, 0, 0.26)), top + Vector((math.cos(a) * 0.15, math.sin(a) * 0.15, 0.48)), top + Vector((math.cos(a) * 0.32, math.sin(a) * 0.32, 0.4)), top + Vector((math.cos(a) * 0.38, math.sin(a) * 0.38, 0.22))], 9)
    kit.tube([(q, 0.055 - 0.002 * i) for i, q in enumerate(pts)], "Water")
    kit.blob(pts[-1], (0.065, 0.065, 0.075), None, "Water")
kit.rigid(kit.fuse("Water", tris=1700, voxel=0.0165, smooth_iterations=2, group="Water", mat="Water"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    color = mix(color, rgb("#1F4FA8"), step(0.0, 0.3, z + noise(p * 3, 4) * 0.08) * 0.8)
    belly = step(-0.1, -0.16, z + 0.12 * np.clip(y - 0.1, 0, 1)) * step(0.5, 0.3, y) * step(0.44, 0.38, ax)
    color = mix(color, rgb(colors["Light"]), belly)
    groove = pk.glowline(np.sin(x * 46), 0.3) * belly
    color = mix(color, rgb("#7FB0E8"), groove * 0.75)
    height -= groove * 0.011
    mottled = pk.freckles(p, 0.15, 5, 0.75) * (1 - belly) * step(-0.72, -0.58, y)
    color = mix(color, rgb("#8FC8FF"), mottled * 0.6)
    stars = pk.freckles(p, 0.085, 8, 0.35) * (1 - belly) * step(-0.05, 0.03, z)
    color = mix(color, rgb("#FFFFFF"), stars * 0.85)
    tips = np.clip(step(0.52, 0.7, ax) + step(0.3, 0.5, ax) * step(0.96, 1.05, y), 0, 1)
    color = mix(color, rgb("#A8DCFF"), tips * 0.8)
    color = pk.blush(color, p, (0.4, -0.88, -0.1), 0.09, 0.8)
    tone = mix(np.tile(rgb("#6FD4FF"), (len(p), 1)), rgb("#FFFFFF"), step(-0.1, 0.8, n[:, 2]) * 0.85)
    sh.tint(tone, which, "Water", color, height, rough, 0.04)
    return color, height, rough


kit.finish(sh.bones(-0.8, 0.3, 1.4), sh.bend(0.3, 1.0), paint, body)
