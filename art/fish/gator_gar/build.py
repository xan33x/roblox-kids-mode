"""Gator Gar — Джунгли водорослей, Legendary. Панцирная щука с крокодильей пастью, золотые щитки на спине.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/gator_gar/build.py
Остальное — в art/fish/fishkit.py и art/fish/paintkit.py.
"""

import math
import os
import sys

OUT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(OUT, ".."))
import fishkit  # noqa: E402
import numpy as np  # noqa: E402
import paintkit as pk  # noqa: E402
from fishkit import mix, noise, rgb, step  # noqa: E402
from mathutils import Vector  # noqa: E402

TAU = math.tau

COLORS = {"Main": "#4F9A4A", "Light": "#FFF0B8", "Iris": "#FF8A1F"}
kit = fishkit.Kit("gator_gar", COLORS, OUT, 15000)

NOSE, STEM = -0.6, 0.86
for k in range(20):
    t = k / 19
    h = 0.17 + 0.19 * math.sin(math.pi * min(1, (t + 0.2) / 1.15)) * (1 - 0.4 * t)
    kit.blob((0, NOSE + t * (STEM - NOSE), 0), (h * 1.1, 0.18, h))
kit.blob((0, -0.62, 0.05), (0.34, 0.3, 0.25))
for k in range(10):  # пасть: верх и низ с просветом
    t = k / 9
    w = 0.25 - 0.1 * t + 0.05 * step(0.8, 1.0, np.float32(t))
    kit.blob((0, -0.78 - 0.5 * t, 0.045 + 0.01 * t), (float(w), 0.09, 0.085))
    kit.blob((0, -0.76 - 0.46 * t, -0.13 - 0.035 * t), (float(w) * 0.92, 0.09, 0.06))
for s in (-1, 1):
    kit.blob((s * 0.09, -1.27, 0.13), (0.055, 0.06, 0.05))
    kit.blob((s * 0.19, -0.58, 0.25), (0.13, 0.15, 0.12))
    kit.blob((s * 0.25, -0.58, -0.08), (0.14, 0.18, 0.14))
    kit.fin([((s * (0.3 + 0.32 * t), -0.2 + 0.24 * t, -0.14 - 0.08 * t), 0.12 - 0.035 * t) for t in [k / 6 for k in range(7)]], 0.042, 2)
    kit.fin([((s * (0.16 + 0.18 * t), 0.42 + 0.14 * t, -0.16 - 0.06 * t), 0.085 - 0.02 * t) for t in [k / 4 for k in range(5)]], 0.036, 2)
    for k in range(8):  # два ряда щитков
        y = -0.3 + 0.15 * k
        kit.tube([((s * 0.13, y, 0.3 - 0.012 * k), 0.075), ((s * 0.15, y + 0.05, 0.42 - 0.02 * k), 0.022)])
kit.fin([((0, 0.62 + 0.16 * t, 0.2 + 0.16 * t), 0.12 - 0.045 * t) for t in [k / 5 for k in range(6)]], 0.036, 0)
kit.fin([((0, 0.62 + 0.16 * t, -0.18 - 0.12 * t), 0.1 - 0.04 * t) for t in [k / 5 for k in range(6)]], 0.036, 0)
kit.fin([((0, STEM + 0.38 * t, 0.02 + 0.06 * t), 0.15 + 0.09 * math.sin(math.pi * min(1, t * 0.8))) for t in [k / 7 for k in range(8)]], 0.04, 0)
body = kit.fuse("Body", tris=8200, voxel=0.018, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.52, 0.22), {s: (s * 0.74, -0.6, 0.26) for s in (-1, 1)}, (0.125, 0.14, 0.055))
teeth = []
for s in (-1, 1):
    for k in range(7):
        t = k / 6
        x = s * (0.215 - 0.085 * t)
        teeth.append(kit.ellipsoid("_tooth", (x, -0.8 - 0.44 * t, -0.03 if k % 2 else -0.085), (0.024, 0.026, 0.05), "Shine", None, 8, 5))
kit.rigid(kit.join(teeth, "Teeth"), "Body")

BONES = {"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, -0.5, 0), (0, 0.2, 0)), "Tail": ("Body", (0, 0.2, 0), (0, 1.3, 0))}


def weights(co):
    k = fishkit.smooth(0.05, 0.75, co.y)
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.34)
    rel = z + noise(p * 4, 3) * 0.05
    color = mix(color, rgb("#1F5B44"), step(0.02, 0.26, rel))
    color = mix(color, rgb(colors["Light"]), step(-0.09, -0.17, rel) * step(0.4, 0.34, np.abs(x)))
    inside = step(-0.72, -0.78, y) * step(0.0, 0.35, np.abs(n[:, 2])) * step(-0.0, -0.03, z) * step(-0.12, -0.1, z)
    color = mix(color, rgb("#E8596B"), inside * 0.9)
    u, v = y * 9 + z * 4.5, y * 9 - z * 4.5  # ромбы ганоидной чешуи
    d = np.maximum(np.abs(np.mod(u, 1) - 0.5), np.abs(np.mod(v, 1) - 0.5))
    flank = step(-0.45, -0.32, y) * step(0.95, 0.8, y) * step(-0.12, -0.04, rel) * step(0.4, 0.34, np.abs(x))
    color = mix(color, rgb("#143F33"), step(0.4, 0.48, d) * flank * 0.8)
    color = mix(color, rgb("#A9E06B"), step(0.24, 0.08, d) * flank * 0.6)
    height -= step(0.38, 0.48, d) * flank * 0.008
    scutes = step(0.31, 0.37, z + 0.1 * np.clip(y, 0, 1)) * step(-0.42, -0.36, y) * step(0.95, 0.85, y)
    color = mix(color, rgb("#FFC22E"), scutes)
    rough = np.where(scutes > 0.5, 0.18, rough)
    fins = np.clip(step(0.38, 0.45, np.abs(x)) + step(0.92, 1.0, y), 0, 1)
    color = mix(color, rgb("#FF9A2E"), fins * 0.9)
    color = mix(color, rgb("#FFE07A"), fins * (0.5 + 0.5 * np.cos((y + z * 0.6) * 60)) * 0.55)
    color = pk.blush(color, p, (0.36, -0.68, -0.05), 0.09, 0.8, "#FF8C7A")
    teeth = which["Teeth"]
    color[teeth], height[teeth] = rgb("#FFFFFF"), 0
    return color, height, rough


kit.finish(BONES, weights, paint, body)
