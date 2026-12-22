"""Starfish — Риф, Uncommon. Пухлая звезда лицом вперёд, на лучах бугорки, один луч машет.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/starfish/build.py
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

COLORS = {"Main": "#FF7E5F", "Light": "#FFE6C7", "Iris": "#2F9BE8"}
kit = fishkit.Kit("starfish", COLORS, OUT, 5000)

TIPS = []
kit.blob((0, 0, 0), (0.42, 0.24, 0.42))
for k in range(5):
    a = k / 5 * TAU
    tip = Vector((math.sin(a) * 0.9, 0.02, math.cos(a) * 0.9))
    if k == 1:
        tip = Vector((0.84, -0.06, 0.52))  # машет
    TIPS.append(tip)
    kit.tube([((0, 0, 0), 0.27), (tuple(tip * 0.5 + Vector((0, -0.01, 0))), 0.215), (tuple(tip * 0.86), 0.135), (tuple(tip), 0.1)])
for s in (-1, 1):
    kit.blob((s * 0.2, -0.17, -0.06), (0.14, 0.12, 0.12))
body = kit.fuse("Body", tris=4100, voxel=0.021)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, 0, 0.1), {s: (s * 0.42, -0.9, 0.1) for s in (-1, 1)}, (0.125, 0.145, 0.055))
kit.smile(skin, [(x, -0.1 + 1.7 * x * x) for x in (-0.12, -0.08, -0.04, 0, 0.04, 0.08, 0.12)], 0.017)

BONES = {"Root": (None, (0, 0, -0.3), (0, 0, 0)), "Body": ("Root", (0, 0, -0.2), (0, 0, 0.4))}


def paint(which, p, n, colors):
    x, y, z = p[:, 0], p[:, 1], p[:, 2]
    color, height, rough = pk.base(p, colors["Main"], 0.5)
    r = np.hypot(x, z)
    color = mix(color, rgb("#FF4F7B"), step(0.35, 0.95, r) * 0.85)
    color = mix(color, rgb(colors["Light"]), step(0.02, 0.14, y))
    best, along = np.full(len(p), 9.0, np.float32), np.zeros(len(p), np.float32)
    for tip in TIPS:
        t3 = np.array(tuple(tip), np.float32)
        length = float(np.linalg.norm(t3))
        d3 = t3 / length
        run = np.clip(p @ d3, 0, length)
        dist = np.linalg.norm((p - run[:, None] * d3)[:, [0, 2]], axis=1)
        closer = (dist < best) & (run > 0.02)
        best, along = np.where(closer, dist, best), np.where(closer, run, along)
    front = step(0.04, -0.02, y)
    row = pk.glowline(np.hypot(best, np.mod(along, 0.13) - 0.065), 0.036) * step(0.34, 0.4, along) * front
    color = mix(color, rgb("#FFF3D6"), np.clip(row * 1.3, 0, 1))
    height += row * 0.02
    bumps = pk.freckles(p, 0.1, 3, 0.6) * step(0.3, 0.42, r) * step(0.07, 0.1, best) * front
    color = mix(color, rgb("#FFB86B"), bumps * 0.8)
    height += bumps * 0.008
    color = pk.blush(color, p, (0.27, -0.26, -0.06), 0.09, 0.85, "#FF4F6E")
    return color, height, rough


kit.finish(BONES, lambda co: {"Body": 1.0}, paint, body)
