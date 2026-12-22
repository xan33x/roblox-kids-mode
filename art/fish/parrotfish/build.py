"""Parrotfish — Причал, Epic. Рыба-попугай: клюв, лоб-шишка, перья-чешуя всех цветов.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/parrotfish/build.py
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
kit = fishkit.Kit("parrotfish", {"Main": "#1FC8B0", "Light": "#FFE45A", "Iris": "#FF5A3C", "Beak": "#FFF3DC"}, OUT, 15000)
sh.trunk(kit, -0.86, 0.66, 0.17, 0.36, 0.5, 0.72, 0, 0.12)
kit.blob((0, -0.56, 0.24), (0.25, 0.27, 0.25))
sh.cheeks(kit, 0.2, -0.54, -0.1, 0.19)
for k in range(9):  # высокий гребень до хвоста
    t = k / 8
    kit.fin([((0, -0.36 + 0.86 * t + 0.08 * q, 0.42 - 0.18 * t + (0.24 + 0.05 * math.sin(t * 9)) * q), 0.09) for q in (0, 0.5, 1)], 0.036, 0)
for k in range(5):
    t = k / 4
    kit.fin([((0, 0.1 + 0.4 * t, -0.34 + 0.1 * t - 0.16 * q), 0.085) for q in (0, 0.5, 1)], 0.034, 0)
for s in (-1, 1):  # плавники-крылышки
    for k in range(3):
        sh.fin(kit, (s * 0.26, -0.22, -0.02), (s * 0.58, 0.0 + 0.07 * k, 0.22 - 0.17 * k), 0.075, 0.075, 0.036, 1, 6)
sh.fan(kit, 0.66, 0.38, 0.32, 0.1, 0.12, rows=4)
body = kit.fuse("Body", tris=7000, voxel=0.0185)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.5, 0.12), {s: (s * 0.86, -0.5, 0.1) for s in (-1, 1)}, (0.13, 0.15, 0.06))
kit.blob((0, -0.88, 0.02), (0.13, 0.13, 0.1), None, "Beak")
kit.tube([((0, -0.92, 0.04), 0.09), ((0, -1.04, -0.02), 0.05), ((0, -1.07, -0.08), 0.022)], "Beak")
kit.blob((0, -0.88, -0.12), (0.1, 0.11, 0.05), None, "Beak")
kit.rigid(kit.fuse("Beak", tris=700, voxel=0.014, smooth_iterations=2, group="Beak", mat="Beak"), "Body")
HUES = ["#FF5F6F", "#FF9A3C", "#FFE04A", "#4FE08A", "#2FC8E8", "#5F7FFF", "#B86BFF"]


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.24)
    t = np.clip((y + 0.7) / 1.5 + 0.12 * np.sin(z * 7), 0, 0.999) * (len(HUES) - 1)
    k = np.floor(t).astype(int)
    table = np.array([rgb(h) for h in HUES], np.float32)
    f = (t - k)[:, None]
    hue = table[k] * (1 - f) + table[np.minimum(k + 1, len(HUES) - 1)] * f
    body_mask = step(-0.52, -0.38, y)
    color = color * (1 - body_mask[:, None]) + hue * body_mask[:, None]
    d = sh.scales(y, z, 0.12)
    flank = body_mask * step(0.62, 0.54, y) * step(0.48, 0.4, np.abs(z))
    color = mix(color, rgb("#FFFFFF"), step(0.3, 0.02, d) * flank * 0.4)
    color = mix(color, rgb("#17607A"), step(0.42, 0.54, d) * flank * 0.6)
    height -= step(0.4, 0.55, d) * flank * 0.009
    face = step(-0.4, -0.52, y)
    color = mix(color, rgb("#FF5F8A"), pk.glowline(z - 0.02 + 0.3 * (y + 0.6), 0.035) * face * 0.85)
    color = mix(color, rgb("#FFE45A"), pk.glowline(z + 0.12 + 0.25 * (y + 0.6), 0.03) * face * 0.85)
    fins = np.clip(step(0.46, 0.54, z + 0.15 * y) + step(0.3, 0.36, np.abs(x)) + step(0.68, 0.76, y) + step(-0.36, -0.42, z), 0, 1)
    color = mix(color, rgb("#FFFFFF"), fins * pk.glowline(np.sin((y * 0.8 + z) * 42), 0.35) * 0.55)
    height += fins * (0.5 + 0.5 * np.cos((y * 0.8 + z) * 84)) * 0.005
    color = pk.blush(color, p, (0.3, -0.62, -0.1), 0.09, 0.8)
    tone = mix(np.tile(rgb("#FFF6E0"), (len(p), 1)), rgb("#FFB03C"), step(-0.95, -1.05, y))
    sh.tint(tone, which, "Beak", color, height, rough, 0.2)
    return color, height, rough


kit.finish(sh.bones(-0.5, 0.15, 1.0), sh.bend(0.1, 0.7), paint, body)
