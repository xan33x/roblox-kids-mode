"""Sunfish — Глубокая синева, Rare. Рыба-луна: гигантский диск без хвоста, два весла-плавника и вечное удивление.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/sunfish/build.py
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
kit = fishkit.Kit("sunfish", {"Main": "#A8B8D0", "Light": "#FFFFFF", "Iris": "#5FA8FF"}, OUT, 5000)
for k in range(17):
    t = k / 16
    h = 0.14 + 0.5 * math.sin(math.pi * min(1, t * 0.86 + 0.06)) ** 0.8
    kit.blob((0, -0.76 + 1.22 * t, 0.0), (0.1 + 0.16 * math.sin(math.pi * min(1, t * 0.9 + 0.12)), 0.14, h))
kit.blob((0, -0.78, -0.02), (0.13, 0.12, 0.12))
sh.cheeks(kit, 0.15, -0.5, -0.1, 0.17)
for s in (1, -1):  # вёсла
    pts = sh.spline([(0, 0.24, 0.42 * s), (0, 0.36, 0.76 * s), (0, 0.5, 1.1 * s)], 9)
    kit.fin([(q, 0.2 - 0.013 * i) for i, q in enumerate(pts)], 0.05, 0)
for k in range(9):  # волнистый руль вместо хвоста
    a = -1.05 + 2.1 * k / 8
    kit.fin([((0, 0.36 + (0.2 + 0.04 * (k % 2)) * q * math.cos(a) + 0.1 * math.cos(a), 0.5 * math.sin(a) * (1 + 0.1 * q)), 0.1) for q in (0, 0.5, 1)], 0.04, 0)
sh.pair(kit, (0.22, -0.14, 0.0), (0.4, -0.02, 0.08), 0.085, 0.075, 0.036, 1, 5)
body = kit.fuse("Body", tris=4150, voxel=0.0205)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.44, 0.14), {s: (s * 0.9, -0.42, 0.04) for s in (-1, 1)}, (0.13, 0.15, 0.055))


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.42)
    r = np.hypot(y + 0.1, z)
    color = mix(color, rgb("#6F86B0"), step(0.2, 0.62, r + 0.12 * noise(p * 4, 3)) * 0.8)
    color = mix(color, rgb("#FFF6E0"), step(0.0, -0.35, z + 0.4 * (y + 0.2)) * step(0.6, 0.45, r) * 0.7)
    crater = pk.freckles(p, 0.17, 5, 0.6) * step(-0.5, -0.36, y)
    color = mix(color, rgb("#DCE8F8"), crater * 0.8)
    height -= crater * 0.012
    glow = pk.glowline(r - 0.55, 0.035) * step(0.66, 0.55, np.abs(z))
    color = mix(color, rgb("#FFFFFF"), glow * 0.4)
    oar = step(0.56, 0.68, np.abs(z))
    color = mix(color, rgb("#4F6FA8"), oar)
    color = mix(color, rgb("#BFE0FF"), step(0.96, 1.14, np.abs(z)))
    rudder = step(0.44, 0.52, y) * step(0.62, 0.54, np.abs(z))
    color = sh.stripes(color, height, rudder, np.arctan2(z, y) * 34, "#4F6FA8", "#BFE0FF")
    lips = step(-0.8, -0.86, y)
    color = mix(color, rgb("#FFB0B8"), lips * 0.9)
    mouth = pk.near(p, (0, -0.92, -0.02), (0.055, 0.08, 0.05))
    color = mix(color, rgb("#5A3048"), step(0.4, 0.62, mouth))
    return pk.blush(color, p, (0.23, -0.6, -0.1), 0.095, 0.85), height, rough


kit.finish(sh.bones(-0.4, 0.2, 0.8), sh.bend(0.3, 0.7), paint, body)
