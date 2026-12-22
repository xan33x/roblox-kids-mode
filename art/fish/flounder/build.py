"""Flounder — Причал, Uncommon. Камбала-коврик: плоский овал, оба глаза сверху, узор колечками.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/flounder/build.py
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
kit = fishkit.Kit("flounder", {"Main": "#C9A26B", "Light": "#FFF6E6", "Iris": "#3FA0E8"}, OUT, 5000)
for k in range(15):
    t = k / 14
    w = 0.12 + 0.44 * math.sin(math.pi * min(1, (t + 0.08) / 1.06)) ** 0.8
    kit.blob((0, -0.82 + 1.36 * t, 0.02 * math.sin(t * 6)), (w, 0.15, 0.13 * (0.6 + 0.5 * math.sin(math.pi * t))))
for s in (-1, 1):  # волнистая бахрома по краю
    for k in range(13):
        t = k / 12
        w = 0.2 + 0.44 * math.sin(math.pi * min(1, (t + 0.06) / 1.05)) ** 0.8
        kit.fin([((s * (w - 0.1 + 0.16 * q), -0.6 + 1.1 * t, 0.045 * math.sin(k * 1.9) * q), 0.07) for q in (0, 0.5, 1)], 0.03, 2)
    kit.blob((s * 0.15, -0.5, 0.13), (0.15, 0.16, 0.12))
    kit.blob((s * 0.2, -0.72, -0.01), (0.13, 0.13, 0.09))
for x in (-0.16, 0, 0.16):
    kit.fin([((x * t, 0.56 + 0.34 * t, 0.0), 0.09 + 0.035 * t) for t in [k / 5 for k in range(6)]], 0.034, 2)
sh.pair(kit, (0.2, -0.16, 0.11), (0.38, 0.04, 0.24), 0.065, 0.05, 0.032, 2, 5)
body = kit.fuse("Body", tris=4100, voxel=0.0185)
skin = fishkit.bvh(body)
kit.many_eyes(skin, {s: ((s * 0.15, -0.5, 0.12), (s * 0.3, -0.66, 0.66)) for s in (-1, 1)}, (0.115, 0.125, 0.05), far=0.7)
kit.smile(skin, sh.grin(0.16, -0.02, 1.0), 0.017)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.5)
    color = mix(color, rgb("#8F6B45"), step(-0.1, 0.5, noise(p * 6, 3)) * 0.7)
    color = mix(color, rgb("#EBCB96"), step(-0.1, -0.5, noise(p * 6, 3)) * 0.6)
    top = step(-0.25, 0.1, n[:, 2])
    for cx, cy, r in ((0, 0.02, 0.1), (-0.27, -0.12, 0.075), (0.27, -0.06, 0.08), (-0.2, 0.26, 0.075), (0.22, 0.3, 0.065), (0, 0.42, 0.055), (0.36, 0.14, 0.05), (-0.38, 0.1, 0.05)):
        d = np.hypot(x - cx, y - cy)
        color = mix(color, rgb("#2F9FE0"), pk.glowline(d - r, 0.018) * top)
        color = mix(color, rgb("#FFE9A8"), step(r * 0.55, r * 0.3, d) * top)
    edge = np.abs(x) - (0.12 + 0.44 * np.clip(np.sin(np.pi * np.clip((y + 0.94) / 1.44, 0, 1)), 0, 1) ** 0.8)
    frill = np.clip(step(-0.02, 0.05, edge) * step(-0.72, -0.6, y) + step(0.56, 0.66, y), 0, 1)
    color = sh.stripes(color, height, frill, np.arctan2(y, np.abs(x)) * 50, "#E0A050", "#FFF0C0")
    color = mix(color, rgb(colors["Light"]), (1 - top) * (1 - frill))
    return pk.blush(color, p, (0.28, -0.76, 0.03), 0.08, 0.85), height, rough


kit.finish(sh.bones(-0.5, 0.2, 1.0), sh.bend(0.15, 0.7), paint, body)
