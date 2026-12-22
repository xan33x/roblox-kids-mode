"""Anchovy — Причал, Common. Анчоус-болтун: тонкое серебряное тельце и огромная улыбка.

Запуск из корня репозитория:
  blender --background --python-exit-code 1 --python art/fish/anchovy/build.py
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
kit = fishkit.Kit("anchovy", {"Main": "#9CC3C8", "Light": "#FFFFFF", "Iris": "#FF9A3C"}, OUT, 5000)
sh.trunk(kit, -1.02, 0.84, 0.1, 0.17, 0.45, 0.8, 0, 0.2)
kit.blob((0, -0.86, 0.02), (0.2, 0.24, 0.19))
kit.blob((0, -0.9, -0.13), (0.16, 0.24, 0.075))
sh.cheeks(kit, 0.13, -0.72, -0.07, 0.12)
sh.fin(kit, (0, -0.02, 0.2), (0, 0.18, 0.4), 0.1, 0.04)
sh.fin(kit, (0, 0.28, -0.14), (0, 0.46, -0.26), 0.08, 0.04)
sh.pair(kit, (0.15, -0.46, -0.1), (0.34, -0.26, -0.18), 0.06, 0.045)
sh.forked(kit, 0.82, 0.32, 0.32, 0.1, 0.05)
body = kit.fuse("Body", tris=4150, voxel=0.0165)
skin = fishkit.bvh(body)
kit.eyes(skin, (0, -0.74, 0.07), {s: (s * 0.84, -0.52, 0.1) for s in (-1, 1)}, (0.125, 0.14, 0.055))
kit.smile(skin, sh.grin(0.15, -0.08, 1.6), 0.018)


def paint(which, p, n, colors):
    x, y, z = p.T
    color, height, rough = pk.base(p, colors["Main"], 0.14)
    rel = z + noise(p * 5, 2) * 0.02
    color = sh.shade(color, rel, "#2F7A78", colors["Light"], (0.05, 0.13), (-0.02, -0.09))
    color = mix(color, rgb("#D9B8FF"), pk.glowline(rel - 0.02, 0.028) * step(-0.62, -0.5, y) * 0.9)
    d = sh.scales(y, z, 0.075)
    flank = step(-0.55, -0.45, y) * step(0.82, 0.75, y) * step(0.24, 0.18, np.abs(z))
    height -= step(0.38, 0.5, d) * flank * 0.004
    color = mix(color, rgb("#FFFFFF"), step(0.25, 0.05, d) * flank * 0.5)
    fins = np.clip(step(0.19, 0.24, np.abs(z) + 0.05 * y) * step(-0.12, 0.0, y) + step(0.17, 0.21, np.abs(x)) * step(-0.5, -0.42, y) + step(0.84, 0.92, y), 0, 1)
    color = sh.stripes(color, height, fins, (y + z) * 70, "#6FC8C0", "#E6FFF8")
    return pk.blush(color, p, (0.18, -0.78, -0.07), 0.075, 0.85), height, rough


kit.finish(sh.bones(-0.7, 0.1, 1.1), sh.bend(-0.05, 0.7), paint, body)
