"""Seahorse — Причал, Epic. Морской конёк стоя: корона, кольца на теле, веер на спине, хвост спиралью.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/seahorse/build.py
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

COLORS = {"Main": "#FF9A3C", "Light": "#FFE9B0", "Iris": "#A24BFF"}
kit = fishkit.Kit("seahorse", COLORS, OUT, 15000)

# Осевая линия от макушки вниз: шея, пузико, хвост спиралью вперёд.
SPINE = [((0, -0.05, 0.86), 0.26), ((0, 0.12, 0.62), 0.2), ((0, 0.16, 0.42), 0.21), ((0, 0.06, 0.12), 0.3), ((0, 0.0, -0.14), 0.31),
         ((0, 0.06, -0.42), 0.22), ((0, 0.13, -0.66), 0.15), ((0, 0.12, -0.88), 0.115)]
kit.tube(SPINE)
curl, c = [], Vector((0, -0.09, -0.92))
for i in range(15):
    t = i / 14
    a = 0.1 - t * TAU * 1.12
    r = 0.215 * (1 - 0.72 * t)
    curl.append((c + Vector((0, math.cos(a) * r, math.sin(a) * r)), 0.105 - 0.062 * t))
kit.tube(curl)
kit.blob((0, -0.12, 0.88), (0.27, 0.3, 0.27))
for s in (-1, 1):
    kit.blob((s * 0.13, -0.24, 0.8), (0.14, 0.15, 0.14))
kit.tube([((0, -0.32, 0.8), 0.13), ((0, -0.56, 0.74), 0.085), ((0, -0.68, 0.72), 0.1)])
for k, (y, h) in enumerate(((-0.2, 0.15), (-0.08, 0.24), (0.06, 0.22), (0.19, 0.14))):  # корона
    kit.tube([((0, y, 1.08), 0.075), ((0, y + 0.05, 1.1 + h), 0.034)])
for k in range(7):  # спинной веер
    t = k / 6
    base = Vector((0, 0.3 + 0.03 * math.sin(t * math.pi), 0.36 - 0.62 * t))
    tip = base + Vector((0, 0.36 + 0.08 * math.sin(t * math.pi), 0.16 - 0.24 * t))
    kit.fin([(base.lerp(tip, q / 4), 0.07 + 0.03 * q / 4) for q in range(5)], 0.03, 0)
for s in (-1, 1):  # ушки-плавнички
    kit.fin([((s * (0.24 + 0.15 * t), 0.04 + 0.12 * t, 0.84 + 0.05 * t), 0.05 + 0.035 * t) for t in [q / 4 for q in range(5)]], 0.028, 1)
body = kit.fuse("Body", tris=7600, voxel=0.017, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.16, 0.92), {s: (s * 0.85, -0.62, 0.08) for s in (-1, 1)}, (0.125, 0.145, 0.055))

BONES = {
    "Root": (None, (0, 0, 0), (0, 0, 0.2)),
    "Body": ("Root", (0, 0.1, 0.1), (0, 0.0, 0.9)),
    "Tail": ("Body", (0, 0.05, -0.35), (0, 0.05, -1.1)),
}


def weights(co):
    k = 1 - fishkit.smooth(-0.8, -0.3, co.z)
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.34)
    color = mix(color, rgb("#FF4F87"), step(-0.2, -1.0, z))
    color = mix(color, rgb("#FFC23D"), step(0.35, 0.95, z) * 0.7)
    fan = step(0.36, 0.44, y) * step(-0.5, -0.4, z) * step(0.62, 0.55, z)
    crown = step(1.1, 1.18, z)
    ears = step(0.27, 0.32, np.abs(x)) * step(0.7, 0.76, z)
    fins = np.clip(fan + crown + ears, 0, 1)
    ring = 0.5 + 0.5 * np.cos(z * 58)
    trunk = step(0.68, 0.6, z) * (1 - fins) * step(-1.2, -0.72, z + 0.0)
    height += (ring ** 2) * trunk * 0.016
    color = mix(color, rgb("#C93A6E"), (1 - ring) ** 3 * trunk * 0.45)
    belly = step(-0.08, -0.2, y) * step(0.6, 0.45, z) * step(-0.55, -0.4, z)
    color = mix(color, rgb(colors["Light"]), belly * 0.9)
    ray = 0.5 + 0.5 * np.cos(np.arctan2(z - 0.05, y - 0.05) * 34)
    color = mix(color, rgb("#8E5BFF"), fins * 0.85)
    color = mix(color, rgb("#FFD7F2"), fins * (ray * 0.5 + step(0.55, 0.72, y) * 0.5))
    height += fan * ray * 0.006
    stars = pk.freckles(p, 0.17, 2, 0.45) * step(0.0, 0.1, y) * (1 - fins)
    color = mix(color, rgb("#FFF3B8"), stars * 0.85)
    color = mix(color, rgb("#FFE9B0"), step(-0.5, -0.62, y) * step(0.6, 0.66, z) * 0.7)
    color = pk.blush(color, p, (0.22, -0.32, 0.77), 0.08, 0.85)
    return color, height, rough


kit.finish(BONES, weights, paint, body)
