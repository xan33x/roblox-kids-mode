"""Manta Ray — Риф, Legendary. Скат-манта: широкие крылья со светящимся узором, рожки, длинный хвост.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/manta_ray/build.py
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

COLORS = {"Main": "#2A3F8F", "Light": "#FFFFFF", "Iris": "#FFC22E"}
kit = fishkit.Kit("manta_ray", COLORS, OUT, 15000)

kit.blob((0, -0.1, 0), (0.42, 0.66, 0.22))
kit.blob((0, -0.36, 0.02), (0.38, 0.4, 0.2))
for s in (-1, 1):
    for k in range(15):  # крыло: сужается, концы загнуты вверх и назад
        t = k / 14
        c = 0.52 * (1 - t) ** 0.75 + 0.05
        kit.blob((s * (0.22 + 1.02 * t), -0.14 + 0.3 * t * t + 0.05 * t, 0.02 + 0.26 * t ** 2.2), (0.12, c, 0.105 * (1 - t) + 0.032))
    kit.tube([((s * 0.24, -0.62, -0.02), 0.095), ((s * 0.27, -0.84, -0.04), 0.075), ((s * 0.2, -1.0, -0.05), 0.035)])
    kit.fin([((s * (0.12 + 0.08 * t), 0.5 + 0.14 * t, 0.0), 0.09 - 0.03 * t) for t in [k / 3 for k in range(4)]], 0.035, 2)
kit.fin([((0, 0.42 + 0.12 * t, 0.16 + 0.12 * t), 0.09 - 0.03 * t) for t in [k / 4 for k in range(5)]], 0.032, 0)
kit.tube([((0, 0.5, 0), 0.085), ((0.02, 0.85, 0.02), 0.05), ((-0.03, 1.2, 0.05), 0.036), ((0.03, 1.55, 0.07), 0.026)])
kit.blob((0.03, 1.6, 0.07), (0.055, 0.075, 0.055))
body = kit.fuse("Body", tris=8800, voxel=0.0185, smooth_iterations=5)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.52, 0.03), {s: (s * 0.72, -0.62, 0.34) for s in (-1, 1)}, (0.115, 0.135, 0.05))
kit.smile(skin, [(x, -0.06 + 0.9 * x * x) for x in (-0.15, -0.1, -0.05, 0, 0.05, 0.1, 0.15)], 0.015)

BONES = {"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, -0.6, 0), (0, 0.4, 0)), "Tail": ("Body", (0, 0.4, 0), (0, 1.6, 0))}


def weights(co):
    k = fishkit.smooth(0.42, 0.85, co.y) if abs(co.x) < 0.3 else 0.0
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.24)
    ax = np.abs(x)
    top = step(-0.15, 0.2, n[:, 2])
    color = mix(color, rgb("#151E57"), step(0.35, 0.0, ax) * 0.6)
    color = mix(color, rgb("#7A3FD6"), step(0.55, 1.15, ax) * 0.85)
    color = mix(color, rgb(colors["Light"]), (1 - top) * step(-0.95, -0.7, y))
    gills = np.zeros(len(p), np.float32)
    for k in range(4):
        gills = np.maximum(gills, pk.glowline(y + 0.3 - k * 0.085 - 0.2 * (ax - 0.2), 0.012) * step(0.08, 0.05, np.abs(ax - 0.2)))
    color = mix(color, rgb("#8C95C9"), gills * (1 - top))
    # Светящиеся завитки и точки на крыльях.
    r = np.hypot(ax - 0.6, y + 0.02)
    swirl = pk.glowline(np.abs(np.mod(r * 7 - np.arctan2(y + 0.02, ax - 0.6) / TAU + 0.5, 1.0) - 0.5) / 7, 0.014) * step(0.34, 0.26, r)
    lead = pk.glowline(y + 0.42 - 0.36 * ax**1.5, 0.018) * step(0.28, 0.4, ax) * step(1.15, 1.0, ax)
    dots = pk.freckles(p, 0.11, 5, 0.45) * step(0.25, 0.36, ax)
    glow = np.clip(swirl + lead + dots * 0.9, 0, 1) * top
    color = mix(color, rgb("#4FF2FF"), glow)
    color = mix(color, rgb("#FFE27A"), step(1.16, 1.24, ax))
    color = mix(color, rgb("#FFE27A"), step(1.5, 1.55, y))
    color = mix(color, rgb("#4FF2FF"), step(0.7, 0.9, y) * pk.glowline(np.mod(y, 0.16) - 0.08, 0.02) * step(1.52, 1.48, y))
    color = pk.blush(color, p, (0.33, -0.72, -0.02), 0.075, 0.7, "#FF7FC0")
    return color, height, rough


kit.finish(BONES, weights, paint, body)
