"""Cuttlefish — Риф, Epic. Каракатица-хамелеон: юбка-волна, пучок щупалец впереди, переливы по мантии.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/cuttlefish/build.py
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
kit = fishkit.Kit("cuttlefish", {"Main": "#FF7FB0", "Light": "#FFF2E0", "Iris": "#4F5FFF"}, OUT, 15000)
for k in range(15):
    t = k / 14
    r = 0.2 + 0.2 * math.sin(math.pi * min(1, t * 0.86 + 0.18))
    kit.blob((0, -0.3 + 1.2 * t, 0.03), (r * 1.08, 0.15, r * 0.82))
kit.blob((0, -0.42, 0.02), (0.31, 0.27, 0.27))
sh.cheeks(kit, 0.22, -0.52, -0.07, 0.15)
for s in (-1, 1):
    for k in range(19):
        t = k / 18
        w = 0.24 + 0.22 * math.sin(math.pi * min(1, t * 0.86 + 0.14))
        kit.fin([((s * (w - 0.08 + 0.21 * q), -0.16 + 1.12 * t, 0.07 * math.sin(k * 1.35) * q), 0.075) for q in (0, 0.5, 1)], 0.034, 2)
ARMS = []
for k in range(8):  # щупальца вперёд пучком
    a = (k + 0.5) / 8 * TAU
    c, s = math.cos(a), math.sin(a)
    L = 0.5 + 0.08 * (k % 2)
    pts = sh.spline([(c * 0.13, -0.6, -0.03 + s * 0.1), (c * 0.2, -0.6 - L * 0.45, -0.05 + s * 0.16), (c * 0.24, -0.6 - L * 0.85, -0.04 + s * 0.22 + 0.05), (c * 0.2, -0.6 - L, 0.06 + s * 0.24)], 9)
    kit.tube([(q, 0.085 - 0.0062 * i) for i, q in enumerate(pts)])
    ARMS.append(pts)
body = kit.fuse("Body", tris=8600, voxel=0.0175, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.4, 0.08), {s: (s * 0.92, -0.32, 0.12) for s in (-1, 1)}, (0.135, 0.14, 0.055))


def paint(which, p, n, colors):
    x, y, z = p.T
    ax = np.abs(x)
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    wave = np.sin(y * 15 + np.sin(x * 9) * 1.4 + noise(p * 4, 3) * 1.5)
    tone = mix(mix(np.tile(rgb("#FF8F5C"), (len(p), 1)), rgb("#FF5FA8"), step(-0.6, 0.0, wave)), rgb("#8F5BFF"), step(0.1, 0.8, wave))
    mantle = step(-0.32, -0.2, y) * step(-0.25, 0.1, n[:, 2])
    color = color * (1 - mantle[:, None]) + tone * mantle[:, None]
    glow = pk.glowline(wave, 0.14) * mantle
    color = mix(color, rgb("#7FFFF0"), glow * 0.9)
    height += glow * 0.005
    w = 0.24 + 0.22 * np.sin(np.pi * np.clip((y + 0.16) / 1.12 * 0.86 + 0.14, 0, 1))
    skirt = step(w - 0.03, w + 0.05, ax) * step(-0.28, -0.18, y)
    color = mix(color, rgb("#4FE0E8"), skirt)
    color = mix(color, rgb("#F0FFFF"), skirt * step(w + 0.1, w + 0.17, ax))
    color = mix(color, rgb(colors["Light"]), step(-0.2, -0.6, n[:, 2]) * step(-0.3, -0.2, y) * (1 - skirt))
    arms = step(-0.66, -0.76, y)
    color = mix(color, rgb("#FF9FC0"), arms)
    color = mix(color, rgb("#8F5BFF"), arms * step(0.1, 0.6, np.sin(y * 44)) * 0.75)
    color = mix(color, rgb("#FFE6A0"), pk.freckles(p, 0.09, 6, 0.5) * step(-0.2, -0.3, y) * (1 - arms) * 0.8)
    return pk.blush(color, p, (0.3, -0.6, -0.06), 0.085, 0.8), height, rough


kit.finish(sh.bones(-0.4, 0.4, 1.1), sh.bend(0.4, 0.95), paint, body)
