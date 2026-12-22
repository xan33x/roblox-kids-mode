"""Mako Shark — Глубокая синева, Epic. Акула-гонщик: острый нос, хвост-полумесяц и огненные гоночные полосы.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/mako_shark/build.py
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
kit = fishkit.Kit("mako_shark", {"Main": "#2F4FE0", "Light": "#FFFFFF", "Iris": "#FF5F3C"}, OUT, 15000)
sh.trunk(kit, -0.86, 0.9, 0.12, 0.29, 0.6, 0.92, 0, 0.12)
kit.tube([((0, -0.7, 0.04), 0.27), ((0, -0.98, 0.05), 0.16), ((0, -1.22, 0.06), 0.05)])
sh.cheeks(kit, 0.2, -0.6, -0.08, 0.18)
sh.pair(kit, (0.28, -0.28, -0.12), (0.8, 0.16, -0.3), 0.15, 0.045, 0.042, 2, 10)
sh.pair(kit, (0.12, 0.44, -0.14), (0.24, 0.6, -0.22), 0.07, 0.035)
sh.fin(kit, (0, -0.1, 0.32), (0, 0.2, 0.78), 0.18, 0.045, 0.044, 0, 10)
sh.fin(kit, (0, 0.6, 0.12), (0, 0.74, 0.24), 0.065, 0.03)
sh.forked(kit, 0.9, 0.36, 0.58, 0.14, 0.05, power=1.7, thick=0.042)
for s in (-1, 1):
    kit.blob((s * 0.13, 0.78, 0.0), (0.075, 0.2, 0.035))
body = kit.fuse("Body", tris=7000, voxel=0.0185)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.56, 0.12), {s: (s * 0.84, -0.52, 0.14) for s in (-1, 1)}, (0.135, 0.14, 0.058))
kit.smile(skin, sh.grin(0.2, -0.13, 1.0), 0.018)
sh.teeth(kit, skin, [(x, -0.16 + 1.0 * x * x) for x in (-0.15, -0.09, -0.03, 0.03, 0.09, 0.15)], (0.02, 0.018, 0.042))


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.08)
    rel = z + noise(p * 3, 5) * 0.02
    color = mix(color, rgb("#141F6F"), step(0.08, 0.3, rel))
    color = mix(color, rgb(colors["Light"]), step(-0.02, -0.07, rel) * step(0.92, 0.8, y))
    for off, tint in ((0.045, "#FF4F2F"), (0.0, "#FFC22E")):  # гоночные полосы
        line = z - 0.05 - off - 0.05 * np.sin(y * 5 + 1.2)
        tail = step(0.021, 0.013, np.abs(line)) * step(-0.36, -0.28, y) * step(0.82, 0.74, y)
        color = mix(color, rgb(tint), tail)
    lick = step(0.0, 0.25, np.sin(y * 38) * 0.5 + 0.5 - (z - 0.14) * 7) * step(0.12, 0.14, z) * step(0.3, 0.22, z) * step(-0.32, -0.24, y) * step(0.6, 0.5, y)
    color = mix(color, rgb("#FF4F2F"), lick * 0.9)
    for k in range(4):
        gill = pk.glowline(y + 0.42 - k * 0.055 - z * 0.25, 0.01) * step(0.17, 0.11, np.abs(z)) * step(0.14, 0.22, ax)
        color = mix(color, rgb("#0F1A5A"), gill * 0.85)
        height -= gill * 0.008
    tips = np.clip(step(0.58, 0.72, z) * step(0.6, 0.4, y) + step(0.6, 0.76, ax) + step(0.34, 0.52, np.abs(z)) * step(0.95, 1.05, y), 0, 1)
    color = mix(color, rgb("#FF4F2F"), tips)
    color = mix(color, rgb("#FFC22E"), step(0.5, 1.0, tips) * step(0.5, 0.56, np.abs(z)) * step(1.05, 1.15, y))
    color = pk.blush(color, p, (0.33, -0.7, -0.07), 0.085, 0.75)
    sh.white(which, "Teeth", color, height)
    return color, height, rough


kit.finish(sh.bones(-0.6, 0.3, 1.25), sh.bend(0.1, 0.85), paint, body)
