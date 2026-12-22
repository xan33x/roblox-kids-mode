"""Pufferfish — Причал, Rare. Надутый шарик с шипами, удивлённые глаза и губки бантиком.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/pufferfish/build.py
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

COLORS = {"Main": "#FFC53D", "Light": "#FFFDF2", "Iris": "#34B3E4"}
kit = fishkit.Kit("pufferfish", COLORS, OUT, 5000)

kit.blob((0, 0, 0), (0.64, 0.68, 0.62))
for s in (-1, 1):
    kit.blob((s * 0.26, -0.48, -0.08), (0.22, 0.2, 0.2))
kit.blob((0, -0.71, -0.05), (0.13, 0.08, 0.055))
kit.blob((0, -0.7, -0.14), (0.11, 0.08, 0.05))
count = 58  # шипы ровной спиралью по шару, кроме мордочки и хвоста
for i in range(count):
    h = 1 - 2 * (i + 0.5) / count
    a = i * 2.39996
    d = Vector((math.cos(a) * math.sqrt(1 - h * h), math.sin(a) * math.sqrt(1 - h * h), h))
    if d.y < -0.62 or d.y > 0.86 or (abs(d.x) > 0.8 and abs(d.z) < 0.3):
        continue
    at = Vector((d.x * 0.62, d.y * 0.66, d.z * 0.6))
    kit.tube([(at, 0.07), (at + d * 0.09, 0.042), (at + d * 0.17, 0.018)])
kit.blob((0, 0.7, 0), (0.12, 0.2, 0.13))
for sz in (1, 0, -1):
    kit.fin([((0, 0.8 + 0.3 * t, sz * 0.17 * t), 0.07 + 0.05 * t) for t in [k / 5 for k in range(6)]], 0.032, 0)
for s in (-1, 1):
    for dz in (0.1, 0, -0.1):
        kit.fin([((s * (0.6 + 0.24 * t), -0.02 + 0.14 * t, -0.04 + dz * t), 0.06 + 0.035 * t) for t in [k / 4 for k in range(5)]], 0.032, 1)
kit.fin([((0, 0.3 + 0.24 * t, 0.56 + 0.12 * t), 0.1 - 0.02 * t) for t in [k / 4 for k in range(5)]], 0.032, 0)
body = kit.fuse("Body", tris=4150, voxel=0.018, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.3, 0.16), {s: (s * 0.75, -0.75, 0.16) for s in (-1, 1)}, (0.155, 0.17, 0.065))

BONES = {
    "Root": (None, (0, 0, -0.3), (0, 0, 0)),
    "Body": ("Root", (0, -0.6, 0), (0, 0.5, 0)),
    "Tail": ("Body", (0, 0.5, 0), (0, 1.1, 0)),
}


def weights(co):
    k = fishkit.smooth(0.55, 0.85, co.y)
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.36)
    rel = z + noise(p * 3, 2) * 0.05
    color = mix(color, rgb("#F28A1E"), step(0.12, 0.5, rel) * 0.75)
    color = mix(color, rgb(colors["Light"]), step(-0.04, -0.2, rel))
    spots = pk.freckles(p, 0.2, 7, 0.8) * step(0.05, 0.16, rel) * step(-0.52, -0.4, y)
    color = mix(color, rgb("#8A4A17"), spots * 0.8)
    r = np.sqrt((x / 0.64) ** 2 + (y / 0.68) ** 2 + (z / 0.62) ** 2)
    fins = np.clip(step(0.74, 0.82, y) + step(0.64, 0.7, np.abs(x)) * step(0.25, 0.15, np.abs(z + 0.04)) + step(0.62, 0.68, z) * step(0.2, 0.3, y), 0, 1)
    tips = step(1.06, 1.2, r) * (1 - fins) * step(-0.55, -0.45, y)
    color = mix(color, rgb("#FFF6DC"), tips)
    ray = 0.5 + 0.5 * np.cos(np.arctan2(z, np.maximum(y - 0.62, 0.05)) * 20 * (y > 0.6) + (z + y) * 60 * (y <= 0.6))
    color = mix(color, rgb("#FFE08A"), fins * 0.9)
    color = mix(color, rgb("#F08A2A"), fins * ray * 0.45)
    height += fins * ray * 0.005 + spots * 0.004
    color = pk.blush(color, p, (0.36, -0.58, -0.08), 0.11, 0.85, "#FF8C8C")
    color = mix(color, rgb("#FF9C7A"), step(-0.7, -0.75, y) * step(0.02, -0.02, z) * step(0.17, 0.12, np.abs(x)))
    return color, height, rough


kit.finish(BONES, weights, paint, body)
