"""Rift Titan — Вулканический разлом, Monster. Титан разлома, самый редкий в игре: обсидиановые рога, ядро-солнце, магма в жилах.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/rift_titan/build.py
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
kit = fishkit.Kit("rift_titan", {"Main": "#3E3038", "Light": "#FFC23B", "Iris": "#FFE04A", "Horn": "#1E1626"}, OUT, 15000)
kit.blob((0, 0.05, 0.3), (0.6, 0.44, 0.44))
kit.blob((0, 0.04, -0.04), (0.46, 0.38, 0.36))
kit.blob((0, 0.05, -0.34), (0.4, 0.35, 0.24))
kit.blob((0, -0.18, 0.72), (0.38, 0.35, 0.33))
kit.blob((0, -0.38, 0.6), (0.31, 0.2, 0.18))
kit.blob((0, -0.36, 0.47), (0.27, 0.2, 0.1))
for s in (-1, 1):
    kit.blob((s * 0.22, -0.34, 0.6), (0.17, 0.17, 0.15))
    kit.fin([((s * (0.1 + 0.055 * k), -0.44 + 0.015 * k, 0.9 + 0.026 * k), 0.058) for k in range(5)], 0.055, 1)
    kit.blob((s * 0.62, 0.05, 0.5), (0.32, 0.3, 0.27))
    kit.tube([((s * 0.74, 0.0, 0.38), 0.19), ((s * 0.96, -0.1, 0.04), 0.18), ((s * 0.94, -0.32, -0.22), 0.22)])
    kit.blob((s * 0.94, -0.42, -0.36), (0.31, 0.3, 0.29))
    for k in range(3):
        kit.blob((s * (0.8 + 0.14 * k), -0.68, -0.38), (0.09, 0.1, 0.14))
    kit.tube([((s * 0.24, 0.05, -0.42), 0.21), ((s * 0.32, 0.02, -0.74), 0.21)])
    kit.blob((s * 0.33, -0.08, -0.9), (0.26, 0.32, 0.14))
body = kit.fuse("Body", tris=9000, voxel=0.0245, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.12, 0.74), {s: (s * 0.5, -0.86, 0.05) for s in (-1, 1)}, (0.125, 0.12, 0.055))
kit.smile(skin, sh.grin(0.19, 0.49, 0.7), 0.022)
sh.teeth(kit, skin, [(-0.13, 0.535), (0.13, 0.535)], (0.03, 0.026, 0.06))
for s in (-1, 1):  # рога и шипы на плечах
    kit.tube([(q, 0.115 * (1 - i / 9) ** 0.8 + 0.02) for i, q in enumerate(sh.spline([(s * 0.26, -0.1, 0.94), (s * 0.52, -0.04, 1.12), (s * 0.62, -0.14, 1.4), (s * 0.44, -0.3, 1.58)], 9))], "Horn")
    for x, y, L in ((0.5, 0.02, 0.34), (0.68, 0.1, 0.42), (0.84, 0.04, 0.28)):
        kit.tube([((s * x, y, 0.66 - 0.12 * (x - 0.5)), 0.1), ((s * (x + 0.08), y + 0.05, 0.66 + L), 0.02)], "Horn")
for z, L in ((0.56, 0.3), (0.3, 0.34), (0.02, 0.28), (-0.22, 0.2)):
    kit.tube([((0, 0.4, z), 0.1), ((0, 0.4 + L, z + 0.14), 0.02)], "Horn")
kit.rigid(kit.fuse("Horn", tris=2600, voxel=0.019, smooth_iterations=2, group="Horn", mat="Horn"), "Body")


def lava(p, scale, width, seed):
    """Трещины с лавой: 1 в сердцевине, гаснет к краям."""
    return pk.glowline(noise(p * scale, seed), width)


def heat(color, k):
    """Раскалённая трещина: алый край, оранжевая середина, жёлтая сердцевина."""
    color = mix(color, rgb("#D8231F"), step(0.08, 0.35, k))
    color = mix(color, rgb("#FF8A1F"), step(0.35, 0.7, k))
    return mix(color, rgb("#FFF08A"), step(0.75, 0.97, k))


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.72)
    grain = noise(p * 5, 1) * 0.6 + noise(p * 12, 2) * 0.4
    color = mix(color, rgb("#1F161E"), step(-0.05, 0.5, grain) * 0.85)
    color = mix(color, rgb("#6B5460"), step(-0.05, -0.5, grain) * 0.6)
    height += grain * 0.013
    k = np.maximum(lava(p, 2.9, 0.055, 12), lava(p, 5.6, 0.032, 5) * 0.65)
    k = np.maximum(k, step(-0.45, -0.85, z) * 0.35 * (0.6 + 0.6 * noise(p * 6, 9)))
    fist = step(0.62, 0.7, np.abs(x)) * step(-0.56, -0.68, y)
    k = np.maximum(k, fist * 0.9)
    ring = np.hypot(x, z - 0.2)  # ядро-солнце с лучами
    front = step(-0.18, -0.3, y)
    a = np.arctan2(z - 0.2, x)
    rays = step(0.3, 0.12, ring) * step(0.35, 0.75, np.cos(a * 8)) * step(0.13, 0.15, ring)
    core = step(0.15, 0.09, ring)
    k = np.where(front > 0.5, np.maximum(k * step(0.24, 0.32, ring), np.maximum(rays * 0.8, core)), k)
    color = heat(color, np.clip(k, 0, 1))
    color = mix(color, rgb("#FFFFF0"), step(0.07, 0.03, ring) * front)
    height -= np.clip(k, 0, 1) * 0.014
    rough = np.where(k > 0.4, 0.2, rough)
    color = pk.blush(color, p, (0.3, -0.46, 0.6), 0.09, 0.75, "#FF5F4A")
    h = which["Horn"]
    shine = mix(np.tile(rgb("#1E1626"), (len(p), 1)), rgb("#6B4FA8"), step(0.2, 0.9, n[:, 0] * 0.6 + n[:, 2] * 0.5))
    shine = heat(shine, step(0.02, 0.3, np.maximum((z - 1.25) / 0.4, np.maximum((z - 0.86 - 0.05) / 0.3 * step(0.45, 0.5, np.abs(x)), (y - 0.56) / 0.25 * step(0.1, 0.06, np.abs(x))))) * 0.9)
    color[h], height[h], rough[h] = shine[h], 0, 0.08
    sh.white(which, "Teeth", color, height, "#FFF6E0")
    return color, height, rough


kit.finish({"Root": (None, (0, 0, -0.6), (0, 0, -0.3)), "Body": ("Root", (0, 0, -0.3), (0, 0, 0.9))}, sh.still, paint, body)
