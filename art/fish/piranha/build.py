"""Piranha — Джунгли водорослей, Rare. Кругленькая пиранья с выпирающей челюстью и зубками, красное брюшко, блёстки.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/piranha/build.py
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

COLORS = {"Main": "#2F9C9A", "Light": "#FF5247", "Iris": "#FFD23B"}
kit = fishkit.Kit("piranha", COLORS, OUT, 5000)

NOSE, STEM = -0.82, 0.6
for k in range(18):
    t = k / 17
    h = 0.2 + 0.38 * math.sin(math.pi * min(1, (t + 0.08) / 1.0)) ** 0.8 * (1 - 0.35 * t)
    kit.blob((0, NOSE + 0.14 + t * (STEM - NOSE - 0.14), 0.03), (h * 0.62, 0.17, h))
kit.blob((0, -0.72, -0.2), (0.24, 0.24, 0.13))  # нижняя челюсть
kit.blob((0, -0.66, 0.03), (0.23, 0.2, 0.15))
for s in (-1, 1):
    kit.blob((s * 0.18, -0.52, -0.12), (0.16, 0.18, 0.17))
    kit.fin([((s * (0.24 + 0.24 * t), -0.24 + 0.2 * t, -0.12 - 0.08 * t), 0.09 - 0.02 * t) for t in [k / 5 for k in range(6)]], 0.034, 2)
    kit.fin([((s * (0.06 + 0.05 * t), -0.04 + 0.12 * t, -0.46 - 0.12 * t), 0.085 - 0.03 * t) for t in [k / 4 for k in range(5)]], 0.03, 0)
kit.fin([((0, -0.18 + 0.34 * t, 0.5 + 0.2 * t), 0.17 - 0.09 * t) for t in [k / 7 for k in range(8)]], 0.036, 0)
kit.fin([((0, 0.26 + 0.18 * t, -0.36 - 0.12 * t), 0.13 - 0.06 * t) for t in [k / 5 for k in range(6)]], 0.034, 0)
for sz in (-1, 1):
    kit.fin([((0, STEM + 0.0 + 0.32 * t, 0.03 + sz * 0.3 * t), 0.1 + 0.01 * t) for t in [k / 6 for k in range(7)]], 0.036, 0)
body = kit.fuse("Body", tris=3850, voxel=0.0195)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.44, 0.17), {s: (s * 0.84, -0.52, 0.12) for s in (-1, 1)}, (0.14, 0.155, 0.06))
kit.smile(skin, [(x, -0.1 + 0.9 * x * x) for x in (-0.19, -0.13, -0.065, 0, 0.065, 0.13, 0.19)], 0.017)
teeth = []
for i in range(6):  # зубки торчат из нижней челюсти
    x = -0.15 + 0.06 * i
    at = fishkit.project(skin, Vector((x, -1.4, -0.115 + 0.9 * x * x)), fishkit.FRONT)
    teeth.append(kit.ellipsoid("_tooth", at + Vector((0, -0.012, 0.022)), (0.022, 0.018, 0.046), "Shine", None, 7, 4))
kit.rigid(kit.join(teeth, "Teeth"), "Body")

BONES = {"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, -0.5, 0), (0, 0.15, 0)), "Tail": ("Body", (0, 0.15, 0), (0, 1.0, 0))}


def weights(co):
    k = fishkit.smooth(0.05, 0.55, co.y)
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.24)
    rel = z + noise(p * 4, 2) * 0.05 + 0.1 * step(-0.4, 0.5, y)
    color = mix(color, rgb("#17505F"), step(0.15, 0.5, rel))
    color = mix(color, rgb(colors["Light"]), step(0.0, -0.16, rel))
    color = mix(color, rgb("#FFB04A"), pk.glowline(rel + 0.05, 0.05) * 0.7)
    u, v = y * 13, z * 13 + (np.floor(y * 13) % 2) * 0.5
    scale = np.hypot(u - np.floor(u) - 0.5, v - np.floor(v) - 0.5)
    fins = np.clip(step(0.55, 0.62, z) + step(0.62, 0.7, y) + step(-0.48, -0.54, z) + step(0.27, 0.33, np.abs(x)) * step(-0.4, -0.3, y), 0, 1)
    body_mask = (1 - fins) * step(-0.5, -0.38, y)
    height -= step(0.36, 0.48, scale) * body_mask * 0.004
    color = mix(color, rgb("#8CFFE6"), step(0.2, 0.05, scale) * body_mask * step(-0.05, 0.05, rel) * 0.7)
    color = mix(color, rgb("#D62F3A"), fins * 0.9)
    color = mix(color, rgb("#FF9A5C"), fins * (0.5 + 0.5 * np.cos((y + z) * 55)) * 0.5)
    color = pk.blush(color, p, (0.27, -0.56, -0.08), 0.08, 0.7, "#FF9FA8")
    teeth = which["Teeth"]
    color[teeth], height[teeth] = rgb("#FFFFFF"), 0
    return color, height, rough


kit.finish(BONES, weights, paint, body)
