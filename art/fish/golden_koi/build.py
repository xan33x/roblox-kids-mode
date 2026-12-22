"""Golden Koi — Причал, Legendary. Золотой карп удачи: плавники-шлейфы, усики, алые пятна на золоте.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/golden_koi/build.py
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
kit = fishkit.Kit("golden_koi", {"Main": "#FFC02E", "Light": "#FFF9E6", "Iris": "#E8402F"}, OUT, 15000)
sh.trunk(kit, -0.98, 0.6, 0.15, 0.28, 0.45, 0.88, 0, 0.16)
kit.blob((0, -0.7, 0.02), (0.31, 0.3, 0.29))
kit.blob((0, -0.92, -0.06), (0.17, 0.14, 0.12))
sh.cheeks(kit, 0.19, -0.7, -0.09, 0.17)
for s in (-1, 1):
    kit.tube([((s * 0.13, -0.98, -0.08), 0.045), ((s * 0.24, -1.06, -0.16), 0.034), ((s * 0.33, -1.0, -0.26), 0.022)])
    pts = sh.spline([(s * 0.26, -0.34, -0.1), (s * 0.52, -0.12, -0.2), (s * 0.7, 0.2, -0.2), (s * 0.74, 0.5, -0.1)], 10)  # шлейф-грудной
    kit.fin([(q, 0.09 + 0.05 * math.sin(math.pi * i / 9)) for i, q in enumerate(pts)], 0.036, 2)
    kit.fin([(q + Vector((-s * 0.1, 0.03, 0.02)), 0.1) for q in pts[2:7]], 0.034, 2)
    pts = sh.spline([(s * 0.12, 0.08, -0.24), (s * 0.24, 0.3, -0.38), (s * 0.28, 0.56, -0.4)], 7)
    kit.fin([(q, 0.075) for q in pts], 0.034, 0)
for k in range(12):  # парус-шлейф на спине
    t = k / 11
    pts = sh.spline([(0, -0.2 + 0.5 * t, 0.26), (0, -0.04 + 0.62 * t, 0.5 - 0.06 * t), (0, 0.2 + 0.6 * t, 0.62 - 0.16 * t)], 7)
    kit.fin([(q, 0.09) for q in pts], 0.034, 0)
for z, L in ((0.56, 0.62), (0.3, 0.78), (0.0, 0.86), (-0.3, 0.78), (-0.56, 0.62)):  # хвост-вуаль
    pts = sh.spline([(0, 0.56, 0.15 * z), (0, 0.56 + L * 0.5, 0.7 * z), (0, 0.56 + L, z * 1.05 - 0.1)], 10)
    kit.fin([(q, 0.08 + 0.05 * math.sin(math.pi * min(1, i / 9 * 0.95))) for i, q in enumerate(pts)], 0.036, 0)
body = kit.fuse("Body", tris=8600, voxel=0.0185)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.64, 0.09), {s: (s * 0.84, -0.54, 0.1) for s in (-1, 1)}, (0.135, 0.15, 0.06))
kit.smile(skin, sh.grin(0.11, -0.07, 1.5), 0.015)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.12)
    rel = z + noise(p * 3, 4) * 0.05
    color = sh.shade(color, rel, "#FF9A1F", colors["Light"], (0.08, 0.3), (-0.06, -0.2))
    d = sh.scales(y, z, 0.105)
    flank = step(-0.5, -0.38, y) * step(0.58, 0.5, y) * step(0.32, 0.27, np.abs(z)) * step(0.36, 0.3, np.abs(x))
    color = mix(color, rgb("#FFF6B8"), step(0.32, 0.02, d) * flank * 0.75)
    color = mix(color, rgb("#D9761A"), step(0.42, 0.54, d) * flank * 0.7)
    height -= step(0.4, 0.55, d) * flank * 0.009
    patch = np.zeros(len(p), np.float32)
    for at, r in (((0, -0.72, 0.3), (0.2, 0.17, 0.2)), ((0.12, -0.12, 0.26), (0.26, 0.2, 0.24)), ((-0.14, 0.3, 0.18), (0.22, 0.17, 0.2))):
        patch = np.maximum(patch, pk.near(p, at, r))
    patch = step(0.38, 0.46, patch + 0.12 * noise(p * 7, 6)) * step(0.36, 0.31, z + 0.0 * y)
    color = mix(color, rgb("#F23A2F"), patch * 0.92)
    veil = np.clip(step(0.6, 0.7, y) + step(0.33, 0.39, z) * step(-0.3, -0.2, y) + step(0.34, 0.42, np.abs(x)) * step(-0.5, -0.4, y) + step(-0.27, -0.33, z) * step(0.02, 0.12, y), 0, 1)
    far = np.clip((np.linalg.norm(p - np.array((0, 0.1, 0), np.float32), axis=1) - 0.45) / 0.9, 0, 1)
    tone = mix(np.tile(rgb("#FFC83A"), (len(p), 1)), rgb("#FF6A3A"), step(0.15, 0.55, far))
    tone = mix(tone, rgb("#FFF9E0"), step(0.6, 0.95, far))
    color = color * (1 - veil[:, None]) + tone * veil[:, None]
    ray = pk.glowline(np.sin(np.arctan2(z, y + 0.2) * 34), 0.35) * veil
    color = mix(color, rgb("#FFFDF0"), ray * 0.5)
    height += ray * 0.006
    return pk.blush(color, p, (0.28, -0.76, -0.09), 0.09, 0.8, "#FF6F6F"), height, rough


kit.finish(sh.bones(-0.6, 0.15, 1.3), sh.bend(0.1, 0.9), paint, body)
