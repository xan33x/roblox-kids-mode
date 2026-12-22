"""Clownfish — Риф, Common. Рыжая рыба-клоун: три белые полосы с тёмной каймой, круглые плавники.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/clownfish/build.py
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

COLORS = {"Main": "#FF7A1F", "Light": "#FFFFFF", "Iris": "#7A4BE0"}
kit = fishkit.Kit("clownfish", COLORS, OUT, 5000)

NOSE, STEM = -0.92, 0.68
for k in range(18):
    t = k / 17
    h = 0.16 + 0.36 * math.sin(math.pi * min(1, (t + 0.1) / 1.0)) ** 0.8 * (1 - 0.42 * t)
    kit.blob((0, NOSE + 0.14 + t * (STEM - NOSE - 0.14), 0), (h * 0.74, 0.19, h))
for s in (-1, 1):
    kit.blob((s * 0.17, -0.6, -0.1), (0.17, 0.19, 0.16))
    kit.fin([((s * (0.24 + 0.24 * t), -0.24 + 0.16 * t, -0.08 - 0.04 * t), 0.08 + 0.08 * math.sin(math.pi * min(1, t * 0.9))) for t in [k / 5 for k in range(6)]], 0.032, 1)
    kit.fin([((s * (0.06 + 0.05 * t), -0.06 + 0.14 * t, -0.42 - 0.12 * t), 0.09 - 0.02 * t) for t in [k / 4 for k in range(5)]], 0.03, 0)
kit.blob((0, -0.9, -0.06), (0.12, 0.07, 0.055))
kit.blob((0, -0.88, -0.14), (0.1, 0.07, 0.05))
kit.fin([((0, -0.3 + 0.4 * t, 0.44 + 0.07 * math.sin(math.pi * t)), 0.12) for t in [k / 7 for k in range(8)]], 0.032, 0)
kit.fin([((0, 0.2 + 0.26 * t, 0.34 + 0.02 * math.sin(math.pi * t)), 0.11 - 0.02 * t) for t in [k / 5 for k in range(6)]], 0.032, 0)
kit.fin([((0, 0.18 + 0.24 * t, -0.32 - 0.02 * math.sin(math.pi * t)), 0.1 - 0.02 * t) for t in [k / 5 for k in range(6)]], 0.032, 0)
for sz in (-1, 0, 1):
    kit.fin([((0, STEM + 0.02 + 0.28 * t, sz * 0.15 * t), 0.09 + 0.05 * t) for t in [k / 5 for k in range(6)]], 0.034, 0)
body = kit.fuse("Body", tris=4150, voxel=0.019)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.56, 0.12), {s: (s * 0.8, -0.58, 0.1) for s in (-1, 1)}, (0.14, 0.16, 0.06))
kit.smile(skin, [(x, -0.13 + 1.6 * x * x) for x in (-0.1, -0.065, -0.03, 0, 0.03, 0.065, 0.1)], 0.015)

BONES = {"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, -0.6, 0), (0, 0.15, 0)), "Tail": ("Body", (0, 0.15, 0), (0, 1.1, 0))}


def weights(co):
    k = fishkit.smooth(0.0, 0.6, co.y)
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.34)
    color = mix(color, rgb("#E8480F"), step(0.1, 0.45, z) * 0.6)
    color = mix(color, rgb("#FFB25C"), step(-0.12, -0.4, z) * 0.7)
    fins = np.clip(step(0.45, 0.5, np.abs(z)) + step(0.27, 0.32, np.abs(x)) * step(-0.35, -0.28, y) + step(0.68, 0.74, y), 0, 1)
    ray = 0.5 + 0.5 * np.cos(np.arctan2(z, y - 0.3) * 40)
    height += fins * ray * 0.005
    color = mix(color, rgb("#FFA24A"), fins * ray * 0.5)
    wob = 0.03 * np.sin(z * 9)
    for c, w in ((-0.33, 0.085), (0.13, 0.095), (0.6, 0.05)):  # белые полосы с тёмной каймой
        d = np.abs(y - c - wob - 0.05 * np.cos(z * 4) * (c < 0))
        color = mix(color, rgb("#22182B"), step(w + 0.045, w + 0.025, d))
        color = mix(color, rgb(colors["Light"]), step(w + 0.008, w - 0.008, d))
    rim = np.clip(step(0.545, 0.565, np.abs(z)) + step(0.98, 1.0, np.hypot(y, z)) * step(0.6, 0.7, y) + step(0.53, 0.55, np.abs(x)), 0, 1)
    color = mix(color, rgb("#22182B"), rim)
    color = pk.blush(color, p, (0.26, -0.64, -0.12), 0.09, 0.8, "#FF5F6E")
    return color, height, rough


kit.finish(BONES, weights, paint, body)
