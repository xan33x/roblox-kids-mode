"""Axolotl — Джунгли водорослей, Rare. Розовый аксолотль: улыбка до ушей и пушистые жабры-веточки.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/axolotl/build.py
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
kit = fishkit.Kit("axolotl", {"Main": "#FFB8CC", "Light": "#FFF2F2", "Iris": "#5F3F8F"}, OUT, 5000)
kit.blob((0, -0.58, 0.08), (0.43, 0.36, 0.32))
kit.blob((0, -0.78, 0.0), (0.36, 0.2, 0.21))
sh.cheeks(kit, 0.3, -0.64, -0.02, 0.15)
for k in range(14):
    t = k / 13
    r = 0.24 + 0.05 * math.sin(math.pi * min(1, t * 1.7)) - 0.21 * t**1.25
    kit.blob((0.1 * math.sin(t * 5), -0.3 + 1.35 * t, -0.04), (r, 0.13, r * 0.92))
    if t > 0.36:
        kit.blob((0.1 * math.sin(t * 5), -0.3 + 1.35 * t, -0.0), (0.03, 0.1, 0.24 * math.sin(math.pi * min(1, (t - 0.3) * 1.35 + 0.05)) + 0.05))
for s in (-1, 1):
    for y, f in ((-0.2, -0.13), (0.3, 0.1)):
        kit.tube([((s * 0.18, y, -0.12), 0.09), ((s * 0.38, y + f * 0.4, -0.18), 0.07), ((s * 0.42, y + f, -0.34), 0.058)])
        for k in (-1, 0, 1):
            kit.tube([((s * 0.42, y + f, -0.35), 0.045), ((s * 0.42 + 0.075 * k, y + f - 0.1, -0.37), 0.024)])
    for k, a in enumerate((0.95, 0.35, -0.25)):  # жабры-ветки
        d = Vector((s * math.cos(a), 0.34, math.sin(a))).normalized()
        base = Vector((s * 0.34, -0.44, 0.12 + 0.05 * (1 - k)))
        tip = base + d * 0.44 + Vector((0, 0.03, 0.08))
        kit.tube([(base, 0.075), (base.lerp(tip, 0.5), 0.055), (tip, 0.03)])
        n = d.cross(Vector((0, 1, 0))).normalized()
        for q in (0.35, 0.55, 0.75, 0.95):
            for m in (-1, 1):
                kit.tube([(base.lerp(tip, q), 0.036), (base.lerp(tip, q) + (n * m + d * 0.5) * 0.1, 0.03)])
body = kit.fuse("Body", tris=4150, voxel=0.0185, smooth_iterations=3)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.5, 0.14), {s: (s * 0.62, -0.76, 0.12) for s in (-1, 1)}, (0.105, 0.12, 0.05))
kit.smile(skin, sh.grin(0.2, -0.01, 1.2), 0.017)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.2)
    color = mix(color, rgb("#FF8FB0"), step(0.0, 0.5, z + noise(p * 5, 2) * 0.15) * 0.45)
    color = mix(color, rgb(colors["Light"]), step(-0.2, -0.7, n[:, 2]) * 0.85)
    dots = pk.freckles(p, 0.085, 4, 0.5) * step(-0.05, 0.05, z) * step(0.4, 0.32, np.abs(x))
    color = mix(color, rgb("#FF6F9A"), dots * 0.7)
    gill = step(0.4, 0.5, np.abs(x)) * step(-0.52, -0.46, y) * step(-0.08, 0.0, z)
    color = mix(color, rgb("#FF3F7F"), gill)
    color = mix(color, rgb("#FFB0D0"), gill * step(0.62, 0.78, np.hypot(x, z)))
    fin = step(0.2, 0.3, y) * step(0.16, 0.22, np.abs(z)) * step(0.16, 0.12, np.abs(x - 0.06))
    color = mix(color, rgb("#FFE0F0"), fin)
    color = mix(color, rgb("#FF8FC0"), fin * (0.5 + 0.5 * np.cos((y - np.abs(z)) * 60)) * 0.5)
    return pk.blush(color, p, (0.38, -0.76, 0.0), 0.09, 0.9, "#FF6F98"), height, rough


kit.finish(sh.bones(-0.6, 0.25, 1.1), sh.bend(0.25, 0.8), paint, body)
