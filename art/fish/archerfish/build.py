"""Archerfish — Джунгли водорослей, Epic. Рыба-брызгун: целится каплей воды, серебро с чернильными пятнами.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/archerfish/build.py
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
kit = fishkit.Kit("archerfish", {"Main": "#DDEBC8", "Light": "#FFFFFF", "Iris": "#2FA8FF", "Drop": "#7FE4FF"}, OUT, 15000)
for k in range(18):  # плоский лоб, глубокое брюшко
    t = k / 17
    top = 0.16 + 0.12 * t if t < 0.6 else 0.232 - 0.24 * (t - 0.6)
    low = 0.13 + 0.36 * math.sin(math.pi * min(1, t * 0.98 + 0.04)) ** 1.1
    kit.blob((0, -0.86 + 1.52 * t, (top - low) / 2), (0.09 + 0.17 * math.sin(math.pi * min(1, t + 0.12)), 0.13, (top + low) / 2))
kit.tube([((0, -0.86, 0.0), 0.12), ((0, -1.0, 0.07), 0.085)])
kit.blob((0, -0.9, -0.08), (0.12, 0.13, 0.07))
sh.cheeks(kit, 0.17, -0.52, -0.12, 0.17)
for k in range(5):
    t = k / 4
    kit.fin([((0, 0.18 + 0.3 * t + 0.14 * q, 0.2 - 0.03 * t + (0.36 - 0.14 * t) * q), 0.085 - 0.03 * q) for q in (0, 0.33, 0.66, 1)], 0.034, 0)
    kit.fin([((0, 0.14 + 0.34 * t + 0.12 * q, -0.4 + 0.16 * t - (0.26 - 0.1 * t) * q), 0.085 - 0.025 * q) for q in (0, 0.5, 1)], 0.034, 0)
sh.pair(kit, (0.24, -0.26, -0.1), (0.52, 0.0, -0.06), 0.08, 0.07)
sh.pair(kit, (0.08, -0.14, -0.44), (0.16, 0.06, -0.62), 0.07, 0.04, 0.032, 0)
sh.fan(kit, 0.64, 0.34, 0.26, 0.1, 0.12, z=-0.02)
body = kit.fuse("Body", tris=6800, voxel=0.018)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.54, 0.05), {s: (s * 0.84, -0.54, 0.1) for s in (-1, 1)}, (0.14, 0.16, 0.06))
for at, r in (((0, -1.12, 0.14), 0.065), ((0, -1.26, 0.24), 0.085), ((0, -1.42, 0.38), 0.11)):  # струйка-капли
    kit.blob(at, (r, r, r), None, "Drop")
    kit.tube([(at, r * 0.8), (Vector(at) + Vector((0, r * 1.3, -r * 0.9)), r * 0.2)], "Drop")
kit.tube([((0, -1.02, 0.08), 0.04), ((0, -1.42, 0.36), 0.03)], "Drop")
kit.rigid(kit.fuse("Drop", tris=900, voxel=0.013, smooth_iterations=2, group="Drop", mat="Drop"), "Body")


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.12)
    rel = z + noise(p * 4, 2) * 0.03
    color = mix(color, rgb("#A8C84A"), step(0.06, 0.22, rel) * 0.85)
    color = mix(color, rgb(colors["Light"]), step(-0.06, -0.24, rel))
    d = sh.scales(y, z, 0.08)
    flank = step(-0.34, -0.24, y) * step(0.62, 0.55, y)
    color = mix(color, rgb("#FFFFFF"), step(0.26, 0.04, d) * flank * 0.7)
    height -= step(0.4, 0.52, d) * flank * 0.005
    for cy, w, L in ((-0.3, 0.075, 0.2), (-0.04, 0.09, 0.24), (0.24, 0.085, 0.22), (0.5, 0.065, 0.2)):
        ink = step(1.08, 0.94, np.hypot((y - cy) / w, (z - 0.16) / L) + 0.12 * noise(p * 9, 5))
        color = mix(color, rgb("#1F2A3F"), ink)
    mask = pk.glowline(y + 0.55 + 0.35 * (z - 0.05), 0.055) * step(0.16, 0.24, np.abs(z - 0.05)) * step(0.32, 0.26, z)
    color = mix(color, rgb("#1F2A3F"), mask * 0.85)
    fins = np.clip(step(0.26, 0.32, z) * step(0.16, 0.24, y) + step(-0.44, -0.5, z) + step(0.24, 0.3, np.abs(x)) * step(-0.3, -0.22, y) + step(0.66, 0.74, y), 0, 1)
    color = sh.stripes(color, height, fins, (y + z) * 56, "#FFC83A", "#FFF6B8")
    color = mix(color, rgb("#1F2A3F"), step(0.48, 0.56, z) * step(0.2, 0.3, y))
    color = pk.blush(color, p, (0.25, -0.66, -0.12), 0.09, 0.85)
    tone = mix(np.tile(rgb("#5FD0FF"), (len(p), 1)), rgb("#F4FFFF"), step(-0.2, 0.7, n[:, 2]))
    sh.tint(tone, which, "Drop", color, height, rough, 0.03)
    return color, height, rough


kit.finish(sh.bones(-0.5, 0.15, 1.0), sh.bend(0.1, 0.65), paint, body)
