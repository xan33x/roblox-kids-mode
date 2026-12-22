"""Squid — Глубокая синева, Uncommon. Кальмар-ракета: острый колпак со стрелкой и метёлка щупалец позади улыбки.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/squid/build.py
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
kit = fishkit.Kit("squid", {"Main": "#FF6F7F", "Light": "#FFF0F0", "Iris": "#2F6FFF"}, OUT, 5000)
for k in range(15):  # колпак вверх
    t = k / 14
    r = 0.3 * (1 - t**2.2) ** 0.6 + 0.02 if t < 1 else 0.03
    kit.blob((0, 0.05 + 0.1 * t, 0.12 + 0.95 * t), (r, r, 0.09))
kit.blob((0, 0.0, 0.0), (0.33, 0.31, 0.27))
sh.cheeks(kit, 0.2, -0.17, -0.06, 0.15)
for s in (-1, 1):  # стрелка на макушке
    for k in range(5):
        t = k / 4
        kit.fin([((s * (0.06 + (0.42 - 0.34 * t) * q), 0.13, 0.66 + 0.36 * t - 0.05 * q), 0.08) for q in (0, 0.5, 1)], 0.036, 1)
for k in range(8):
    a = (k + 0.5) / 8 * TAU
    c, s = math.cos(a), math.sin(a)
    L = 0.52 + 0.07 * (k % 2)
    kit.tube([(q, 0.085 - 0.006 * i) for i, q in enumerate(sh.spline([(c * 0.17, s * 0.16, -0.14), (c * 0.28, s * 0.26, -0.16 - L * 0.5), (c * (0.24 + 0.1 * (k % 2)), s * 0.24, -0.16 - L), (c * 0.38, s * 0.36, -0.1 - L)], 9))])
for s in (-1, 1):  # два длинных с ладошками
    kit.tube([(q, 0.05) for q in sh.spline([(s * 0.12, -0.12, -0.14), (s * 0.3, -0.3, -0.5), (s * 0.42, -0.34, -0.82)], 8)])
    kit.blob((s * 0.44, -0.35, -0.92), (0.085, 0.05, 0.14))
body = kit.fuse("Body", tris=4150, voxel=0.0185, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, 0.0, 0.08), {s: (s * 0.6, -0.8, 0.04) for s in (-1, 1)}, (0.135, 0.15, 0.06))
kit.smile(skin, sh.grin(0.08, -0.1, 2.4), 0.015)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.16)
    color = mix(color, rgb("#D83F8F"), step(0.2, 1.0, z) * 0.85)
    color = mix(color, rgb("#FFB08F"), step(0.2, -0.1, z) * step(-0.3, -0.1, z) * 0.5)
    dots = pk.freckles(p, 0.105, 5, 0.65) * step(0.18, 0.3, z)
    color = mix(color, rgb("#FFE0A0"), dots * 0.9)
    ring = pk.glowline(z - 0.27, 0.025)
    color = mix(color, rgb("#FFF0F0"), ring * 0.9)
    arms = step(-0.18, -0.28, z)
    color = mix(color, rgb("#FFC0C8"), arms * step(-1.0, -0.2, z) * 0.7)
    cups = pk.freckles(p, 0.065, 3, 0.95) * arms * step(0.1, -0.2, n[:, 1])
    color = mix(color, rgb("#FFFFFF"), cups * 0.9)
    height += cups * 0.006
    fin = step(0.2, 0.28, np.abs(x)) * step(0.55, 0.62, z)
    color = mix(color, rgb("#8F4FFF"), fin * step(0.2, 0.45, np.abs(x)))
    palm = step(-0.76, -0.82, z) * step(0.32, 0.37, np.abs(x))
    color = mix(color, rgb("#8F4FFF"), palm * 0.9)
    return pk.blush(color, p, (0.27, -0.27, -0.05), 0.085, 0.85, "#FF3F6F"), height, rough


def weights(co):
    k = 1 - fishkit.smooth(-0.8, -0.12, co.z)
    return {"Body": 1 - k, "Tail": k}


kit.finish(sh.octo_bones(), weights, paint, body)
