"""Damselfish — Риф, Common. Рыбка-ласточка: крошечный синий ромбик с лимонным хвостом.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/damselfish/build.py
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
kit = fishkit.Kit("damselfish", {"Main": "#2F6BFF", "Light": "#8FE8FF", "Iris": "#FFC93A"}, OUT, 5000)
for k in range(16):
    t = k / 15
    h = 0.16 + 0.36 * math.sin(math.pi * min(1, (t + 0.06) / 1.04)) ** 0.9
    kit.blob((0, -0.62 + 1.06 * t, 0.02), (h * 0.55, 0.15, h))
kit.blob((0, -0.62, -0.03), (0.13, 0.12, 0.12))
sh.cheeks(kit, 0.13, -0.42, -0.08, 0.16)
for z, y0, L in ((0.5, -0.14, 0.62), (-0.46, -0.02, 0.5)):  # острые плавники назад
    for k in range(4):
        t = k / 3
        kit.fin([((0, y0 + 0.36 * t + L * 0.55 * q, z * (0.78 - 0.1 * t) + (0.34 if z > 0 else -0.3) * q * (1 - 0.35 * t)), 0.1 - 0.05 * q) for q in [j / 5 for j in range(6)]], 0.034, 0)
sh.pair(kit, (0.2, -0.2, -0.06), (0.42, 0.02, -0.12), 0.085, 0.065)
sh.forked(kit, 0.5, 0.46, 0.4, 0.12, 0.045, power=1.2)
body = kit.fuse("Body", tris=4150, voxel=0.0175)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.4, 0.12), {s: (s * 0.86, -0.5, 0.08) for s in (-1, 1)}, (0.15, 0.17, 0.065))
kit.smile(skin, sh.grin(0.08, -0.06, 1.8), 0.015)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.22)
    rel = z + noise(p * 5, 2) * 0.04
    color = sh.shade(color, rel, "#1A35B8", colors["Light"], (0.1, 0.4), (-0.12, -0.36))
    d = sh.scales(y, z, 0.09)
    flank = step(-0.36, -0.26, y) * step(0.5, 0.42, y)
    color = mix(color, rgb("#6FC8FF"), step(0.24, 0.04, d) * flank * 0.75)
    height -= step(0.4, 0.52, d) * flank * 0.006
    tail = step(0.36, 0.5, y + 0.3 * np.abs(z) * (y > 0.4))
    color = mix(color, rgb("#FFE03A"), tail)
    color = mix(color, rgb("#FFF9C0"), tail * (0.5 + 0.5 * np.cos(z * 90)) * 0.5)
    crown = pk.glowline(np.hypot(y + 0.42, z - 0.36) - 0.12, 0.02) * step(0.24, 0.16, np.abs(x))
    color = mix(color, rgb("#8FF0FF"), crown * 0.8)
    return pk.blush(color, p, (0.2, -0.5, -0.08), 0.085, 0.85), height, rough


kit.finish(sh.bones(-0.4, 0.1, 0.9), sh.bend(0.05, 0.55), paint, body)
