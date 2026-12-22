"""Mudskipper — Джунгли водорослей, Common. Илистый прыгун: глаза на макушке, плавники-лапки, парус на спине.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/mudskipper/build.py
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

COLORS = {"Main": "#A9825A", "Light": "#FFEBC8", "Iris": "#3FC6B0"}
kit = fishkit.Kit("mudskipper", COLORS, OUT, 5000)

NOSE, STEM = -0.95, 0.75
for k in range(18):
    t = k / 17
    h = 0.12 + 0.24 * math.sin(math.pi * min(1, (t + 0.2) / 1.1)) ** 0.9 * (1 - 0.5 * t)
    kit.blob((0, NOSE + 0.16 + t * (STEM - NOSE - 0.16), 0.02 * math.cos(t * 5)), (h * 1.02, 0.19, h))
kit.blob((0, -0.74, 0.02), (0.31, 0.28, 0.25))
for s in (-1, 1):
    kit.blob((s * 0.2, -0.76, -0.09), (0.16, 0.18, 0.13))
    kit.blob((s * 0.15, -0.7, 0.27), (0.14, 0.15, 0.15))
    kit.tube([((s * 0.24, -0.36, -0.1), 0.11), ((s * 0.44, -0.36, -0.2), 0.09)])
    kit.fin([((s * (0.44 + 0.2 * t), -0.38 - 0.02 * t, -0.21 - 0.09 * t), 0.085 + 0.04 * t) for t in [k / 5 for k in range(6)]], 0.04, 2)
for k in range(9):
    t = k / 8
    kit.fin([((0, -0.32 + 0.4 * t, 0.22 + (0.2 + 0.2 * math.sin(math.pi * min(1, t * 0.8 + 0.3))) * q), 0.075) for q in (0, 0.33, 0.66, 1)], 0.03, 0)
kit.fin([((0, 0.3 + 0.28 * t, 0.17 + 0.03 * math.sin(math.pi * t)), 0.085) for t in [k / 5 for k in range(6)]], 0.03, 0)
kit.fin([((0, 0.7 + 0.32 * t, 0.0), 0.11 + 0.07 * math.sin(math.pi * min(1, t * 0.8))) for t in [k / 6 for k in range(7)]], 0.034, 0)
body = kit.fuse("Body", tris=4100, voxel=0.019)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.62, 0.27), {s: (s * 0.42, -0.85, 0.24) for s in (-1, 1)}, (0.115, 0.13, 0.05))
kit.smile(skin, [(x, -0.09 + 0.75 * x * x) for x in (-0.2, -0.14, -0.07, 0, 0.07, 0.14, 0.2)], 0.016)

BONES = {"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, -0.7, 0), (0, 0.15, 0)), "Tail": ("Body", (0, 0.15, 0), (0, 1.1, 0))}


def weights(co):
    k = fishkit.smooth(0.05, 0.65, co.y)
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.3)
    color = mix(color, rgb("#6B4F3A"), step(0.0, 0.3, z + noise(p * 4, 2) * 0.1) * 0.8)
    color = mix(color, rgb(colors["Light"]), step(-0.06, -0.18, z) * step(0.32, 0.26, np.abs(x)))
    band = step(0.3, 0.8, np.sin(y * 17 + z * 6)) * step(-0.12, 0.0, z) * step(-0.5, -0.4, y)
    color = mix(color, rgb("#5A4030"), band * 0.5)
    sail = step(0.27, 0.33, z) * step(-0.46, -0.38, y) + step(0.74, 0.82, y)
    color = mix(color, rgb("#2E7FA8"), np.clip(sail, 0, 1))
    color = mix(color, rgb("#FF8A3C"), step(0.5, 0.58, z) * step(-0.46, -0.4, y))
    dots = pk.freckles(p, 0.1, 6, 0.7) * step(-0.08, 0.02, z)
    color = mix(color, rgb("#5FF0E0"), dots * 0.9)
    height += dots * 0.006
    color = mix(color, rgb("#D9A873"), step(0.36, 0.5, np.abs(x)))
    color = pk.blush(color, p, (0.28, -0.84, -0.08), 0.09, 0.8, "#FF8C7A")
    return color, height, rough


kit.finish(BONES, weights, paint, body)
