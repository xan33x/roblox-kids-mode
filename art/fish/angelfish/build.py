"""Angelfish — Риф, Uncommon. Рыба-ангел: высокий диск с лентами-плавниками и сине-золотыми дугами.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/angelfish/build.py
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
kit = fishkit.Kit("angelfish", {"Main": "#FFD23A", "Light": "#FFF6C8", "Iris": "#FF6F3C"}, OUT, 5000)
for k in range(17):
    t = k / 16
    h = 0.13 + 0.5 * math.sin(math.pi * min(1, (t + 0.02) / 1.0)) ** 1.05
    kit.blob((0, -0.72 + 1.14 * t, 0.0), (0.085 + 0.15 * math.sin(math.pi * min(1, t + 0.1)), 0.13, h))
kit.blob((0, -0.72, -0.03), (0.12, 0.13, 0.1))
sh.cheeks(kit, 0.11, -0.5, -0.09, 0.14)
for s in (1, -1):  # ленты вверх-назад и вниз-назад
    pts = sh.spline([(0, -0.02, 0.5 * s), (0, 0.24, 0.78 * s), (0, 0.6, 0.94 * s), (0, 0.94, 0.86 * s)], 11)
    kit.fin([(q, 0.15 - 0.011 * i) for i, q in enumerate(pts)], 0.036, 0)
    kit.fin([((0, 0.22 + 0.2 * t, s * (0.42 + 0.16 * t)), 0.13) for t in (0, 0.5, 1)], 0.036, 0)
sh.pair(kit, (0.16, -0.24, -0.1), (0.34, -0.06, -0.2), 0.075, 0.065)
sh.fan(kit, 0.44, 0.32, 0.17, 0.1, 0.09)
body = kit.fuse("Body", tris=4150, voxel=0.018)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.5, 0.1), {s: (s * 0.9, -0.42, 0.06) for s in (-1, 1)}, (0.125, 0.145, 0.055))
kit.smile(skin, sh.grin(0.07, -0.07, 2.0), 0.014)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.24)
    r = np.hypot(y + 0.62, z * 0.86)
    body_mask = step(-0.46, -0.36, y) * step(0.46, 0.4, y)
    arcs = step(0.15, 0.6, np.sin(r * 31 + 0.4)) * step(0.24, 0.32, r) * step(1.3, 1.1, np.hypot(y, z))
    color = mix(color, rgb("#2F5FE8"), arcs * np.maximum(body_mask, step(0.4, 0.5, np.abs(z))))
    glow = pk.glowline(np.sin(r * 31 + 0.4) - 0.35, 0.2) * step(0.24, 0.32, r) * body_mask
    color = mix(color, rgb("#8FF0FF"), glow * 0.7)
    mask = pk.glowline(y + 0.5 + 0.12 * z, 0.075) * step(0.5, 0.4, np.abs(z))
    color = mix(color, rgb("#24388F"), mask * 0.92)
    tail = step(0.44, 0.52, y) * step(0.36, 0.28, np.abs(z))
    color = mix(color, rgb("#FF9A2E"), tail)
    far = step(0.62, 0.9, y) * step(0.4, 0.5, np.abs(z))
    color = mix(color, rgb("#FFF6C8"), far)
    ray = 0.5 + 0.5 * np.cos((y + np.abs(z)) * 60)
    height += np.clip(tail + step(0.5, 0.6, np.abs(z)), 0, 1) * ray * 0.005
    return pk.blush(color, p, (0.17, -0.6, -0.1), 0.08, 0.85), height, rough


def weights(co):
    k = fishkit.smooth(0.2, 0.6, co.y) if abs(co.z) < 0.45 else 0.0
    return {"Body": 1 - k, "Tail": k}


kit.finish(sh.bones(-0.4, 0.2, 0.9), weights, paint, body)
