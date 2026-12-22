"""Catfish — Джунгли водорослей, Uncommon. Добродушный сомик: широкая голова, усы, голубоватый бок в крапинку.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/catfish/build.py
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

COLORS = {"Main": "#5B7C99", "Light": "#FFF3DE", "Iris": "#F2A93B"}
kit = fishkit.Kit("catfish", COLORS, OUT, 5000)

NOSE, STEM = -0.98, 0.74
for k in range(18):
    t = k / 17
    h = 0.15 + 0.23 * math.sin(math.pi * min(1, (t + 0.22) / 1.15)) * (1 - 0.45 * t)
    w = h * (1.4 - 0.75 * t)
    kit.blob((0, NOSE + 0.17 + t * (STEM - NOSE - 0.17), 0.03 * math.sin(t * 3)), (w, 0.2, h))
kit.blob((0, -0.86, -0.06), (0.33, 0.16, 0.12))
for s in (-1, 1):
    kit.blob((s * 0.25, -0.7, -0.08), (0.17, 0.19, 0.14))
    kit.tube([((s * 0.26, -0.92, 0.0), 0.05), ((s * 0.46, -1.02, 0.08), 0.036), ((s * 0.64, -0.92, 0.18), 0.026), ((s * 0.7, -0.76, 0.2), 0.018)])
    kit.tube([((s * 0.12, -0.96, -0.15), 0.036), ((s * 0.19, -1.02, -0.28), 0.026), ((s * 0.27, -0.96, -0.36), 0.016)])
    kit.fin([((s * (0.32 + 0.3 * t), -0.36 + 0.22 * t, -0.1 - 0.05 * t), 0.1 - 0.02 * t) for t in [k / 6 for k in range(7)]], 0.036, 2)
    kit.fin([((s * (0.12 + 0.1 * t), 0.16 + 0.12 * t, -0.2 - 0.05 * t), 0.065) for t in [k / 3 for k in range(4)]], 0.03, 2)
kit.fin([((0, -0.26 + 0.18 * t, 0.3 + 0.24 * t), 0.13 - 0.055 * t) for t in [k / 6 for k in range(7)]], 0.036, 0)
kit.fin([((0, 0.36 + 0.14 * t, 0.17 + 0.08 * t), 0.07 - 0.02 * t) for t in [k / 3 for k in range(4)]], 0.03, 0)
kit.fin([((0, 0.14 + 0.44 * t, -0.17 - 0.02 * math.sin(math.pi * t)), 0.085) for t in [k / 7 for k in range(8)]], 0.03, 0)
for sz in (-1, 1):
    kit.fin([((0, STEM + 0.02 + 0.32 * t, sz * 0.23 * t), 0.09 + 0.02 * t) for t in [k / 6 for k in range(7)]], 0.034, 0)
body = kit.fuse("Body", tris=4100, voxel=0.0185)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.62, 0.08), {s: (s * 0.74, -0.62, 0.32) for s in (-1, 1)}, (0.12, 0.135, 0.05))
kit.smile(skin, [(x, -0.09 + 0.55 * x * x) for x in (-0.22, -0.15, -0.07, 0, 0.07, 0.15, 0.22)], 0.017)

BONES = {"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, -0.7, 0), (0, 0.15, 0)), "Tail": ("Body", (0, 0.15, 0), (0, 1.15, 0))}


def weights(co):
    k = fishkit.smooth(0.0, 0.65, co.y)
    return {"Body": 1 - k, "Tail": k}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.26)
    rel = z + noise(p * 4, 2) * 0.05
    color = mix(color, rgb("#2F4763"), step(0.03, 0.26, rel))
    color = mix(color, rgb("#8FB9C9"), pk.glowline(rel - 0.0, 0.06) * 0.5)
    color = mix(color, rgb(colors["Light"]), step(-0.05, -0.15, rel) * step(0.45, 0.36, np.abs(x)))
    spots = pk.freckles(p, 0.12, 8, 0.65) * step(-0.05, 0.03, rel) * step(-0.75, -0.6, y)
    color = mix(color, rgb("#22344D"), spots * 0.75)
    fins = np.clip(step(0.3, 0.36, z) + step(0.4, 0.46, np.abs(x)) * step(-0.6, -0.5, y) + step(0.76, 0.82, y), 0, 1)
    color = mix(color, rgb("#F08A4B"), fins * 0.85)
    ray = 0.5 + 0.5 * np.cos((y + z) * 60)
    height += fins * ray * 0.005
    color = mix(color, rgb("#FFC48A"), fins * ray * 0.45)
    whisk = step(0.4, 0.46, np.abs(x)) * step(-0.7, -0.76, y) + step(-0.2, -0.25, z) * step(-0.86, -0.92, y)
    color = mix(color, rgb("#FFD7A8"), np.clip(whisk, 0, 1))
    color = pk.blush(color, p, (0.36, -0.8, -0.05), 0.1, 0.8)
    return color, height, rough


kit.finish(BONES, weights, paint, body)
