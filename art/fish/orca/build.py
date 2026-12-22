"""Orca — Глубокая синева, Legendary. Косатка-малыш: глянцевая чернильная спина, белые пятна, на боку созвездие.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/orca/build.py
Остальное — в art/fish/fishkit.py, shapes.py и paintkit.py.
"""

import math
import os
import sys

OUT = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(OUT, ".."))
import fishkit  # noqa: E402
import numpy as np  # noqa: E402
import paintkit as pk  # noqa: E402
import shapes as sh  # noqa: E402
from fishkit import mix, noise, rgb, step  # noqa: E402
from mathutils import Vector  # noqa: E402

TAU = math.tau
kit = fishkit.Kit("orca", {"Main": "#1B2138", "Light": "#FFFFFF", "Iris": "#3FC8FF"}, OUT, 15000)
sh.trunk(kit, -1.0, 0.8, 0.2, 0.32, 0.6, 1.0, 0, 0.18)
kit.blob((0, -0.82, 0.02), (0.31, 0.27, 0.3))
kit.blob((0, -0.98, -0.08), (0.2, 0.17, 0.14))
for s in (-1, 1):
    kit.blob((s * 0.24, -0.7, -0.12), (0.2, 0.22, 0.19))
sh.pair(kit, (0.34, -0.38, -0.2), (0.7, -0.04, -0.36), 0.16, 0.12, 0.05, 2, 8, 0.02)
sh.fin(kit, (0, -0.12, 0.42), (0, 0.16, 0.92), 0.19, 0.055, 0.05, 0, 9)
for s in (-1, 1):  # горизонтальный хвост кита
    kit.fin([((s * 0.46 * t, 0.84 + 0.2 * t - 0.12 * t * t, 0.0 + 0.05 * t), 0.14 - 0.065 * t) for t in [k / 8 for k in range(9)]], 0.045, 2)
body = kit.fuse("Body", tris=7000, voxel=0.0195)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.72, 0.06), {s: (s * 0.84, -0.54, 0.02) for s in (-1, 1)}, (0.12, 0.135, 0.055))
kit.smile(skin, sh.grin(0.16, -0.14, 1.1), 0.017)
STARS = [(-0.12, 0.2), (0.02, 0.27), (0.16, 0.2), (0.3, 0.24), (0.42, 0.12), (0.56, 0.14)]


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.08)
    ax = np.abs(x)
    color = mix(color, rgb("#34458F"), step(0.1, 0.5, z) * 0.55)
    line = -0.12 + 0.07 * np.sin(y * 6 + 0.6)
    color = mix(color, rgb(colors["Light"]), step(0.02, -0.03, z - line) * step(0.82, 0.7, y) * step(0.4, 0.33, ax))
    patch = np.hypot((y + 0.5) / 0.15, (z - 0.17 + 0.25 * (y + 0.5)) / 0.075)
    color = mix(color, rgb(colors["Light"]), step(1.05, 0.92, patch) * step(0.12, 0.2, ax))
    saddle = np.hypot((y - 0.2) / 0.22, (z - 0.42) / 0.12)
    color = mix(color, rgb("#8FA3D8"), step(1.1, 0.7, saddle) * 0.85)
    for (y0, z0), (y1, z1) in zip(STARS, STARS[1:]):  # созвездие на боку
        a, b = np.array((y0, z0)), np.array((y1, z1))
        q = np.stack([y, z], 1)
        t = np.clip(((q - a) @ (b - a)) / ((b - a) @ (b - a)), 0, 1)
        d = np.linalg.norm(q - a - t[:, None] * (b - a), axis=1)
        color = mix(color, rgb("#6FD8FF"), pk.glowline(d, 0.009) * step(0.08, 0.14, ax) * 0.9)
    for y0, z0 in STARS:
        d = np.hypot(y - y0, z - z0)
        color = mix(color, rgb("#EFFFFF"), np.clip(pk.glowline(d, 0.024) * 1.5, 0, 1) * step(0.08, 0.14, ax))
    color = mix(color, rgb("#CFEFFF"), pk.freckles(p, 0.08, 3, 0.25) * step(0.12, 0.2, z) * step(-0.55, -0.45, y) * 0.8)
    color = mix(color, rgb("#FFFFFF"), step(-0.03, -0.06, z) * step(0.9, 0.96, y))
    return pk.blush(color, p, (0.33, -0.8, -0.13), 0.09, 0.75), height, rough


def weights(co):
    k = fishkit.smooth(0.15, 0.85, co.y) if co.z < 0.45 else 0.0
    return {"Body": 1 - k, "Tail": k}


kit.finish(sh.bones(-0.7, 0.2, 1.1), weights, paint, body)
