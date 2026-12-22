"""Baby Shark — Причал, Mythic. Пухлый акулёнок: сумеречная спинка со звёздами, коралловые кончики плавников.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/baby_shark/build.py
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

COLORS = {"Main": "#3E6FD0", "Light": "#FFF6F2", "Iris": "#19C7B8"}
kit = fishkit.Kit("baby_shark", COLORS, OUT, 15000)

NOSE, STEM = -1.0, 0.8
for k in range(20):
    t = k / 19
    h = 0.17 + 0.36 * math.sin(math.pi * min(1, (t + 0.12) / 1.02)) ** 0.9 * (1 - 0.55 * t)
    kit.blob((0, NOSE + 0.16 + t * (STEM - NOSE - 0.16), -0.02 * math.sin(math.pi * t)), (h * 0.95, 0.2, h))
kit.blob((0, -0.98, 0.06), (0.2, 0.18, 0.13))  # носик
for s in (-1, 1):
    kit.blob((s * 0.24, -0.66, -0.1), (0.21, 0.22, 0.18))
    kit.fin([((s * (0.34 + 0.4 * t), -0.3 + 0.34 * t, -0.16 - 0.16 * t), 0.15 - 0.075 * t) for t in [k / 7 for k in range(8)]], 0.042, 2)
    kit.fin([((s * (0.14 + 0.12 * t), 0.36 + 0.14 * t, -0.24 - 0.08 * t), 0.075 - 0.02 * t) for t in [k / 4 for k in range(5)]], 0.032, 2)
kit.fin([((0, -0.14 + 0.3 * t, 0.38 + 0.36 * t), 0.21 - 0.14 * t) for t in [k / 8 for k in range(9)]], 0.045, 0)
kit.fin([((0, 0.52 + 0.12 * t, 0.2 + 0.1 * t), 0.075 - 0.03 * t) for t in [k / 4 for k in range(5)]], 0.032, 0)
kit.fin([((0, 0.78 + 0.4 * t, 0.02 + 0.46 * t), 0.18 - 0.09 * t) for t in [k / 8 for k in range(9)]], 0.042, 0)
kit.fin([((0, 0.8 + 0.27 * t, -0.02 - 0.3 * t), 0.16 - 0.08 * t) for t in [k / 6 for k in range(7)]], 0.042, 0)
body = kit.fuse("Body", tris=7000, voxel=0.018)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.6, 0.13), {s: (s * 0.82, -0.56, 0.1) for s in (-1, 1)}, (0.15, 0.17, 0.065))
arc = [(0.19 * math.cos(a), -0.12 - 0.075 * math.sin(a)) for a in [math.pi * i / 12 for i in range(13)]]
kit.smile(skin, arc, 0.018)
for s in (-1, 1):  # два молочных зубика
    x = s * 0.075
    at = fishkit.project(skin, Vector((x, -1.2, -0.19)), fishkit.FRONT)
    kit.rigid(kit.ellipsoid("Tooth" + ("L" if s < 0 else "R"), at + Vector((0, -0.005, 0.0)), (0.03, 0.022, 0.042), "Shine", None, 10, 6), "Body")

BONES = {
    "Root": (None, (0, 0, -0.3), (0, 0, 0)),
    "Body": ("Root", (0, -0.7, 0), (0, 0.2, 0)),
    "Tail": ("Body", (0, 0.2, 0), (0, 1.25, 0)),
}


def weights(co):
    k = fishkit.smooth(0.0, 0.7, co.y)
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.3)
    ax = np.abs(x)
    rel = z + noise(p * 3, 6) * 0.04
    color = mix(color, rgb("#2B2F8F"), step(0.08, 0.4, rel))
    color = mix(color, rgb("#7A4FD6"), step(0.25, 0.95, y) * step(-0.05, 0.1, rel) * 0.8)
    line = -0.03 + 0.03 * np.sin(y * 7)
    color = mix(color, rgb(colors["Light"]), step(line + 0.03, line - 0.05, rel) * step(0.92, 0.75, y))
    # Звёзды и туманность на спинке.
    sky = step(0.1, 0.24, rel) * step(-0.75, -0.55, y)
    color = mix(color, rgb("#C56BFF"), sky * step(0.1, 0.6, noise(p * 3.2, 9)) * 0.55)
    color = mix(color, rgb("#FFFFFF"), pk.freckles(p, 0.085, 3, 0.35) * sky)
    color = mix(color, rgb("#FFE58A"), pk.freckles(p, 0.17, 8, 0.4) * sky)
    # Коралловые кончики плавников.
    tips = np.clip(step(0.56, 0.72, z) + step(0.52, 0.7, ax) + step(0.3, 0.46, np.abs(z)) * step(0.88, 1.0, y), 0, 1)
    color = mix(color, rgb("#FF6F7D"), tips)
    color = mix(color, rgb("#FFC2A8"), np.clip(step(0.68, 0.78, z) + step(0.68, 0.78, ax), 0, 1) * 0.8)
    for k in range(3):  # жабры
        gy = -0.36 + k * 0.075
        gill = np.exp(-(((y - gy - (z + 0.02) * 0.2) / 0.012) ** 2)) * step(0.2, 0.14, np.abs(z - 0.02)) * step(0.15, 0.25, ax)
        color = mix(color, rgb("#1E2468"), gill * 0.7)
        height -= gill * 0.008
    color = pk.blush(color, p, (0.38, -0.72, -0.08), 0.1, 0.8)
    for name in ("ToothL", "ToothR"):
        if name in which:
            color[which[name]] = rgb("#FFFFFF")
            height[which[name]] = 0
    return color, height, rough


kit.finish(BONES, weights, paint, body)
