"""Perch — Джунгли водорослей, Common. Окунь-забияка: тигровые полосы, колючий парус, красные плавнички.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/perch/build.py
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
kit = fishkit.Kit("perch", {"Main": "#A8C84A", "Light": "#FFF9DC", "Iris": "#FF7A2E"}, OUT, 5000)
sh.trunk(kit, -0.96, 0.7, 0.14, 0.33, 0.55, 0.74, 0.02, 0.1)
kit.blob((0, -0.2, 0.16), (0.24, 0.36, 0.3))
sh.cheeks(kit, 0.18, -0.6, -0.08, 0.17)
kit.blob((0, -0.92, -0.06), (0.14, 0.1, 0.09))
for k in range(7):  # колючки с перепонкой
    t = k / 6
    a = Vector((0, -0.32 + 0.52 * t, 0.42 - 0.05 * t))
    b = a + Vector((0, 0.12, 0.3 - 0.12 * t + 0.06 * math.sin(math.pi * t)))
    kit.tube([(a, 0.05), (b, 0.02)])
    kit.fin([(a.lerp(b, q), 0.075 - 0.02 * q) for q in (0, 0.3, 0.6)], 0.028, 0)
sh.fin(kit, (0, 0.32, 0.3), (0, 0.5, 0.44), 0.12, 0.07)
sh.fin(kit, (0, 0.24, -0.26), (0, 0.42, -0.42), 0.11, 0.06)
sh.pair(kit, (0.1, -0.22, -0.32), (0.2, -0.02, -0.52), 0.08, 0.05, 0.034, 0)
sh.pair(kit, (0.24, -0.34, -0.08), (0.46, -0.14, -0.14), 0.08, 0.065)
sh.fan(kit, 0.7, 0.32, 0.22, 0.09, 0.12)
body = kit.fuse("Body", tris=4150, voxel=0.0185, smooth_iterations=4)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.58, 0.12), {s: (s * 0.84, -0.54, 0.1) for s in (-1, 1)}, (0.13, 0.15, 0.06))
kit.smile(skin, sh.grin(0.11, -0.08, -1.0), 0.015)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.26)
    rel = z + noise(p * 4, 2) * 0.04
    color = sh.shade(color, rel, "#5A7F2E", colors["Light"], (0.08, 0.36), (-0.08, -0.26))
    for k in range(6):  # клинья-полосы
        c = -0.4 + 0.19 * k
        w = 0.055 * np.clip((z + 0.2) / 0.5, 0, 1)
        bar = step(w + 0.012, w - 0.012, np.abs(y - c - 0.03 * np.sin(z * 9))) * step(-0.22, -0.1, z) * step(0.46, 0.4, z)
        color = mix(color, rgb("#24401F"), bar * 0.88)
    d = sh.scales(y, z, 0.085)
    flank = step(-0.42, -0.34, y) * step(0.66, 0.6, y) * step(0.4, 0.34, np.abs(z))
    height -= step(0.4, 0.52, d) * flank * 0.006
    color = mix(color, rgb("#FFFBB8"), step(0.2, 0.03, d) * flank * 0.5)
    sail = step(0.42, 0.48, z) * step(0.32, 0.26, y)
    color = mix(color, rgb("#8FA83F"), sail)
    color = mix(color, rgb("#24401F"), sail * step(0.62, 0.7, z) * 0.8)
    red = np.clip(step(0.36, 0.42, z) * step(0.28, 0.34, y) + step(-0.34, -0.4, z) + step(0.24, 0.29, np.abs(x)) * step(-0.36, -0.3, y) + step(0.72, 0.8, y), 0, 1)
    color = sh.stripes(color, height, red, (y + z) * 58, "#F0502E", "#FFC08A")
    return pk.blush(color, p, (0.26, -0.68, -0.09), 0.085, 0.8), height, rough


kit.finish(sh.bones(-0.6, 0.15, 1.05), sh.bend(0.1, 0.7), paint, body)
